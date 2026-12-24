using System.Globalization;
using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Places;
using TravelPlanner.Application.Routing;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Trips;

public static class TripMappings
{
    /// <param name="viewerId">Chi riceve il viaggio, per le sue scelte personali (promemoria dei conti); null nelle esportazioni.</param>
    public static TripDto ToDto(this Trip trip, TripRole role, List<TripDayDto> days, List<JourneyDto> journeys, List<ExpenseDto> expenses,
        List<AttachmentDto> attachments, List<ChecklistItemDto> checklist, List<ProposalDto> proposals, List<StopReviewDto> reviews, List<DiaryEntryDto> diary,
        Guid? viewerId = null) => new(
        trip.Id,
        trip.Name,
        trip.Description,
        trip.StartDate,
        trip.EndDate,
        trip.TimeZone,
        trip.Currency,
        role,
        trip.Version,
        trip.Members
            .OrderByDescending(m => m.Role)
            .ThenBy(m => m.User.DisplayName)
            .Select(ToDto)
            .ToList(),
        days,
        trip.Lodgings.OrderBy(l => l.CheckIn).Select(ToDto).ToList(),
        expenses,
        attachments,
        checklist,
        trip.Budget,
        proposals,
        journeys,
        reviews,
        diary,
        trip.PhotosByPerson,
        trip.Members.FirstOrDefault(m => m.UserId == viewerId)?.DebtReminderDays,
        trip.JourneyDefaults ?? JourneyDefaults.Standard,
        Countries(days, trip.Lodgings, journeys));

    /// <summary>
    /// Paesi del viaggio, dal fuso di spostamenti, alloggi e tappe (la Casa no), ognuno con il primo luogo trovato lì:
    /// "per New York serve il passaporto" senza nomi di paesi da tradurre sul server.
    /// </summary>
    internal static List<TripCountryDto> Countries(List<TripDayDto> days, IEnumerable<Lodging> lodgings, List<JourneyDto> journeys)
    {
        var found = new Dictionary<string, string>();
        void Add(string? zone, string name)
        {
            if (zone is not null && ZoneCountries.Of(zone) is { } code)
                found.TryAdd(code, name);
        }
        foreach (var leg in journeys.SelectMany(j => j.Legs))
            foreach (var point in new[] { leg.From, leg.To })
                if (point.HomeUserId is null)
                    Add(point.TimeZone, point.Name);
        foreach (var l in lodgings.OrderBy(l => l.CheckIn))
            Add(TimeZones.At(l.Location.Y, l.Location.X, ""), l.Name);
        foreach (var stop in days.SelectMany(d => d.Stops.Select(s => (Stop: s, Zone: s.TimeZone ?? d.TimeZone))))
            Add(stop.Zone, stop.Stop.Name);
        return found.Select(e => new TripCountryDto(e.Key, e.Value)).ToList();
    }

    public static LodgingDto ToDto(this Lodging l) =>
        new(l.Id, l.PlaceId, l.Name, l.Location.Y, l.Location.X, l.Address, l.CheckIn, l.Nights, l.CheckOut, l.Notes);

    public static TripMemberDto ToDto(this TripMember member) =>
        new(member.UserId, member.User.Email, member.User.DisplayName, member.Role);

    internal static DayAnchorDto Anchor(ResolvedAnchor a, int minute, LegDto? leg) =>
        new(a.Name, a.Latitude, a.Longitude, a.LodgingId, a.Suggested, minute, leg, a.JourneyId);

    internal static OpeningDto? Opening(Stop stop, DateOnly date, ScheduledStop time)
    {
        if (OpeningHours.Parse(stop.OpeningHours) is not { } hours)
            return null;
        return OpeningDto.From(hours.Check(date.DayOfWeek, time.ArrivalMinute, time.DepartureMinute));
    }

    internal static StopDto ToDto(this Stop stop, ScheduledStop time, LegDto? leg, OpeningDto? opening, string? timeZone) => new(
        stop.Id,
        stop.DayId,
        stop.PlaceId,
        stop.Name,
        stop.Location.Y,
        stop.Location.X,
        stop.Address,
        stop.Category,
        stop.OpeningHours,
        stop.SortOrder,
        stop.DurationMinutes,
        stop.FixedTime is { } fixedTime ? Times.Format(fixedTime) : null,
        stop.Notes,
        time.ArrivalMinute,
        time.DepartureMinute,
        time.WaitMinutes,
        time.LateMinutes,
        leg,
        opening,
        stop.VisitedAt is { } at ? new StopVisitDto(stop.VisitedByUserId, at) : null,
        stop.IsOutdoor,
        timeZone);
}

/// <summary>Giornate e spostamenti calcolati insieme (gli spostamenti senza biglietti dipendono dalla giornata).</summary>
public sealed record TripPlanResult(List<TripDayDto> Days, List<JourneyDto> Journeys);

/// <summary>
/// Costruisce i DTO di viaggi e giornate calcolando tratte e spostamenti. Una giornata è fatta di tratti: dalla
/// partenza (alloggio, o arrivo di uno spostamento della notte) alle tappe fino al primo spostamento, poi dalla sua
/// destinazione alle tappe successive, e così via fino all'arrivo della sera.
/// </summary>
public class TripDtoBuilder(LegPlanner legs, JourneyPlanner journeys, IAppDbContext db)
{
    /// <summary>Sotto questa distanza due punti sono lo stesso posto: niente tratta tra loro.</summary>
    public const double SamePlaceMeters = 100;

    public async Task<TripDto> BuildAsync(Trip trip, TripRole role, bool callProviders, CancellationToken ct = default, Guid? viewerId = null)
    {
        var ctx = await JourneyContext.ForTripAsync(db, trip, ct);
        var plan = await PlanAsync(trip.Days, trip.Lodgings, ctx, trip.TimeZone, callProviders, ct);

        var people = await PeopleAsync(trip, ct);
        var expenses = trip.Expenses.OrderBy(e => e.CreatedAt).Select(e => ToDto(e, people)).ToList();
        var attachments = trip.Attachments.OrderBy(a => a.CreatedAt).Select(a => new AttachmentDto(
            a.Id, a.FileName, a.ContentType, a.Size, a.DayId, a.StopId, a.LodgingId, a.ExpenseId, people(a.UploadedByUserId), a.CreatedAt, a.JourneyLegId)).ToList();
        var checklist = trip.Checklist.OrderBy(i => i.Kind).ThenBy(i => i.SortOrder).Select(i => new ChecklistItemDto(
            i.Id, i.Kind, i.Text, i.Notes, i.AssigneeUserId is { } a ? people(a) : null, i.DueDate, i.PerPerson, i.SortOrder,
            i.DoneByUserId is { } d ? people(d) : null, i.DoneAt, i.CheckedBy.Select(people).ToList(), i.CreatedAt)).ToList();
        var proposals = trip.Proposals.OrderBy(p => p.CreatedAt).Select(p => new ProposalDto(
            p.Id, p.Question, p.DayId, p.Deadline, p.MultipleChoice, people(p.CreatedByUserId), p.CreatedAt, p.ClosedAt,
            p.ClosedByUserId is { } c ? people(c) : null, p.WinnerOptionId, p.StopId,
            p.Options.OrderBy(o => o.SortOrder).Select(o => new ProposalOptionDto(
                o.Id, o.Text, o.Latitude, o.Longitude, o.Address, o.Category, o.Note, people(o.CreatedByUserId), o.Votes.Select(people).ToList())).ToList())).ToList();
        var reviews = trip.Reviews.OrderBy(r => r.UpdatedAt).Select(r => new StopReviewDto(r.StopId, people(r.UserId), r.Rating, r.Comment, r.UpdatedAt)).ToList();
        var diary = trip.Diary.OrderBy(e => e.CreatedAt).Select(e => new DiaryEntryDto(e.Id, e.DayId, people(e.UserId), e.Text, e.CreatedAt, e.UpdatedAt)).ToList();
        return trip.ToDto(role, plan.Days, plan.Journeys, expenses, attachments, checklist, proposals, reviews, diary, viewerId);
    }

    public static ExpenseDto ToDto(Expense e, Func<Guid, PersonDto> people) => new(
        e.Id, e.Description, e.Category, e.Amount, e.Currency, e.ExchangeRate, e.AmountInTripCurrency, people(e.PaidByUserId),
        e.SplitBetween.Select(people).ToList(), e.Date, e.DayId, e.StopId, e.Notes, e.CreatedAt, e.SplitMode, e.SplitWeights, e.JourneyLegId);

    /// <summary>Nomi di chi compare in spese, allegati, liste, voti e diario, anche se non partecipa più al viaggio.</summary>
    private async Task<Func<Guid, PersonDto>> PeopleAsync(Trip trip, CancellationToken ct)
    {
        var members = trip.Members.ToDictionary(m => m.UserId, m => m.User.DisplayName);
        var others = trip.Expenses.SelectMany(e => e.SplitBetween.Append(e.PaidByUserId))
            .Concat(trip.Attachments.Select(a => a.UploadedByUserId))
            .Concat(trip.Checklist.SelectMany(i => i.CheckedBy.Concat(new[] { i.AssigneeUserId, i.DoneByUserId }.OfType<Guid>())))
            .Concat(trip.Proposals.SelectMany(p => p.Options.SelectMany(o => o.Votes.Append(o.CreatedByUserId))
                .Concat(new[] { p.CreatedByUserId, p.ClosedByUserId ?? p.CreatedByUserId })))
            .Concat(trip.Reviews.Select(r => r.UserId))
            .Concat(trip.Diary.Select(e => e.UserId))
            .Where(id => !members.ContainsKey(id))
            .Distinct()
            .ToList();
        var former = others.Count == 0
            ? []
            : await db.Users.Where(u => others.Contains(u.Id)).ToDictionaryAsync(u => u.Id, u => (u.DisplayName, Deleted: u.DeletedAt != null), ct);
        return id => members.TryGetValue(id, out var name)
            ? new PersonDto(id, name, true)
            : former.TryGetValue(id, out var person)
                ? new PersonDto(id, person.DisplayName, false, person.Deleted)
                : new PersonDto(id, "Ex partecipante", false);
    }

    /// <summary>
    /// Giornate in ordine di data e spostamenti, con i percorsi letti in blocco dalla cache
    /// (<see cref="LegPlanner.PrefetchAsync"/>).
    /// </summary>
    public async Task<TripPlanResult> PlanAsync(IEnumerable<TripDay> days, IReadOnlyList<Lodging> lodgings, JourneyContext ctx, string timeZone,
        bool callProviders, CancellationToken ct = default)
    {
        var ordered = days.OrderBy(d => d.Date).ToList();
        await legs.PrefetchAsync(() => RunAsync(ordered, lodgings, ctx, timeZone, callProviders: false, null, ct), ct);
        return await RunAsync(ordered, lodgings, ctx, timeZone, callProviders, null, ct);
    }

    /// <summary>
    /// Viaggio calcolato senza servizi esterni, dentro una modifica: giornate, spostamenti e da dove arriva ogni tappa.
    /// Confrontando quello di prima con quello di dopo si sa quali giornate registrare e quali percorsi non valgono più.
    /// </summary>
    internal async Task<(TripPlanResult Plan, Dictionary<Guid, GeoPoint?> Previous)> SnapshotAsync(Trip trip, CancellationToken ct = default)
    {
        var ctx = await JourneyContext.ForTripAsync(db, trip, ct);
        var ordered = trip.Days.OrderBy(d => d.Date).ToList();
        var previous = new Dictionary<Guid, GeoPoint?>();
        await legs.PrefetchAsync(() => RunAsync(ordered, trip.Lodgings, ctx, trip.TimeZone, callProviders: false, null, ct), ct);
        var plan = await RunAsync(ordered, trip.Lodgings, ctx, trip.TimeZone, callProviders: false, previous, ct);
        return (plan, previous);
    }

    public async Task<List<TripDayDto>> DaysAsync(IEnumerable<TripDay> days, IReadOnlyList<Lodging> lodgings, JourneyContext ctx, string timeZone,
        bool callProviders, CancellationToken ct = default) =>
        (await PlanAsync(days, lodgings, ctx, timeZone, callProviders, ct)).Days;

    public async Task<TripDayDto> DayAsync(TripDay day, IReadOnlyList<Lodging> lodgings, JourneyContext ctx, string timeZone, bool callProviders,
        CancellationToken ct = default) =>
        await AssembleAsync(day, lodgings, await SessionForAsync(day, lodgings, ctx, timeZone, ct), timeZone, callProviders, null, ct);

    /// <summary>
    /// Da dove arriva ogni tappa della giornata (la tappa prima, la partenza o la destinazione di uno spostamento): se
    /// cambia, il percorso scelto per la tratta non vale più.
    /// </summary>
    internal async Task<Dictionary<Guid, GeoPoint?>> PreviousPointsAsync(TripDay day, IReadOnlyList<Lodging> lodgings, JourneyContext ctx, string timeZone,
        CancellationToken ct = default)
    {
        var previous = new Dictionary<Guid, GeoPoint?>();
        await AssembleAsync(day, lodgings, await SessionForAsync(day, lodgings, ctx, timeZone, ct), timeZone, callProviders: false, previous, ct);
        return previous;
    }

    /// <summary>
    /// Dopo una modifica (pernottamenti, spostamenti, anticipi): registra le giornate e gli spostamenti cambiati rispetto
    /// a <paramref name="before"/> e, dove una tappa ora arriva da un altro punto, azzera il percorso scelto per la tratta.
    /// </summary>
    /// <param name="details">Spostamento da registrare comunque (dati generali cambiati, per riconoscere i conflitti).</param>
    /// <returns>Il viaggio calcolato dopo la modifica.</returns>
    internal async Task<TripPlanResult> RecordChangesAsync(TripMutation m, Trip trip, (TripPlanResult Plan, Dictionary<Guid, GeoPoint?> Previous) before, CancellationToken ct,
        Guid? details = null)
    {
        var after = await SnapshotAsync(trip, ct);
        var reset = new HashSet<Guid>();
        foreach (var day in trip.Days)
            foreach (var stop in day.Stops)
                if (before.Previous.GetValueOrDefault(stop.Id) != after.Previous.GetValueOrDefault(stop.Id))
                {
                    TripPlanService.ResetLeg(stop);
                    reset.Add(day.Id);
                }
        var ctx = await JourneyContext.ForTripAsync(db, trip, ct);
        var previousDays = before.Plan.Days.ToDictionary(d => d.Id, d => JsonSerializer.Serialize(d, TripMutation.Json));
        foreach (var day in after.Plan.Days)
        {
            if (reset.Contains(day.Id))
                m.Upsert("day", day.Id);
            else if (previousDays.GetValueOrDefault(day.Id) != JsonSerializer.Serialize(day, TripMutation.Json))
                m.Upsert("day", day.Id);
        }
        var previousJourneys = before.Plan.Journeys.ToDictionary(j => j.Id, j => JsonSerializer.Serialize(j, TripMutation.Json));
        // I dati generali (titolo, ritrovo, note) si registrano a parte: lo spostamento cambia anche per un passo segnato
        // o un orario ricalcolato, che non sono in conflitto con chi sta scrivendo le note.
        if (details is { } edited)
            m.Upsert("journeysettings", edited);
        foreach (var journey in after.Plan.Journeys)
            if (previousJourneys.GetValueOrDefault(journey.Id) != JsonSerializer.Serialize(journey, TripMutation.Json))
                m.Upsert("journey", journey.Id);
        return after.Plan;
    }

    /// <summary>
    /// Tappe della giornata viste da un'ottimizzazione: da dove parte la prima (<see cref="Origin"/>, dall'ora
    /// <see cref="StartMinute"/>) e dove deve arrivare l'ultima (<see cref="Destination"/>). <see cref="Split"/>: uno
    /// spostamento sta tra le tappe.
    /// </summary>
    internal sealed class DayTrace
    {
        public GeoPoint? Origin { get; set; }

        public string? OriginName { get; set; }

        public GeoPoint? Destination { get; set; }

        public string? DestinationName { get; set; }

        public int StartMinute { get; set; }

        public string Zone { get; set; } = "";

        /// <summary>Entro quando essere alla partenza del biglietto che chiude la giornata.</summary>
        public int? EndBy { get; set; }

        public bool Split { get; set; }
    }

    internal async Task<DayTrace> TraceAsync(TripDay day, IReadOnlyList<Lodging> lodgings, JourneyContext ctx, string timeZone, CancellationToken ct = default)
    {
        var trace = new DayTrace();
        await AssembleAsync(day, lodgings, await SessionForAsync(day, lodgings, ctx, timeZone, ct), timeZone, callProviders: false, null, ct, trace);
        return trace;
    }

    /// <summary>
    /// Per calcolare una giornata da sola: gli spostamenti senza biglietti dei giorni prima (che possono arrivare oggi)
    /// partono quando lo dice la loro giornata, quindi quelle giornate si calcolano prima, come nel viaggio intero.
    /// </summary>
    private async Task<Session> SessionForAsync(TripDay day, IReadOnlyList<Lodging> lodgings, JourneyContext ctx, string timeZone, CancellationToken ct)
    {
        var session = new Session(ctx);
        var dates = ctx.Journeys.Where(j => j.Legs.Count > 0 && j.Date < day.Date && !PlannedJourney.IsAnchored(j)).Select(j => j.Date).Distinct().ToList();
        if (dates.Count == 0)
            return session;
        var earlier = await db.TripDays.Include(d => d.Stops).Where(d => d.TripId == day.TripId && dates.Contains(d.Date)).OrderBy(d => d.Date).ToListAsync(ct);
        foreach (var d in earlier)
            await AssembleAsync(d, lodgings, session, timeZone, callProviders: false, null, ct);
        return session;
    }

    /// <summary>Spostamenti calcolati durante una richiesta: quelli senza biglietti li calcola la loro giornata.</summary>
    private sealed class Session(JourneyContext ctx)
    {
        public JourneyContext Context { get; } = ctx;

        public Dictionary<Guid, PlannedJourney> Planned { get; } = [];
    }

    private async Task<TripPlanResult> RunAsync(List<TripDay> ordered, IReadOnlyList<Lodging> lodgings, JourneyContext ctx, string timeZone, bool callProviders,
        Dictionary<Guid, GeoPoint?>? previous, CancellationToken ct)
    {
        var session = new Session(ctx);
        var days = new List<TripDayDto>(ordered.Count);
        foreach (var day in ordered)
            days.Add(await AssembleAsync(day, lodgings, session, timeZone, callProviders, previous, ct));
        var planned = new List<PlannedJourney>(ctx.Journeys.Count);
        foreach (var journey in ctx.Journeys)
            planned.Add(await PlannedAsync(session, journey, null, callProviders, ct));
        var result = planned
            .OrderBy(p => p.Dto.LeaveBy?.At ?? new DateTimeOffset(p.Journey.Date.ToDateTime(JourneyPlanner.DefaultStart), TimeSpan.Zero))
            .ThenBy(p => p.Journey.Id)
            .Select(p => p.Dto)
            .ToList();
        return new TripPlanResult(days, result);
    }

    private async Task<PlannedJourney> PlannedAsync(Session session, Journey journey, DateTimeOffset? hint, bool callProviders, CancellationToken ct)
    {
        if (session.Planned.TryGetValue(journey.Id, out var planned))
            return planned;
        planned = await journeys.PlanAsync(journey, session.Context, hint, callProviders, ct);
        session.Planned[journey.Id] = planned;
        return planned;
    }

    /// <summary>Spostamento nella giornata: <see cref="Planned"/> è null per quelli senza biglietti, calcolati lungo la giornata.</summary>
    /// <param name="Opens">Apre la giornata: parte prima dell'ora d'inizio o è stato messo in cima a mano.</param>
    private sealed record Block(Journey Journey, PlannedJourney? Planned, bool Inbound, int Position, bool Placed, bool Opens = false);

    private async Task<TripDayDto> AssembleAsync(TripDay day, IReadOnlyList<Lodging> lodgings, Session session, string tripZone, bool callProviders,
        Dictionary<Guid, GeoPoint?>? previous, CancellationToken ct, DayTrace? trace = null)
    {
        var stops = day.Stops.OrderBy(s => s.SortOrder).ToList();
        var dayStart = day.StartTime.Hour * 60 + day.StartTime.Minute;
        var blocks = new List<Block>();
        foreach (var journey in session.Context.Journeys.Where(j => j.Legs.Count > 0))
        {
            if (PlannedJourney.IsAnchored(journey))
            {
                var p = await PlannedAsync(session, journey, null, callProviders, ct);
                if (p.Plan is not { } plan)
                    continue;
                var departs = TimeZones.DateOf(plan.LeaveBy, p.OriginZone);
                var arrives = TimeZones.DateOf(plan.Arrival, p.DestinationZone);
                if (departs == day.Date)
                {
                    // Uno spostamento che parte e arriva oggi prima dell'ora d'inizio apre la giornata, altrimenti la chiude.
                    var early = arrives == day.Date && TimeZones.MinuteOf(plan.Departure, p.OriginZone, day.Date) < dayStart;
                    var (at, placed) = Position(journey, day, stops, early ? 0 : stops.Count);
                    blocks.Add(new Block(journey, p, false, at, placed, at == 0 && (placed || early)));
                }
                else if (departs < day.Date && arrives == day.Date)
                    blocks.Add(new Block(journey, p, true, 0, false));
            }
            else if (journey.Date == day.Date)
            {
                var (at, placed) = Position(journey, day, stops, stops.Count);
                blocks.Add(new Block(journey, null, false, at, placed, at == 0 && placed));
            }
            else if (journey.Date < day.Date && session.Planned.TryGetValue(journey.Id, out var earlier) && earlier.Plan is { } plan
                     && TimeZones.DateOf(plan.Arrival, earlier.DestinationZone) == day.Date)
                blocks.Add(new Block(journey, earlier, true, 0, false));
        }

        var dayJourneys = new List<DayJourneyDto>();
        var start = DayAnchors.Start(day, lodgings);
        // Senza la notte prima la partenza consigliata è l'alloggio di stasera; ma se oggi si parte da un altro posto (casa,
        // un'altra città) la mattina non si è lì: la giornata comincia dallo spostamento, senza una tratta verso la sua partenza.
        if (start is { Suggested: true } && day.StartAnchor.Kind == AnchorKind.Auto && DayAnchors.Night(lodgings, day.Date.AddDays(-1)) is null)
        {
            var hotel = new GeoPoint(start.Latitude, start.Longitude);
            if (blocks.Any(b => !b.Inbound && (b.Planned is { } p ? p.Origin : StaticOrigin(b.Journey)) is var origin && (origin is null || !Near(origin, hotel))))
                start = null;
        }
        var clock = dayStart;
        int? earliest = null;
        string? inboundZone = null;
        var inbound = blocks.Where(b => b.Inbound).OrderBy(b => b.Planned!.Plan!.Ready).ToList();
        foreach (var b in inbound)
        {
            var (p, plan) = (b.Planned!, b.Planned!.Plan!);
            dayJourneys.Add(Dto(b, p, day.Date, continues: false));
            if (b != inbound[^1] || day.StartAnchor.Kind != AnchorKind.Auto)
                continue;
            // La giornata comincia dove si arriva, non prima di essere usciti (bagagli, sbarco).
            var ready = TimeZones.MinuteOf(plan.Ready, p.DestinationZone, day.Date);
            start = p.Destination is { } d ? new ResolvedAnchor(p.DestinationName, d.Latitude, d.Longitude, null, true, b.Journey.Id) : null;
            inboundZone = p.DestinationZone;
            earliest = ready;
            clock = Math.Max(dayStart, ready);
        }
        var zone = start is not null ? TimeZones.At(start.Latitude, start.Longitude, tripZone) : inboundZone ?? DayZones.For(null, stops, tripZone);
        var dayZone = zone;
        var startMinute = clock;

        var stopDtos = new StopDto?[stops.Count];
        var delay = day.DelayFor(stops);
        GeoPoint? point = start is null ? null : new GeoPoint(start.Latitude, start.Longitude);
        var position = 0;
        var departing = blocks.Where(b => !b.Inbound)
            .OrderBy(b => b.Position)
            .ThenBy(b => b.Planned?.Plan?.LeaveBy ?? DateTimeOffset.MaxValue)
            .ToList();
        var lastContinues = false;
        // Uno spostamento prima di tutte le tappe apre la giornata (es. il treno del primo giorno): si arriva lì dall'alloggio
        // della notte prima, se c'è, e la giornata comincia dalla sua destinazione, come dopo un arrivo della notte.
        var opener = start?.JourneyId is null && day.StartAnchor.Kind == AnchorKind.Auto ? departing.FirstOrDefault(b => b.Opens) : null;
        if (opener is not null)
        {
            var night = DayAnchors.Night(lodgings, day.Date.AddDays(-1));
            point = night is null ? null : new GeoPoint(night.Location.Y, night.Location.X);
        }
        var pointName = start?.Name;
        if (trace is not null)
        {
            trace.Split = departing.Any(b => b.Position > 0 && b.Position < stops.Count);
            (trace.Origin, trace.OriginName, trace.StartMinute, trace.Zone) = (point, pointName, clock, zone);
        }
        foreach (var b in departing)
        {
            var segment = stops.GetRange(position, b.Position - position);
            var anchored = b.Planned is not null;
            var origin = anchored ? b.Planned!.Origin : StaticOrigin(b.Journey);
            var from = segment.Count > 0 ? Point(segment[^1]) : point;
            var target = origin is not null && from is not null && !Near(from, origin) ? origin : null;
            PlannedJourney p;
            LegDto? approach;
            int? approachArrival;
            var late = 0;
            if (anchored && segment.Count == 0)
            {
                // Nessuna tappa prima: si esce giusto in tempo per l'ora in cui essere alla partenza.
                p = b.Planned!;
                var leaveBy = TimeZones.MinuteOf(p.Plan!.LeaveBy, p.OriginZone, day.Date);
                approach = target is null ? null : (await legs.PlanDayAsync(day, [], from, target, zone, callProviders, ct, leaveBy)).EndLeg;
                approachArrival = approach is null ? null : leaveBy;
                if (b == departing[0] && point is not null && position == 0)
                    startMinute = leaveBy - (approach?.DurationMinutes ?? 0);
            }
            else
            {
                var segmentDelay = SegmentDelay(delay, position, segment.Count);
                if (trace is not null && segment.Count > 0)
                {
                    if (position == 0)
                        (trace.Origin, trace.OriginName, trace.StartMinute, trace.Zone) = (point, pointName, clock, zone);
                    if (b.Position == stops.Count)
                    {
                        (trace.Destination, trace.DestinationName) = (target, anchored ? b.Planned!.OriginName : null);
                        trace.EndBy = anchored ? TimeZones.MinuteOf(b.Planned!.Plan!.LeaveBy, b.Planned.OriginZone, day.Date) : null;
                    }
                }
                var planned = await legs.PlanDayAsync(day, segment, point, target, zone, callProviders, ct, clock, segmentDelay);
                Fill(stopDtos, position, segment, planned, point, clock, segmentDelay, day.Date, zone, dayZone, previous);
                approach = planned.EndLeg;
                approachArrival = segment.Count > 0 || approach is not null ? planned.EndMinute : null;
                p = anchored
                    ? b.Planned!
                    : await PlannedAsync(session, b.Journey, TimeZones.InstantOf(day.Date, planned.EndMinute, zone), callProviders, ct);
                if (p.Plan is null)
                    continue;
                if (anchored && approachArrival is { } arrival)
                    late = Math.Max(0, arrival - TimeZones.MinuteOf(p.Plan.LeaveBy, p.OriginZone, day.Date));
            }
            var plan = p.Plan!;
            var continues = TimeZones.DateOf(plan.Arrival, p.DestinationZone) > day.Date;
            dayJourneys.Add(Dto(b, p, day.Date, continues) with { ApproachLeg = approach, ApproachArrivalMinute = approachArrival, LateMinutes = late });
            var ready = TimeZones.MinuteOf(plan.Ready, p.DestinationZone, day.Date);
            if (b.Opens)
            {
                // Spostamento prima di tutte le tappe: l'ora d'inizio scelta resta, se è dopo l'arrivo.
                earliest = earliest is { } e ? Math.Max(e, ready) : ready;
                clock = Math.Max(clock, ready);
                // Senza un punto di partenza la giornata vive nel fuso d'arrivo (es. il volo del primo giorno).
                if (start is null && stops.Count > 0 && b == departing[0])
                    dayZone = p.DestinationZone;
                if (b == opener && !continues)
                {
                    start = p.Destination is { } d ? new ResolvedAnchor(p.DestinationName, d.Latitude, d.Longitude, null, true, b.Journey.Id) : null;
                    startMinute = clock;
                    dayZone = p.DestinationZone;
                }
            }
            else
                // Arrivando "il giorno prima" (la linea del cambio di data) questa giornata, là, deve ancora cominciare.
                clock = ready < 0 ? dayStart : ready;
            point = p.Destination;
            pointName = p.DestinationName;
            zone = p.DestinationZone;
            position = b.Position;
            lastContinues = continues;
        }

        var rest = stops.GetRange(position, stops.Count - position);
        var end = lastContinues ? null : DayAnchors.End(day, lodgings);
        var endPoint = end is null ? null : new GeoPoint(end.Latitude, end.Longitude);
        var lastPoint = rest.Count > 0 ? Point(rest[^1]) : point;
        var restDelay = SegmentDelay(delay, position, rest.Count);
        if (trace is not null && rest.Count > 0)
        {
            if (position == 0)
                (trace.Origin, trace.OriginName, trace.StartMinute, trace.Zone) = (point, pointName, clock, zone);
            (trace.Destination, trace.DestinationName) = (endPoint, end?.Name);
        }
        var final = await legs.PlanDayAsync(day, rest, point, endPoint is not null && (lastPoint is null || !Near(lastPoint, endPoint)) ? endPoint : null, zone,
            callProviders, ct, clock, restDelay);
        Fill(stopDtos, position, rest, final, point, clock, restDelay, day.Date, zone, dayZone, previous);

        return new TripDayDto(
            day.Id,
            day.Date,
            day.Title,
            day.Notes,
            Times.Format(day.StartTime),
            day.DefaultMode,
            stopDtos.Select(s => s!).ToList(),
            start is null ? null : TripMappings.Anchor(start, startMinute, null),
            end is null ? null : TripMappings.Anchor(end, final.EndMinute, final.EndLeg),
            day.StartAnchor,
            day.EndAnchor,
            delay is { } d2 ? new DayDelayDto(stops[d2.Index].Id, d2.Minutes) : null,
            dayJourneys,
            earliest,
            dayZone);
    }

    private static DayJourneyDto Dto(Block b, PlannedJourney p, DateOnly date, bool continues)
    {
        var plan = p.Plan!;
        return new DayJourneyDto(
            b.Journey.Id,
            b.Position,
            b.Inbound,
            continues,
            b.Placed,
            TimeZones.MinuteOf(plan.LeaveBy, p.OriginZone, date),
            TimeZones.MinuteOf(plan.Departure, p.OriginZone, date),
            TimeZones.MinuteOf(plan.Arrival, p.DestinationZone, date),
            TimeZones.MinuteOf(plan.Ready, p.DestinationZone, date));
    }

    /// <summary>Posizione scelta, se vale ancora in questa giornata, altrimenti quella predefinita.</summary>
    private static (int Position, bool Placed) Position(Journey journey, TripDay day, List<Stop> stops, int fallback)
    {
        if (journey.Placement is not { } placement || placement.DayId != day.Id)
            return (fallback, false);
        if (placement.AfterStopId is not { } after)
            return (0, true);
        var index = stops.FindIndex(s => s.Id == after);
        return index < 0 ? (fallback, false) : (index + 1, true);
    }

    /// <summary>Origine di uno spostamento senza biglietti, prima di calcolarlo: la prima tratta di tutti (o la prima).</summary>
    private static GeoPoint? StaticOrigin(Journey journey)
    {
        var ordered = journey.Legs.OrderBy(l => l.SortOrder).ToList();
        var leg = ordered.FirstOrDefault(l => l.PassengerIds.Count == 0) ?? ordered[0];
        return leg.FromHomeUserId is null && leg.FromLocation is { } location ? new GeoPoint(location.Y, location.X) : null;
    }

    private static (int Index, int Minutes)? SegmentDelay((int Index, int Minutes)? delay, int offset, int count) =>
        delay is { } d && d.Index >= offset && d.Index < offset + count ? (d.Index - offset, d.Minutes) : null;

    private static void Fill(StopDto?[] target, int offset, List<Stop> segment, DayLegs planned, GeoPoint? start, int clock,
        (int Index, int Minutes)? delay, DateOnly date, string zone, string dayZone, Dictionary<Guid, GeoPoint?>? previous)
    {
        var dayLegs = planned.Legs;
        var travel = dayLegs.Skip(1).Select(l => l?.DurationMinutes ?? 0).ToList();
        var startTravel = dayLegs.Count > 0 ? dayLegs[0]?.DurationMinutes ?? 0 : 0;
        var schedule = DaySchedule.Compute(clock, segment.Select(s => (s.DurationMinutes, s.FixedTime)).ToList(), travel, startTravel, delay);
        for (var k = 0; k < segment.Count; k++)
        {
            var stop = segment[k];
            target[offset + k] = stop.ToDto(schedule[k], dayLegs[k], TripMappings.Opening(stop, date, schedule[k]), zone == dayZone ? null : zone);
            if (previous is not null)
                previous[stop.Id] = k == 0 ? start : Point(segment[k - 1]);
        }
    }

    private static GeoPoint Point(Stop stop) => new(stop.Location.Y, stop.Location.X);

    private static bool Near(GeoPoint a, GeoPoint b) => GeoMath.DistanceMeters(a.Latitude, a.Longitude, b.Latitude, b.Longitude) < SamePlaceMeters;
}

/// <summary>
/// Fuso della giornata: gli orari del programma sono sempre quelli del luogo in cui si è (dopo un volo Roma–Lisbona,
/// l'ora di Lisbona), quindi il fuso si ricava dalla posizione come per gli spostamenti: quella della partenza della
/// giornata (pernottamento o arrivo di uno spostamento), altrimenti della prima tappa, altrimenti il fuso del viaggio.
/// </summary>
public static class DayZones
{
    public static string For(ResolvedAnchor? start, IReadOnlyList<Stop> orderedStops, string tripZone)
    {
        if (start is not null)
            return TimeZones.At(start.Latitude, start.Longitude, tripZone);
        if (orderedStops.Count > 0)
            return TimeZones.At(orderedStops[0].Location.Y, orderedStops[0].Location.X, tripZone);
        return tripZone;
    }
}

/// <summary>Orari nel formato "HH:mm" usato dall'API.</summary>
public static class Times
{
    public static string Format(TimeOnly time) => time.ToString("HH:mm", CultureInfo.InvariantCulture);

    public static bool TryParse(string? value, out TimeOnly time) =>
        TimeOnly.TryParseExact(value?.Trim(), "HH:mm", CultureInfo.InvariantCulture, DateTimeStyles.None, out time);
}
