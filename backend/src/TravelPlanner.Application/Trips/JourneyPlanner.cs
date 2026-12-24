using GeoTimeZone;
using Microsoft.EntityFrameworkCore;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Places;
using TravelPlanner.Application.Routing;
using TravelPlanner.Domain.Trips;
using TravelPlanner.Domain.Users;

namespace TravelPlanner.Application.Trips;

/// <summary>Fusi orari ricavati dalla posizione (GeoTimeZone, dati inclusi nella libreria).</summary>
public static class TimeZones
{
    /// <summary>Fuso IANA del punto (anche in mare); <paramref name="fallback"/> se non si riconosce.</summary>
    public static string At(double latitude, double longitude, string fallback)
    {
        var id = TimeZoneLookup.GetTimeZone(latitude, longitude).Result;
        return TimeZoneInfo.TryFindSystemTimeZoneById(id, out _) ? id : fallback;
    }

    /// <summary>Minuti dalla mezzanotte di <paramref name="day"/> nell'ora locale di <paramref name="zone"/> (negativi = giorno prima).</summary>
    public static int MinuteOf(DateTimeOffset instant, string zone, DateOnly day)
    {
        var local = JourneyLeg.ToZone(instant, zone);
        return (DateOnly.FromDateTime(local.DateTime).DayNumber - day.DayNumber) * 1440 + local.Hour * 60 + local.Minute;
    }

    /// <summary>Data locale di un istante in un fuso.</summary>
    public static DateOnly DateOf(DateTimeOffset instant, string zone) => DateOnly.FromDateTime(JourneyLeg.ToZone(instant, zone).DateTime);

    /// <summary>Minuti dalla mezzanotte di <paramref name="day"/>, ora locale di <paramref name="zone"/>, come istante.</summary>
    public static DateTimeOffset InstantOf(DateOnly day, int minute, string zone)
    {
        var local = day.ToDateTime(TimeOnly.MinValue, DateTimeKind.Unspecified).AddMinutes(minute);
        var tz = TimeZoneInfo.TryFindSystemTimeZoneById(zone, out var z) ? z : TimeZoneInfo.Utc;
        if (tz.IsInvalidTime(local))
            local = local.AddHours(1);
        return new DateTimeOffset(local, tz.GetUtcOffset(local));
    }
}

/// <summary>
/// Spostamenti di un viaggio con quello che serve a calcolarli: anticipi del viaggio e Case dei partecipanti citate
/// dalle tratte (posizioni che restano sul server).
/// </summary>
public sealed class JourneyContext(IReadOnlyList<Journey> journeys, JourneyDefaults defaults, IReadOnlyDictionary<Guid, UserHome> homes, string tripZone)
{
    public IReadOnlyList<Journey> Journeys { get; } = journeys;

    public JourneyDefaults Defaults { get; } = defaults;

    public IReadOnlyDictionary<Guid, UserHome> Homes { get; } = homes;

    public string TripZone { get; } = tripZone;

    public static JourneyContext Empty(string tripZone) => new([], JourneyDefaults.Standard, new Dictionary<Guid, UserHome>(), tripZone);

    public static async Task<JourneyContext> LoadAsync(IAppDbContext db, Guid tripId, CancellationToken ct = default)
    {
        var trip = await db.Trips.AsNoTracking().Where(t => t.Id == tripId).Select(t => new { t.TimeZone, t.JourneyDefaults }).FirstAsync(ct);
        var journeys = await db.Journeys.AsNoTracking().Include(j => j.Legs).Where(j => j.TripId == tripId).ToListAsync(ct);
        return await CreateAsync(db, journeys, trip.JourneyDefaults, trip.TimeZone, ct);
    }

    /// <summary>Dal viaggio già caricato con gli spostamenti (anche modificati e non ancora salvati).</summary>
    public static Task<JourneyContext> ForTripAsync(IAppDbContext db, Trip trip, CancellationToken ct = default) =>
        CreateAsync(db, trip.Journeys, trip.JourneyDefaults, trip.TimeZone, ct);

    public static async Task<JourneyContext> CreateAsync(IAppDbContext db, IReadOnlyList<Journey> journeys, JourneyDefaults? defaults, string tripZone,
        CancellationToken ct = default)
    {
        // Solo le Case di chi partecipa ancora: chi è uscito non deve più dire al gruppo dove abita.
        var ids = journeys.SelectMany(j => j.Legs).SelectMany(l => new[] { l.FromHomeUserId, l.ToHomeUserId }).OfType<Guid>().Distinct().ToList();
        var trips = journeys.Select(j => j.TripId).Distinct().ToList();
        var homes = ids.Count == 0
            ? []
            : (await db.Users.AsNoTracking()
                .Where(u => ids.Contains(u.Id) && db.TripMembers.Any(m => trips.Contains(m.TripId) && m.UserId == u.Id))
                .Select(u => new { u.Id, u.Home }).ToListAsync(ct))
                .Where(u => u.Home is not null)
                .ToDictionary(u => u.Id, u => u.Home!);
        return new JourneyContext(journeys, defaults ?? JourneyDefaults.Standard, homes, tripZone);
    }
}

/// <summary>
/// Spostamento calcolato. <see cref="Origin"/> e <see cref="Destination"/> sono i punti del gruppo con le coordinate
/// vere, null se sono la Casa di qualcuno (allora la giornata non ci traccia tratte, per non mostrarne la posizione).
/// </summary>
public sealed record PlannedJourney(
    Journey Journey,
    JourneyDto Dto,
    JourneyPlan? Plan,
    GeoPoint? Origin,
    string OriginZone,
    GeoPoint? Destination,
    string DestinationZone,
    string OriginName,
    string DestinationName)
{
    /// <summary>Con biglietti o una partenza fissa: gli orari non dipendono dalla giornata.</summary>
    public bool Anchored => IsAnchored(Journey);

    public static bool IsAnchored(Journey journey) => journey.Legs.Any(l => l.FixedDeparture is not null);
}

/// <summary>
/// Calcola gli orari di uno spostamento (<see cref="JourneySchedule"/>): risolve i luoghi (Case comprese), applica gli
/// anticipi del viaggio e chiede le durate delle tratte libere a <see cref="LegPlanner"/> (Valhalla, OpenTripPlanner
/// con "arrivo entro" prima di un biglietto, altrimenti stima).
/// </summary>
public class JourneyPlanner(LegPlanner legs)
{
    /// <summary>Durata di una tratta libera senza posizione da cui calcolarla (es. la Casa tolta) né durata scritta a mano.</summary>
    public const int UnknownLegMinutes = 30;

    /// <summary>Ora di partenza senza àncore né giornata: le 9 del giorno dello spostamento.</summary>
    public static readonly TimeOnly DefaultStart = new(9, 0);

    private sealed record Point(string Name, GeoPoint? Geo, string? Address, string Zone, Guid? HomeUserId)
    {
        public JourneyPointDto ToDto() => HomeUserId is { } home
            ? new JourneyPointDto(JourneyLeg.HomeName, null, null, null, Zone, home)
            : new JourneyPointDto(Name, Geo?.Latitude, Geo?.Longitude, Address, Zone);
    }

    /// <param name="startHint">Quando il gruppo è all'origine, per gli spostamenti senza biglietti né partenze fisse.</param>
    public async Task<PlannedJourney> PlanAsync(Journey journey, JourneyContext ctx, DateTimeOffset? startHint, bool callProviders, CancellationToken ct = default)
    {
        var ordered = journey.Legs.OrderBy(l => l.SortOrder).ToList();
        var points = ordered.Select(l => (
            From: Resolve(l.FromName, l.FromLocation, l.FromAddress, l.FromTimeZone, l.FromHomeUserId, ctx, fixedTime: l.FixedDeparture is not null),
            To: Resolve(l.ToName, l.ToLocation, l.ToAddress, l.ToTimeZone, l.ToHomeUserId, ctx, fixedTime: false))).ToList();
        var defaults = ctx.Defaults;
        var schedule = ordered.Select((l, i) => new ScheduleLeg(
            l.Id,
            l.Kind,
            l.PassengerIds,
            l.FixedDeparture,
            l.FixedArrival,
            FixedDuration(l, points[i].From, points[i].To, defaults),
            l.AdvanceMinutes ?? defaults.Advance(l.Kind, LongHaul(l, points[i].From, points[i].To)),
            l.ExitMinutes ?? defaults.Exit(l.Kind, l.CheckedBaggage),
            l.MinConnectionMinutes ?? defaults.Connection(l.Kind))).ToList();

        var routes = new Dictionary<Guid, LegDto>();
        async ValueTask<int> Duration(ScheduleLeg leg, DateTimeOffset at, bool arriveBy)
        {
            var i = schedule.FindIndex(s => s.Id == leg.Id);
            var (from, to) = points[i];
            var home = from.HomeUserId is not null || to.HomeUserId is not null;
            var route = await legs.PlanJourneyLegAsync(leg.Kind.RoutingMode(), from.Geo!, to.Geo!, at, arriveBy, from.Zone, callProviders, home, ct);
            routes[leg.Id] = home ? Private(route) : route;
            return route.DurationMinutes;
        }

        var hint = startHint ?? JourneyLeg.Zoned(journey.Date, DefaultStart, points.Count > 0 ? points[0].From.Zone : ctx.TripZone);
        var plan = await JourneySchedule.ComputeAsync(schedule, hint, Duration);
        if (plan is { MeetingLegId: { } meetingId, MeetingAt: { } computed } && journey.MeetingTime is { } chosen)
        {
            var zone = points[schedule.FindIndex(s => s.Id == meetingId)].From.Zone;
            // L'ora scelta, nel giorno in cui è più vicina al ritrovo calcolato: intorno a mezzanotte può essere quello prima o dopo.
            var day = TimeZones.DateOf(computed, zone);
            var meeting = new[] { -1, 0, 1 }.Select(d => JourneyLeg.Zoned(day.AddDays(d), chosen, zone)).MinBy(at => (at - computed).Duration());
            plan = await JourneySchedule.ComputeAsync(schedule, hint, Duration, meeting);
        }

        var legDtos = ordered.Select((l, i) =>
        {
            var s = schedule[i];
            var timed = plan?.Leg(l.Id);
            return new JourneyLegDto(
                l.Id, i, l.Kind, l.Family, points[i].From.ToDto(), points[i].To.ToDto(), l.PassengerIds, l.DriverId,
                l.DepartureDate, l.DepartureTime is { } dt ? Times.Format(dt) : null, l.ArrivalDate, l.ArrivalTime is { } at ? Times.Format(at) : null,
                l.Carrier, l.Number, l.BookingCode, l.Seats, l.Terminal, l.Notes,
                l.AdvanceMinutes, l.ExitMinutes, l.MinConnectionMinutes, l.CheckedBaggage, l.DelayMinutes, l.DurationMinutes, l.Shuttle, l.ShuttleMinutes,
                timed is null ? null : Time(timed.Departure, points[i].From.Zone),
                timed is null ? null : Time(timed.Arrival, points[i].To.Zone),
                timed?.DurationMinutes ?? 0,
                timed?.Direction ?? ScheduleDirection.Forward,
                s.Advance, s.Exit, s.MinConnection,
                timed?.LateMinutes ?? 0, timed?.WaitMinutes ?? 0, timed?.ConnectionMinutes, timed?.ShortConnection ?? false,
                routes.GetValueOrDefault(l.Id),
                l.Rate, l.OpeningHours, l.ParkingLevel, l.ParkingSpot, l.ParkingTicket, l.ParkingNote, l.PairedLegId, l.NeedsTimes,
                l.CheckInHours, l.CheckInUrl, l.BaggageAllowance, l.Progress.ToDictionary(p => p.UserId, p => p.DoneAt));
        }).ToList();

        int Index(Guid id) => ordered.FindIndex(l => l.Id == id);
        var placement = journey.Placement is { } p ? new JourneyPlacementDto(p.DayId, p.AfterStopId) : null;
        var meetingTime = journey.MeetingTime is { } mt ? Times.Format(mt) : null;
        if (plan is null)
        {
            var empty = new JourneyDto(journey.Id, journey.Title, journey.Notes, journey.Date, journey.MeetingNote, meetingTime, placement, legDtos,
                null, null, null, null, null, null, null, null, [], false);
            return new PlannedJourney(journey, empty, null, null, ctx.TripZone, null, ctx.TripZone, "", "");
        }

        var origin = points[Index(plan.OriginLegId)].From;
        var destination = points[Index(plan.DestinationLegId)].To;
        var people = plan.People.Select(person =>
        {
            var (first, last) = (points[Index(person.FirstLegId)].From, points[Index(person.LastLegId)].To);
            return new JourneyPersonDto(person.PersonId, person.FirstLegId, person.LastLegId, Time(person.LeaveBy, first.Zone), Time(person.Departure, first.Zone),
                Time(person.Arrival, last.Zone), Time(person.Ready, last.Zone));
        }).ToList();
        var dto = new JourneyDto(
            journey.Id, journey.Title, journey.Notes, journey.Date, journey.MeetingNote, meetingTime, placement, legDtos,
            origin.ToDto(), destination.ToDto(),
            Time(plan.LeaveBy, origin.Zone), Time(plan.Departure, origin.Zone), Time(plan.Arrival, destination.Zone), Time(plan.Ready, destination.Zone),
            plan.MeetingLegId, plan.MeetingAt is { } meetingAt ? Time(meetingAt, points[Index(plan.MeetingLegId!.Value)].From.Zone) : null,
            people, plan.Anchored);
        return new PlannedJourney(journey, dto, plan,
            origin.HomeUserId is null ? origin.Geo : null, origin.Zone,
            destination.HomeUserId is null ? destination.Geo : null, destination.Zone,
            origin.HomeUserId is null ? origin.Name : JourneyLeg.HomeName, destination.HomeUserId is null ? destination.Name : JourneyLeg.HomeName);
    }

    public static JourneyTimeDto Time(DateTimeOffset instant, string zone)
    {
        var local = JourneyLeg.ToZone(instant, zone);
        return new JourneyTimeDto(DateOnly.FromDateTime(local.DateTime), Times.Format(TimeOnly.FromDateTime(local.DateTime)), zone, local);
    }

    /// <param name="fixedTime">L'ora scritta a mano vale nel fuso salvato con la tratta, anche se poi la Casa cambia.</param>
    private static Point Resolve(string name, NetTopologySuite.Geometries.Point? location, string? address, string zone, Guid? homeUserId, JourneyContext ctx,
        bool fixedTime)
    {
        if (homeUserId is { } userId)
            return ctx.Homes.TryGetValue(userId, out var home)
                ? new Point(JourneyLeg.HomeName, new GeoPoint(home.Latitude, home.Longitude), null, fixedTime ? zone : home.TimeZone, userId)
                : new Point(JourneyLeg.HomeName, null, null, fixedTime ? zone : ctx.TripZone, userId);
        return new Point(name, location is null ? null : new GeoPoint(location.Y, location.X), address, zone, null);
    }

    /// <summary>
    /// Durata già nota: soste (navetta compresa), tratte libere scritte a mano o senza una posizione da cui calcolarla,
    /// biglietti ancora senza orari (stimata dalla distanza).
    /// </summary>
    private static int? FixedDuration(JourneyLeg leg, Point from, Point to, JourneyDefaults defaults) => leg.Family switch
    {
        JourneyLegFamily.Ticketed when leg.NeedsTimes => leg.Kind.EstimatedTicketMinutes(from.Geo is { } a && to.Geo is { } b
            ? GeoMath.DistanceMeters(a.Latitude, a.Longitude, b.Latitude, b.Longitude) / 1000 : 0),
        JourneyLegFamily.Stop => (leg.DurationMinutes ?? leg.Kind.DefaultStopMinutes()) + (leg.Kind.IsParking() && leg.Shuttle ? leg.ShuttleMinutes ?? defaults.Shuttle : 0),
        JourneyLegFamily.Free => leg.DurationMinutes ?? (from.Geo is null || to.Geo is null ? UnknownLegMinutes : null),
        _ => null,
    };

    private static bool LongHaul(JourneyLeg leg, Point from, Point to) =>
        leg.Kind == JourneyLegKind.Flight && from.Geo is { } a && to.Geo is { } b
        && GeoMath.DistanceMeters(a.Latitude, a.Longitude, b.Latitude, b.Longitude) > JourneyDefaults.LongHaulKilometers * 1000;

    /// <summary>
    /// Tratta che tocca la Casa di qualcuno: solo durata e mezzo. Niente linea né distanza, e nemmeno fermate, linee,
    /// orari dei mezzi, nomi delle vie e altri itinerari, che direbbero quasi dove abita.
    /// </summary>
    private static LegDto Private(LegDto leg) => leg with
    {
        DistanceMeters = 0,
        Path = [],
        Via = [],
        Steps = null,
        OptionIndex = 0,
        Options = [new RouteOptionDto(leg.DurationMinutes, 0, null, null, null, 0)],
    };
}
