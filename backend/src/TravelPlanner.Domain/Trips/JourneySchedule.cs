namespace TravelPlanner.Domain.Trips;

/// <summary>
/// Tratta pronta per il calcolo: margini già risolti con i predefiniti del viaggio. <see cref="Duration"/> è nota per le
/// soste e per le tratte libere con la durata scritta a mano; per le altre libere la chiede il calcolo
/// (<see cref="LegDurationAsync"/>), con l'ora a cui si parte o a cui si deve arrivare.
/// </summary>
public sealed record ScheduleLeg(
    Guid Id,
    JourneyLegKind Kind,
    IReadOnlyList<Guid> Passengers,
    DateTimeOffset? FixedDeparture = null,
    DateTimeOffset? FixedArrival = null,
    int? Duration = null,
    int Advance = 0,
    int Exit = 0,
    int MinConnection = 0)
{
    public bool IsTicketed => Kind.Family() == JourneyLegFamily.Ticketed && FixedDeparture is not null && FixedArrival is not null;

    public bool IsCommon => Passengers.Count == 0;
}

/// <summary>Durata in minuti di una tratta libera partendo a <c>at</c> (o arrivando entro <c>at</c> con <c>arriveBy</c>).</summary>
public delegate ValueTask<int> LegDurationAsync(ScheduleLeg leg, DateTimeOffset at, bool arriveBy);

public enum ScheduleDirection
{
    /// <summary>Orario del biglietto o partenza fissa.</summary>
    Fixed,

    /// <summary>Calcolata all'indietro da una tratta fissa che viene dopo (si parte il più tardi possibile).</summary>
    Backward,

    /// <summary>Calcolata in avanti dalle tratte prima (o dalla partenza).</summary>
    Forward,
}

/// <summary>
/// Orari calcolati di una tratta. <see cref="LateMinutes"/>: dalla tratta prima non si arriva in tempo (es. in
/// aeroporto dopo l'ora consigliata). <see cref="WaitMinutes"/>: tempo libero prima di una tratta fissa.
/// <see cref="ConnectionMinutes"/>: tempo tra l'arrivo della tratta con biglietto precedente e questa partenza;
/// <see cref="ShortConnection"/> se è sotto la coincidenza minima.
/// </summary>
public sealed record ScheduledLeg(
    Guid Id,
    DateTimeOffset Departure,
    DateTimeOffset Arrival,
    ScheduleDirection Direction,
    int LateMinutes = 0,
    int WaitMinutes = 0,
    int? ConnectionMinutes = null,
    bool ShortConnection = false)
{
    public int DurationMinutes => (int)Math.Round((Arrival - Departure).TotalMinutes);
}

/// <summary>
/// Spostamento di una persona (<see cref="PersonId"/> null = chi non ha tratte sue, cioè fa solo quelle di tutti):
/// quando uscire (<see cref="LeaveBy"/>: per un biglietto l'ora in cui essere alla partenza), quando si parte e si
/// arriva, e da quando si è liberi a destinazione (<see cref="Ready"/>, uscita compresa).
/// </summary>
public sealed record PersonSchedule(
    Guid? PersonId,
    Guid FirstLegId,
    Guid LastLegId,
    DateTimeOffset LeaveBy,
    DateTimeOffset Departure,
    DateTimeOffset Arrival,
    DateTimeOffset Ready);

/// <summary>
/// Orari di uno spostamento. Per la giornata conta il percorso del gruppo: da <see cref="OriginLegId"/> (la prima tratta
/// di tutti, o quella del ritrovo) a <see cref="DestinationLegId"/> (l'ultima di tutti); senza tratte comuni dal primo
/// che parte all'ultimo che arriva. <see cref="MeetingLegId"/>: la prima tratta comune dopo tratte personali.
/// </summary>
public sealed record JourneyPlan(
    IReadOnlyList<ScheduledLeg> Legs,
    IReadOnlyList<PersonSchedule> People,
    Guid? MeetingLegId,
    DateTimeOffset? MeetingAt,
    Guid OriginLegId,
    DateTimeOffset LeaveBy,
    DateTimeOffset Departure,
    Guid DestinationLegId,
    DateTimeOffset Arrival,
    DateTimeOffset Ready,
    bool Anchored)
{
    public ScheduledLeg Leg(Guid id) => Legs.First(l => l.Id == id);

    public PersonSchedule? For(Guid? personId) =>
        People.FirstOrDefault(p => p.PersonId == personId) ?? People.FirstOrDefault(p => p.PersonId is null);
}

/// <summary>
/// Calcolo degli orari di uno spostamento. Le tratte formano un grafo: ognuna segue la tratta precedente di ciascuno
/// dei suoi passeggeri (le tratte comuni seguono quelle personali di tutti, ed è lì il ritrovo).
/// <list type="bullet">
/// <item>àncore: le tratte con biglietto (orari del biglietto, ritardo compreso) e le tratte libere con partenza fissa;</item>
/// <item>prima di un'àncora si calcola all'indietro: arrivo entro partenza − anticipo, partendo il più tardi possibile;</item>
/// <item>dopo un'àncora in avanti: arrivo + uscita (bagaglio compreso), poi le tratte libere;</item>
/// <item>tra due tratte con biglietto la coincidenza minima, con avviso se non basta;</item>
/// <item>senza àncore in avanti dalla partenza data (<c>startHint</c>, di solito decisa dalla giornata).</item>
/// </list>
/// Le soste in stazione (controlli, ritiro bagagli) stanno dentro l'anticipo o l'uscita della tratta con biglietto accanto.
/// </summary>
public static class JourneySchedule
{
    private sealed record Edge(int From, int To, int Margin);

    /// <param name="meetingTime">Ora del ritrovo scelta a mano: le tratte personali prima devono arrivare entro allora.</param>
    public static async Task<JourneyPlan?> ComputeAsync(IReadOnlyList<ScheduleLeg> legs, DateTimeOffset startHint, LegDurationAsync durationOf,
        DateTimeOffset? meetingTime = null)
    {
        var n = legs.Count;
        if (n == 0)
            return null;

        var hasCommon = legs.Any(l => l.IsCommon);
        var persons = legs.SelectMany(l => l.Passengers).Distinct().Select(p => (Guid?)p).ToList();
        if (hasCommon)
            persons.Add(null);
        var paths = persons
            .Select(p => (Person: p, Path: Enumerable.Range(0, n).Where(i => legs[i].IsCommon || p is { } id && legs[i].Passengers.Contains(id)).ToList()))
            .Where(x => x.Path.Count > 0)
            .ToList();

        int? meeting = null;
        if (hasCommon)
        {
            var firstCommon = Enumerable.Range(0, n).First(i => legs[i].IsCommon);
            if (Enumerable.Range(0, firstCommon).Any(i => !legs[i].IsCommon))
                meeting = firstCommon;
        }

        // Archi: dalla tratta precedente alla successiva nel percorso di ciascuno, con il margine tra le due.
        var edges = new Dictionary<(int, int), Edge>();
        foreach (var (_, path) in paths)
            for (var k = 1; k < path.Count; k++)
            {
                var (q, to) = (path[k - 1], path[k]);
                var margin = Margin(legs, q, to, k >= 2 ? path[k - 2] : null);
                if (!edges.TryGetValue((q, to), out var e) || e.Margin < margin)
                    edges[(q, to)] = new Edge(q, to, margin);
            }
        var outgoing = edges.Values.ToLookup(e => e.From);
        var incoming = edges.Values.ToLookup(e => e.To);

        // All'indietro dalle àncore: entro quando finire ogni tratta per arrivare in tempo a quelle dopo.
        var latestEnd = new DateTimeOffset?[n];
        var latestStart = new DateTimeOffset?[n];
        var fixedDeparture = legs.Select(l => l.FixedDeparture).ToArray();
        for (var i = n - 1; i >= 0; i--)
        {
            if (fixedDeparture[i] is { } fixedAt)
            {
                latestStart[i] = fixedAt;
                continue;
            }
            DateTimeOffset? end = null;
            foreach (var e in outgoing[i])
                if (latestStart[e.To] is { } next)
                {
                    var candidate = next.AddMinutes(-e.Margin);
                    if (meetingTime is { } m && e.To == meeting && !legs[i].IsCommon && m < candidate)
                        candidate = m;
                    end = end is { } current && current < candidate ? current : candidate;
                }
            if (end is not { } latest)
                continue;
            latestEnd[i] = latest;
            latestStart[i] = latest.AddMinutes(-(legs[i].Duration ?? await durationOf(legs[i], latest, arriveBy: true)));
        }

        // In avanti: le tratte dopo un'àncora (o senza àncore) partono appena possibile.
        var start = new DateTimeOffset[n];
        var end2 = new DateTimeOffset[n];
        var direction = new ScheduleDirection[n];
        for (var i = 0; i < n; i++)
        {
            var leg = legs[i];
            var ins = incoming[i].ToList();
            DateTimeOffset? afterPrevious = ins.Count == 0 ? null : ins.Max(e => end2[e.From].AddMinutes(e.Margin));
            if (leg.IsTicketed)
            {
                (start[i], end2[i], direction[i]) = (leg.FixedDeparture!.Value, leg.FixedArrival!.Value, ScheduleDirection.Fixed);
                continue;
            }
            if (leg.FixedDeparture is { } departure)
            {
                start[i] = departure;
                direction[i] = ScheduleDirection.Fixed;
            }
            else if (ins.Any(e => direction[e.From] != ScheduleDirection.Backward))
            {
                start[i] = afterPrevious!.Value;
                direction[i] = ScheduleDirection.Forward;
            }
            else if (latestEnd[i] is { } latest)
            {
                (start[i], end2[i], direction[i]) = (latestStart[i]!.Value, latest, ScheduleDirection.Backward);
                continue;
            }
            else
            {
                start[i] = afterPrevious ?? startHint;
                direction[i] = ScheduleDirection.Forward;
            }
            end2[i] = start[i].AddMinutes(leg.Duration ?? await durationOf(leg, start[i], arriveBy: false));
        }

        var scheduled = new List<ScheduledLeg>(n);
        for (var i = 0; i < n; i++)
        {
            var ins = incoming[i].ToList();
            var slack = ins.Select(e => (int)Math.Round((start[i] - end2[e.From].AddMinutes(e.Margin)).TotalMinutes)).ToList();
            var late = slack.Count == 0 ? 0 : Math.Max(0, -slack.Min());
            var wait = direction[i] == ScheduleDirection.Fixed && slack.Count > 0 ? Math.Max(0, slack.Min()) : 0;
            int? connection = null;
            var shortConnection = false;
            if (legs[i].IsTicketed)
                foreach (var (_, path) in paths)
                {
                    var k = path.IndexOf(i);
                    if (k < 0)
                        continue;
                    var previous = path.Take(k).LastOrDefault(j => legs[j].IsTicketed, -1);
                    if (previous < 0)
                        continue;
                    var minutes = (int)Math.Round((start[i] - end2[previous]).TotalMinutes);
                    if (connection is null || minutes < connection)
                        connection = minutes;
                    shortConnection |= minutes < legs[i].MinConnection;
                }
            scheduled.Add(new ScheduledLeg(legs[i].Id, start[i], end2[i], direction[i], late, wait, connection, shortConnection));
        }

        DateTimeOffset LeaveBy(int i) => legs[i].IsTicketed ? start[i].AddMinutes(-legs[i].Advance) : start[i];
        DateTimeOffset Ready(int i) => legs[i].IsTicketed ? end2[i].AddMinutes(legs[i].Exit) : end2[i];

        var people = paths
            .Select(x => new PersonSchedule(x.Person, legs[x.Path[0]].Id, legs[x.Path[^1]].Id, LeaveBy(x.Path[0]), start[x.Path[0]], end2[x.Path[^1]], Ready(x.Path[^1])))
            .ToList();
        DateTimeOffset? meetingAt = meeting is { } mi ? meetingTime ?? LeaveBy(mi) : null;

        int origin, destination;
        DateTimeOffset leaveBy, ready;
        if (hasCommon)
        {
            var common = Enumerable.Range(0, n).Where(i => legs[i].IsCommon).ToList();
            origin = meeting ?? common[0];
            leaveBy = meeting is not null ? meetingAt!.Value : LeaveBy(origin);
            destination = common[^1];
            ready = Ready(destination);
        }
        else
        {
            origin = paths.Select(x => x.Path[0]).MinBy(LeaveBy);
            leaveBy = LeaveBy(origin);
            destination = paths.Select(x => x.Path[^1]).MaxBy(Ready);
            ready = Ready(destination);
        }

        return new JourneyPlan(scheduled, people, meeting is { } m2 ? legs[m2].Id : null, meetingAt, legs[origin].Id, leaveBy, start[origin],
            legs[destination].Id, end2[destination], ready, direction.Contains(ScheduleDirection.Fixed));
    }

    /// <summary>
    /// Margine tra due tratte consecutive di una persona: anticipo prima di un biglietto, uscita dopo, coincidenza minima
    /// tra due biglietti. Una sosta in stazione accanto al biglietto consuma l'anticipo o l'uscita invece di aggiungersi.
    /// </summary>
    internal static int Margin(IReadOnlyList<ScheduleLeg> legs, int q, int n, int? beforeQ)
    {
        var (from, to) = (legs[q], legs[n]);
        var stationAfterTicket = from.Kind.IsStation() && beforeQ is { } p && legs[p].IsTicketed;
        if (to.IsTicketed)
        {
            if (from.IsTicketed)
                return to.MinConnection;
            if (from.Kind.IsStation())
                return Math.Max(0, (stationAfterTicket ? to.MinConnection : to.Advance) - (from.Duration ?? 0));
            return to.Advance;
        }
        if (from.IsTicketed)
            return to.Kind.IsStation() ? 0 : from.Exit;
        if (stationAfterTicket)
            return Math.Max(0, legs[beforeQ!.Value].Exit - (from.Duration ?? 0));
        return 0;
    }
}
