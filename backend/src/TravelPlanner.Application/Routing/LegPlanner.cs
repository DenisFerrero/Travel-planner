using System.Diagnostics;
using System.Globalization;
using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Places;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Routing;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Routing;

public record RouteOptionDto(int DurationMinutes, int DistanceMeters, string? Summary, int? StartMinute, int? EndMinute, int Transfers);

/// <summary>
/// Tratta per arrivare a una tappa dalla precedente.
/// <see cref="Source"/>: valhalla, otp oppure estimate (linea d'aria); <see cref="EstimateReason"/> spiega perché si è stimato:
/// disabled (servizio spento), unavailable (non risponde), noRoute (nessun percorso), pending (calcolo non ancora fatto).
/// <see cref="DurationMinutes"/> comprende per i mezzi pubblici anche l'attesa alla fermata.
/// </summary>
public record LegDto(
    TravelMode Mode,
    bool IsDefaultMode,
    string Source,
    string? EstimateReason,
    int DurationMinutes,
    int DistanceMeters,
    int OptionIndex,
    List<RouteOptionDto> Options,
    double[][] Path,
    List<TransitStep>? Steps,
    bool Indicative,
    double[][] Via);

/// <summary>
/// Tratte della giornata: <see cref="Legs"/> allineate alle tappe (la prima ha una tratta solo se c'è un punto
/// di partenza), <see cref="EndLeg"/> dall'ultima tappa (o dalla partenza) al punto di arrivo.
/// </summary>
public record DayLegs(IReadOnlyList<LegDto?> Legs, LegDto? EndLeg, int EndMinute);

/// <summary>
/// Calcola le tratte di una giornata in ordine: per i mezzi pubblici serve l'ora di partenza, che dipende
/// dalle tratte precedenti. Usa la cache dei percorsi e, se attivi, Valhalla e OpenTripPlanner; altrimenti stima.
/// I percorsi letti dalla cache restano in memoria per la richiesta (il servizio è scoped); <see cref="PrefetchAsync"/>
/// li legge in blocco per tutto il viaggio invece che uno per tratta.
/// </summary>
public class LegPlanner(
    IAppDbContext db,
    IStreetRoutingProvider street,
    ITransitRoutingProvider transit,
    RoutingAvailability availability,
    IMemoryCache memory,
    IOptions<RoutingOptions> routing,
    TimeProvider clock,
    ILogger<LegPlanner> logger)
{
    public const string SourceEstimate = "estimate";

    /// <summary>Ogni quanto si aggiorna <see cref="RouteCacheEntry.UsedAt"/> di un percorso letto dalla cache.</summary>
    public static readonly TimeSpan UsedAtResolution = TimeSpan.FromDays(1);

    /// <summary>Per quanto un percorso da o verso una Casa resta in memoria: nel database non si scrive mai.</summary>
    public static readonly TimeSpan PrivateRouteAge = TimeSpan.FromHours(24);

    /// <summary>Giri di lettura in blocco al più: ognuno scopre gli orari giusti di un'altra tratta coi mezzi pubblici.</summary>
    public const int MaxPrefetchRounds = 4;

    private static readonly JsonSerializerOptions Json = TripMutation.Json;

    /// <summary>Tempo passato ad aspettare i servizi di percorso in questa richiesta (<see cref="RoutingOptions.MaxWait"/>).</summary>
    private TimeSpan _waited;

    /// <summary>
    /// Il percorso salvato va richiesto di nuovo: senza risultato o con orari indicativi (la zona o il calendario possono
    /// essersi aggiunti dopo), oppure mezzi pubblici di una data vicina, di cui l'azienda può aver cambiato le corse.
    /// Le strade cambiano di rado e una data passata non serve più.
    /// </summary>
    public static bool IsStale(RouteCacheEntry entry, IReadOnlyList<RouteOption> options, DateOnly date, DateTimeOffset now)
    {
        var age = now - entry.CreatedAt;
        var today = DateOnly.FromDateTime(now.UtcDateTime);
        if (options.Count == 0 || options.Any(o => o.Indicative))
            return age > TimeSpan.FromDays(1);
        if (entry.Mode != TravelMode.Transit)
            return age > TimeSpan.FromDays(180);
        if (date < today)
            return false;
        return age > TimeSpan.FromDays(date <= today.AddDays(14) ? 1 : 7);
    }

    /// <summary>Percorsi già cercati nella cache in questa richiesta (null = non c'è).</summary>
    private readonly Dictionary<string, RouteCacheEntry?> _cache = new(StringComparer.Ordinal);

    /// <summary>Durante <see cref="PrefetchAsync"/>: chiavi che servono, senza leggere il database né chiamare servizi.</summary>
    private HashSet<string>? _collecting;

    /// <summary>
    /// Legge in blocco dalla cache i percorsi che servono a <paramref name="plan"/> (che calcola le giornate): lo
    /// esegue a vuoto raccogliendo le chiavi, le legge con una query sola e ripete finché ne scopre di nuove. Le
    /// chiavi dei mezzi pubblici contengono l'ora di partenza, che si conosce solo con le tratte prima: per questo
    /// più giri, al più <see cref="MaxPrefetchRounds"/>; quello che resta si legge tratta per tratta.
    /// </summary>
    public async Task PrefetchAsync(Func<Task> plan, CancellationToken ct = default)
    {
        for (var round = 0; round < MaxPrefetchRounds; round++)
        {
            var wanted = _collecting = new HashSet<string>(StringComparer.Ordinal);
            try
            {
                await plan();
            }
            finally
            {
                _collecting = null;
            }
            wanted.ExceptWith(_cache.Keys);
            if (wanted.Count == 0)
                return;
            await LoadAsync(wanted, ct);
        }
    }

    private async Task LoadAsync(IReadOnlyCollection<string> keys, CancellationToken ct)
    {
        var found = await db.RouteCache.AsNoTracking().Where(e => keys.Contains(e.Key)).ToListAsync(ct);
        foreach (var key in keys)
            _cache[key] = null;
        foreach (var entry in found)
            _cache[entry.Key] = entry;
        // Ancora in uso: la pulizia dei percorsi vecchi li lascia (al più una scrittura al giorno per percorso).
        var now = clock.GetUtcNow();
        var stale = found.Where(e => e.UsedAt < now - UsedAtResolution).Select(e => e.Key).ToList();
        if (stale.Count > 0)
            await db.RouteCache.Where(e => stale.Contains(e.Key)).ExecuteUpdateAsync(s => s.SetProperty(e => e.UsedAt, now), ct);
    }

    /// <param name="callProviders">False dentro le modifiche al viaggio: niente chiamate esterne mentre la riga è bloccata.</param>
    /// <param name="start">Punto di partenza del tratto di giornata (es. l'hotel o l'arrivo di uno spostamento), se c'è.</param>
    /// <param name="end">Punto di arrivo del tratto (es. l'hotel della sera o la partenza di uno spostamento), se c'è.</param>
    /// <param name="startMinute">Minuto da cui partono gli orari (dalla mezzanotte della giornata, anche oltre 1440).</param>
    /// <param name="delay">Ritardo del gruppo, con l'indice della tappa in <paramref name="stops"/>.</param>
    public async Task<DayLegs> PlanDayAsync(
        TripDay day,
        IReadOnlyList<Stop> stops,
        GeoPoint? start,
        GeoPoint? end,
        string timeZone,
        bool callProviders,
        CancellationToken ct = default,
        int? startMinute = null,
        (int Index, int Minutes)? delay = null)
    {
        var legs = new LegDto?[stops.Count];
        var travel = new List<int>();
        var clock = startMinute ?? day.StartTime.Hour * 60 + day.StartTime.Minute;
        var startTravel = 0;
        if (start is { } origin && stops.Count > 0)
        {
            var first = stops[0];
            legs[0] = await PlanStopLegAsync(day, origin, Point(first), first, clock, timeZone, callProviders, ct);
            startTravel = legs[0]!.DurationMinutes;
        }
        for (var i = 1; i < stops.Count; i++)
        {
            // Con il ritardo del gruppo le tratte successive partono più tardi (conta per gli orari dei mezzi pubblici).
            var schedule = DaySchedule.Compute(clock, stops.Take(i).Select(s => (s.DurationMinutes, s.FixedTime)).ToList(), travel, startTravel, delay);
            var departure = schedule[i - 1].DepartureMinute;
            var to = stops[i];
            var leg = await PlanStopLegAsync(day, Point(stops[i - 1]), Point(to), to, departure, timeZone, callProviders, ct);
            legs[i] = leg;
            travel.Add(leg.DurationMinutes);
        }

        var lastDeparture = stops.Count == 0
            ? clock
            : DaySchedule.Compute(clock, stops.Select(s => (s.DurationMinutes, s.FixedTime)).ToList(), travel, startTravel, delay)[^1].DepartureMinute;
        GeoPoint? from = stops.Count > 0 ? Point(stops[^1]) : start;
        if (end is not { } destination || from is null)
            return new DayLegs(legs, null, lastDeparture);
        var endLeg = await PlanLegAsync(day.DefaultMode, true, day.Date, from, destination, 0, [], lastDeparture, false, timeZone, callProviders, ct);
        return new DayLegs(legs, endLeg, lastDeparture + endLeg.DurationMinutes);
    }

    private static GeoPoint Point(Stop stop) => new(stop.Location.Y, stop.Location.X);

    private Task<LegDto> PlanStopLegAsync(TripDay day, GeoPoint a, GeoPoint b, Stop to, int departureMinute, string timeZone, bool callProviders, CancellationToken ct) =>
        PlanLegAsync(to.ArrivalMode ?? day.DefaultMode, to.ArrivalMode is null, day.Date, a, b, to.RouteOption, to.Via, departureMinute, false, timeZone, callProviders, ct);

    /// <summary>
    /// Tratta libera di uno spostamento: partendo a <paramref name="at"/>, oppure arrivando entro <paramref name="at"/>
    /// con <paramref name="arriveBy"/> (prima di un treno o di un volo). I minuti si contano dalla mezzanotte della data
    /// locale di <paramref name="at"/> nel fuso <paramref name="timeZone"/>.
    /// </summary>
    /// <param name="isPrivate">Da o verso la Casa di qualcuno: il percorso non va nella tabella dei percorsi (né nei backup).</param>
    public Task<LegDto> PlanJourneyLegAsync(TravelMode mode, GeoPoint from, GeoPoint to, DateTimeOffset at, bool arriveBy, string timeZone, bool callProviders,
        bool isPrivate = false, CancellationToken ct = default)
    {
        var local = JourneyLeg.ToZone(at, timeZone);
        var date = DateOnly.FromDateTime(local.DateTime);
        return PlanLegAsync(mode, false, date, from, to, 0, [], local.Hour * 60 + local.Minute, arriveBy, timeZone, callProviders, ct, isPrivate);
    }

    private async Task<LegDto> PlanLegAsync(
        TravelMode mode,
        bool isDefaultMode,
        DateOnly date,
        GeoPoint a,
        GeoPoint b,
        int routeOption,
        List<Waypoint> waypoints,
        int minute,
        bool arriveBy,
        string timeZone,
        bool callProviders,
        CancellationToken ct,
        bool isPrivate = false)
    {
        var service = mode == TravelMode.Transit ? RoutingService.Transit : RoutingService.Valhalla;
        // OpenTripPlanner non usa i punti di passaggio: restano salvati ma valgono solo per piedi, bici e auto.
        var via = mode == TravelMode.Transit ? [] : waypoints.Select(w => new GeoPoint(w.Latitude, w.Longitude)).ToList();
        List<GeoPoint> locations = [a, .. via, b];
        var key = CacheKey(mode, locations, mode == TravelMode.Transit ? (date, minute) : null, arriveBy && mode == TravelMode.Transit);

        string source;
        string? reason = null;
        IReadOnlyList<RouteOption> options;

        var memoryKey = "home-route|" + key;
        RouteCacheEntry? cached = null;
        if (isPrivate)
            memory.TryGetValue(memoryKey, out cached);
        else if (!_cache.TryGetValue(key, out cached))
        {
            if (_collecting is not null)
                _collecting.Add(key);
            else
            {
                await LoadAsync([key], ct);
                cached = _cache[key];
            }
        }
        var saved = cached is null ? null : JsonSerializer.Deserialize<List<RouteOption>>(cached.Options, Json) ?? [];
        var inTime = _waited < routing.Value.MaxWait;
        var ask = (saved is null || IsStale(cached!, saved, date, clock.GetUtcNow())) && _collecting is null && callProviders && inTime
            && availability.IsUsable(service);
        if (saved is not null && !ask)
        {
            // Anche vecchio: vale più di una stima.
            options = saved;
            source = cached!.Provider;
        }
        else if (ask)
        {
            var started = Stopwatch.GetTimestamp();
            source = service == RoutingService.Transit ? "otp" : "valhalla";
            try
            {
                options = service == RoutingService.Transit
                    ? await transit.PlanAsync(a, b, date, date.ToDateTime(TimeOnly.MinValue).AddMinutes(minute), timeZone, ct, arriveBy)
                    : await street.RouteAsync(mode, locations, ct);
                availability.ReportSuccess(service);
                var entry = new RouteCacheEntry
                {
                    Key = key,
                    Mode = mode,
                    Provider = source,
                    Options = JsonSerializer.Serialize(options, Json),
                    CreatedAt = clock.GetUtcNow(),
                    UsedAt = clock.GetUtcNow(),
                };
                if (isPrivate)
                    memory.Set(memoryKey, entry, PrivateRouteAge);
                else
                {
                    await db.UpsertRouteCacheAsync(entry, ct);
                    _cache[key] = entry;
                }
            }
            catch (RoutingUnavailableException e)
            {
                logger.LogWarning(e, "Servizio di percorso {Service} non disponibile, uso la stima", service);
                availability.ReportFailure(service);
                options = saved ?? [];
                reason = "unavailable";
            }
            finally
            {
                _waited += Stopwatch.GetElapsedTime(started);
            }
        }
        else
        {
            options = [];
            source = SourceEstimate;
            reason = !availability.IsEnabled(service) ? "disabled" : callProviders && inTime ? "unavailable" : "pending";
        }

        if (options.Count == 0)
        {
            reason ??= "noRoute";
            source = SourceEstimate;
            options = [RouteEstimator.Estimate(mode, locations)];
        }
        else
            reason = null;

        // Arrivando entro un'ora: l'itinerario che parte più tardi e arriva in tempo, se nessuno ne ha scelto un altro.
        if (arriveBy && routeOption == 0 && options.Select((o, i) => (Option: o, Index: i))
                .Where(x => x.Option.EndMinute is { } e && e <= minute && x.Option.StartMinute is not null)
                .OrderByDescending(x => x.Option.StartMinute).Select(x => (int?)x.Index).FirstOrDefault() is { } latest)
            routeOption = latest;
        var index = Math.Clamp(routeOption, 0, options.Count - 1);
        var dtos = options.Select(o => ToOptionDto(o, minute, arriveBy)).ToList();
        var chosen = options[index];
        return new LegDto(
            mode,
            isDefaultMode,
            source,
            reason,
            dtos[index].DurationMinutes,
            chosen.DistanceMeters,
            index,
            dtos,
            chosen.Path,
            chosen.Steps,
            chosen.Indicative,
            via.Select(p => new[] { p.Latitude, p.Longitude }).ToArray());
    }

    private static RouteOptionDto ToOptionDto(RouteOption option, int minute, bool arriveBy = false)
    {
        // Mezzi pubblici: dalla partenza dalla tappa all'arrivo, attesa compresa (arrivando entro un'ora: dalla
        // partenza del mezzo fino a quell'ora).
        var minutes = arriveBy
            ? option.StartMinute is { } begin ? Math.Max(0, minute - begin) : (int)Math.Ceiling(option.DurationSeconds / 60.0)
            : option.EndMinute is { } end
                ? Math.Max(0, end - minute)
                : (int)Math.Ceiling(option.DurationSeconds / 60.0);
        var transfers = Math.Max(0, (option.Steps?.Count(s => s.Line is not null) ?? 0) - 1);
        return new RouteOptionDto(minutes, option.DistanceMeters, option.Summary, option.StartMinute, option.EndMinute, transfers);
    }

    internal static string CacheKey(TravelMode mode, IReadOnlyList<GeoPoint> locations, (DateOnly Date, int Minute)? departure, bool arriveBy = false)
    {
        static string P(GeoPoint p) => string.Create(CultureInfo.InvariantCulture, $"{p.Latitude:F5},{p.Longitude:F5}");
        var key = $"{mode}|{string.Join('|', locations.Select(P))}";
        key = departure is { } d ? key + string.Create(CultureInfo.InvariantCulture, $"|{d.Date:yyyy-MM-dd}|{d.Minute}") : key;
        return arriveBy ? key + "|arrive" : key;
    }
}

/// <summary>Stima in linea d'aria quando i servizi di percorso non sono disponibili.</summary>
public static class RouteEstimator
{
    /// <summary>Le strade non sono dritte: la distanza reale è in media un terzo più lunga.</summary>
    public const double DetourFactor = 1.3;

    /// <summary>In auto i primi chilometri sono in città (25 km/h), il resto su strade extraurbane (80 km/h).</summary>
    public const double CarUrbanMeters = 10_000;

    public static RouteOption Estimate(TravelMode mode, GeoPoint from, GeoPoint to) => Estimate(mode, [from, to]);

    /// <summary>Stima lungo una spezzata (punti di passaggio compresi).</summary>
    public static RouteOption Estimate(TravelMode mode, IReadOnlyList<GeoPoint> points)
    {
        var meters = points.Zip(points.Skip(1), (p, q) => GeoMath.DistanceMeters(p.Latitude, p.Longitude, q.Latitude, q.Longitude)).Sum() * DetourFactor;
        var seconds = mode switch
        {
            TravelMode.Walk => meters / KmhToMs(4.5),
            TravelMode.Bike => meters / KmhToMs(14),
            TravelMode.Car => Math.Min(meters, CarUrbanMeters) / KmhToMs(25) + Math.Max(0, meters - CarUrbanMeters) / KmhToMs(80) + 5 * 60,
            // Attesa e accesso alla fermata più la velocità commerciale urbana; a piedi se conviene.
            _ => Math.Min(meters / KmhToMs(4.5), 10 * 60 + meters / KmhToMs(18)),
        };
        return new RouteOption(
            (int)Math.Round(seconds),
            (int)Math.Round(meters),
            points.Select(p => new[] { p.Latitude, p.Longitude }).ToArray());
    }

    private static double KmhToMs(double kmh) => kmh / 3.6;
}
