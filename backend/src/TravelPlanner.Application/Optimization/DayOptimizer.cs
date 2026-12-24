using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Routing;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Optimization;

/// <param name="KeepFirst">La prima tappa resta la prima (predefinito: sì se la giornata non ha un punto di partenza).</param>
/// <param name="KeepLast">L'ultima tappa resta l'ultima.</param>
public record OptimizeInput(bool? KeepFirst, bool? KeepLast);

public record OptimizedStopDto(Guid Id, string Name, int ArrivalMinute, int DepartureMinute, int TravelMinutes, int LateMinutes, string? Opening);

/// <summary>
/// Valutazione di un ordine di visita con i tempi della matrice. <see cref="EndMinute"/>: arrivo al punto di arrivo
/// se c'è, altrimenti fine dell'ultima visita; <see cref="EndTravelMinutes"/>: tratta verso il punto di arrivo.
/// </summary>
public record TourSummaryDto(List<OptimizedStopDto> Stops, int TravelMinutes, int EndMinute, int LateMinutes, int OpeningIssues, int EndTravelMinutes = 0);

/// <summary>
/// Proposta di riordino. <see cref="Improved"/> falso = l'ordine attuale è già il migliore trovato (Proposed = Current).
/// <see cref="Source"/>: valhalla, otp oppure estimate (tempi in linea d'aria).
/// </summary>
/// <see cref="Start"/> ed <see cref="End"/>: nomi dei punti di partenza e arrivo fissi della giornata (es. l'hotel).
public record OptimizationDto(TravelMode Mode, string Source, bool Improved, TourSummaryDto Current, TourSummaryDto Proposed, string? Start = null, string? End = null);

/// <summary>Propone l'ordine di visita migliore per una giornata; non modifica nulla (si applica con il riordino).</summary>
public class DayOptimizer(
    IAppDbContext db,
    TripMutator mutator,
    TripDtoBuilder dtos,
    IStreetRoutingProvider street,
    ITransitRoutingProvider transit,
    RoutingAvailability availability,
    ITourSolver solver,
    IOptions<OptimizationOptions> options,
    ILogger<DayOptimizer> logger)
{
    public const int MinStops = 3;

    public async Task<ServiceResult<OptimizationDto>> OptimizeAsync(Guid userId, Guid tripId, Guid dayId, OptimizeInput input, CancellationToken ct = default)
    {
        var role = await mutator.GetRoleAsync(tripId, userId, ct);
        if (role is null)
            return ServiceResult<OptimizationDto>.NotFound();
        if (role < TripRole.Editor)
            return ServiceResult<OptimizationDto>.Forbidden();

        var day = await db.TripDays.AsNoTracking().Include(d => d.Stops).FirstOrDefaultAsync(d => d.Id == dayId && d.TripId == tripId, ct);
        if (day is null)
            return ServiceResult<OptimizationDto>.NotFound();
        var stops = day.Stops.OrderBy(s => s.SortOrder).ToList();
        if (stops.Count < MinStops)
            return ServiceResult<OptimizationDto>.Invalid(new() { ["stops"] = [$"Servono almeno {MinStops} tappe per proporre un ordine diverso."] });
        var tripZone = await db.Trips.Where(t => t.Id == tripId).Select(t => t.TimeZone).FirstAsync(ct);
        var lodgings = await db.Lodgings.AsNoTracking().Where(l => l.TripId == tripId).ToListAsync(ct);
        // Partenza, arrivo e ora come nella giornata: dopo lo spostamento con cui comincia, fino a quello con cui finisce.
        var trace = await dtos.TraceAsync(day, lodgings, await JourneyContext.LoadAsync(db, tripId, ct), tripZone, ct);
        if (trace.Split)
            return ServiceResult<OptimizationDto>.Invalid(new()
            {
                ["stops"] = ["Con uno spostamento tra le tappe l'ordine non si può ottimizzare: metti lo spostamento all'inizio o alla fine della giornata."],
            });
        var origin = trace.Origin;
        var destination = trace.Destination;
        // Orari dei mezzi pubblici nell'ora del luogo, come quelli della giornata.
        var timeZone = trace.Zone;

        var mode = day.DefaultMode;
        var n = stops.Count;
        // Le tappe, poi eventualmente partenza e arrivo: una sola matrice per tutti.
        var points = stops.Select(s => new GeoPoint(s.Location.Y, s.Location.X)).ToList();
        int? originIndex = null, destinationIndex = null;
        if (origin is not null)
        {
            originIndex = points.Count;
            points.Add(origin);
        }
        if (destination is not null)
        {
            destinationIndex = points.Count;
            points.Add(destination);
        }
        var (full, source) = await MatrixAsync(mode, points, day, timeZone, ct);
        var travel = new int[n, n];
        for (var i = 0; i < n; i++)
            for (var j = 0; j < n; j++)
                travel[i, j] = full[i, j];
        var start = trace.StartMinute;
        var hours = stops.Select(s => OpeningHours.Parse(s.OpeningHours)).ToList();

        var problem = new TourProblem(
            travel,
            stops.Select(s => s.DurationMinutes).ToArray(),
            start,
            stops.Select(s => s.FixedTime is { } f ? (int?)DaySchedule.FixedMinute(start, f.Hour * 60 + f.Minute) : null).ToArray(),
            hours.Select(h => Window(h, day.Date.DayOfWeek)).ToArray(),
            input.KeepFirst ?? origin is null,
            input.KeepLast ?? false,
            originIndex is { } o ? Enumerable.Range(0, n).Select(j => full[o, j]).ToArray() : null,
            destinationIndex is { } d ? Enumerable.Range(0, n).Select(i => full[i, d]).ToArray() : null,
            trace.EndBy);

        var identity = Enumerable.Range(0, stops.Count).ToArray();
        var order = await Task.Run(() => solver.Solve(problem, options.Value.TimeLimit, ct), ct);
        if (order.Length != stops.Count || order.Distinct().Count() != stops.Count)
            order = identity;

        var current = Evaluate(identity, stops, hours, problem, day.Date);
        var proposed = Evaluate(order, stops, hours, problem, day.Date);
        // Mai proporre un ordine peggiore di quello attuale secondo la stessa valutazione.
        var improved = !order.SequenceEqual(identity) && Score(proposed) < Score(current);
        return ServiceResult<OptimizationDto>.Ok(new OptimizationDto(mode, source, improved, current, improved ? proposed : current, trace.OriginName, trace.DestinationName));
    }

    /// <summary>Ritardi e orari di apertura contano più dei minuti di spostamento.</summary>
    internal static int Score(TourSummaryDto t) => t.LateMinutes * 100 + t.OpeningIssues * 300 + t.TravelMinutes;

    private static (int Open, int Close)? Window(OpeningHours? hours, DayOfWeek day)
    {
        var intervals = hours?.On(day);
        return intervals is { Count: > 0 } ? (intervals.Min(i => i.Open), intervals.Max(i => i.Close)) : null;
    }

    private static TourSummaryDto Evaluate(int[] order, List<Stop> stops, List<OpeningHours?> hours, TourProblem problem, DateOnly date)
    {
        var travel = order.Zip(order.Skip(1), (a, b) => problem.Travel[a, b]).ToList();
        var startTravel = problem.FromStart?[order[0]] ?? 0;
        var endTravel = problem.ToEnd?[order[^1]] ?? 0;
        var schedule = DaySchedule.Compute(problem.StartMinute, order.Select(i => (stops[i].DurationMinutes, stops[i].FixedTime)).ToList(), travel, startTravel);
        var result = new List<OptimizedStopDto>();
        var issues = 0;
        for (var k = 0; k < order.Length; k++)
        {
            var i = order[k];
            var check = hours[i]?.Check(date.DayOfWeek, schedule[k].ArrivalMinute, schedule[k].DepartureMinute);
            var opening = check is null || check.Status == OpeningStatus.Open ? null : char.ToLowerInvariant(check.Status.ToString()[0]) + check.Status.ToString()[1..];
            if (opening is not null)
                issues++;
            result.Add(new OptimizedStopDto(stops[i].Id, stops[i].Name, schedule[k].ArrivalMinute, schedule[k].DepartureMinute,
                k == 0 ? startTravel : travel[k - 1], schedule[k].LateMinutes, opening));
        }
        // Arrivare tardi alla partenza del biglietto conta come il ritardo a una tappa.
        var end = schedule[^1].DepartureMinute + endTravel;
        var late = schedule.Sum(s => s.LateMinutes) + (problem.EndBy is { } by ? Math.Max(0, end - by) : 0);
        return new TourSummaryDto(result, startTravel + travel.Sum() + endTravel, end, late, issues, endTravel);
    }

    /// <summary>Matrice dei tempi in minuti: Valhalla o OpenTripPlanner se disponibili, altrimenti stima.</summary>
    private async Task<(int[,] Travel, string Source)> MatrixAsync(TravelMode mode, List<GeoPoint> points, TripDay day, string timeZone, CancellationToken ct)
    {
        var n = points.Count;
        var matrix = new int[n, n];
        for (var i = 0; i < n; i++)
            for (var j = 0; j < n; j++)
                matrix[i, j] = i == j ? 0 : Minutes(RouteEstimator.Estimate(mode, points[i], points[j]).DurationSeconds);

        var service = mode == TravelMode.Transit ? RoutingService.Transit : RoutingService.Valhalla;
        if (!availability.IsUsable(service))
            return (matrix, LegPlanner.SourceEstimate);

        try
        {
            if (mode != TravelMode.Transit)
            {
                var seconds = await street.MatrixAsync(mode, points, ct);
                for (var i = 0; i < n; i++)
                    for (var j = 0; j < n; j++)
                        if (i != j && seconds[i][j] is { } s)
                            matrix[i, j] = Minutes(s);
                availability.ReportSuccess(service);
                return (matrix, "valhalla");
            }

            if (n > options.Value.MaxTransitStops)
                return (matrix, LegPlanner.SourceEstimate);
            // Una ricerca per coppia, poche alla volta; si parte a metà mattina come riferimento.
            var departure = day.Date.ToDateTime(day.StartTime).AddHours(1);
            using var gate = new SemaphoreSlim(4);
            var tasks = new List<Task>();
            for (var i = 0; i < n; i++)
                for (var j = 0; j < n; j++)
                {
                    if (i == j)
                        continue;
                    var (a, b) = (i, j);
                    tasks.Add(Task.Run(async () =>
                    {
                        await gate.WaitAsync(ct);
                        try
                        {
                            var plans = await transit.PlanAsync(points[a], points[b], day.Date, departure, timeZone, ct);
                            var start = departure.Hour * 60 + departure.Minute;
                            if (plans.Where(p => p.EndMinute is not null).Select(p => p.EndMinute!.Value - start).DefaultIfEmpty(-1).Min() is var best and >= 0)
                                matrix[a, b] = best;
                        }
                        finally
                        {
                            gate.Release();
                        }
                    }, ct));
                }
            await Task.WhenAll(tasks);
            availability.ReportSuccess(service);
            return (matrix, "otp");
        }
        catch (RoutingUnavailableException e)
        {
            logger.LogWarning(e, "Matrice dei tempi non disponibile da {Service}, uso la stima", service);
            availability.ReportFailure(service);
            return (matrix, LegPlanner.SourceEstimate);
        }
    }

    private static int Minutes(int seconds) => (int)Math.Ceiling(seconds / 60.0);
}
