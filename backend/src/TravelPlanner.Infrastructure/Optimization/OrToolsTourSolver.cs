using Google.OrTools.ConstraintSolver;
using Google.Protobuf.WellKnownTypes;
using TravelPlanner.Application.Optimization;

namespace TravelPlanner.Infrastructure.Optimization;

/// <summary>
/// Ordine di visita con Google OR-Tools: un solo "veicolo" (il viaggiatore) che parte da un nodo fittizio
/// e finisce in un altro, così inizio e fine sono liberi o vincolati alla prima/ultima tappa.
/// Costo: minuti di spostamento più durata complessiva della giornata (attese comprese);
/// arrivare dopo un orario fisso o fuori dagli orari di apertura costa molto di più.
/// La ricerca ha un limite di tempo reale: su un server carico può scadere senza aver trovato nulla. Per questo fino a
/// <see cref="ExactTour.MaxStops"/> tappe si usa <see cref="ExactTour"/>, e oltre si parte da <see cref="LocalSearchTour"/>.
/// </summary>
public class OrToolsTourSolver : ITourSolver
{
    /// <summary>Penalità per minuto di ritardo su un orario fisso.</summary>
    public const long LatePenalty = 100;

    /// <summary>Penalità per minuto oltre la chiusura (visita che finirebbe a luogo chiuso).</summary>
    public const long ClosedPenalty = 50;

    public int[] Solve(TourProblem problem, TimeSpan timeLimit, CancellationToken ct = default)
    {
        var n = problem.Count;
        if (n <= 1 || (n == 2 && problem.FromStart is null && problem.ToEnd is null))
            return Enumerable.Range(0, n).ToArray();
        if (n <= ExactTour.MaxStops)
            return ExactTour.Solve(problem, ct);
        var steady = LocalSearchTour.Solve(problem, ct);
        return Search(problem, timeLimit, ct) is { } found && LocalSearchTour.Cost(problem, found) < LocalSearchTour.Cost(problem, steady) ? found : steady;
    }

    /// <summary>
    /// Regole di una visita: non inizia prima di Earliest (orario fisso, apertura), e ogni minuto dopo Latest costa
    /// Penalty. Con un orario fisso conta quello, non la chiusura del luogo.
    /// </summary>
    internal static (int Earliest, int? Latest, long Penalty) VisitRules(TourProblem problem, int i)
    {
        var earliest = problem.StartMinute;
        if (problem.Window[i] is { } opening)
            earliest = Math.Max(earliest, opening.Open);
        if (problem.FixedMinute[i] is { } fixedAt)
            return (Math.Max(earliest, fixedAt), fixedAt, LatePenalty);
        if (problem.Window[i] is { } window)
            return (earliest, Math.Max(window.Open, window.Close - problem.Service[i]), ClosedPenalty);
        return (earliest, null, 0);
    }

    /// <summary>Costo di finire la giornata dopo l'ora in cui essere alla partenza.</summary>
    internal static long EndPenalty(TourProblem problem, long end) => problem.EndBy is { } by ? Math.Max(0, end - by) * LatePenalty : 0;

    /// <summary>Ricerca di OR-Tools; null se il tempo scade prima di una soluzione.</summary>
    internal static int[]? Search(TourProblem problem, TimeSpan timeLimit, CancellationToken ct = default)
    {
        var n = problem.Count;
        int startNode = n, endNode = n + 1;
        var manager = new RoutingIndexManager(n + 2, 1, [startNode], [endNode]);
        var routing = new RoutingModel(manager);

        long Travel(int from, int to) => (from, to) switch
        {
            _ when from < n && to < n => problem.Travel[from, to],
            _ when from == startNode && to < n => problem.FromStart?[to] ?? 0,
            _ when to == endNode && from < n => problem.ToEnd?[from] ?? 0,
            _ => 0,
        };

        var travelCallback = routing.RegisterTransitCallback((from, to) => Travel(manager.IndexToNode(from), manager.IndexToNode(to)));
        routing.SetArcCostEvaluatorOfAllVehicles(travelCallback);

        // Tempo: arrivo al nodo successivo = inizio visita + durata + spostamento (le attese sono slack).
        var timeCallback = routing.RegisterTransitCallback((from, to) =>
        {
            var a = manager.IndexToNode(from);
            var b = manager.IndexToNode(to);
            return (a < n ? problem.Service[a] : 0) + Travel(a, b);
        });
        const long horizon = 3 * 1440;
        routing.AddDimension(timeCallback, 1440, horizon, false, "Time");
        var time = routing.GetDimensionOrDie("Time");
        time.SetSpanCostCoefficientForAllVehicles(1);
        time.CumulVar(routing.Start(0)).SetRange(problem.StartMinute, problem.StartMinute);

        for (var i = 0; i < n; i++)
        {
            var index = manager.NodeToIndex(i);
            var (earliest, latest, penalty) = VisitRules(problem, i);
            if (latest is { } bound)
                time.SetCumulVarSoftUpperBound(index, bound, penalty);
            time.CumulVar(index).SetMin(earliest);
        }

        if (problem.EndBy is { } endBy)
            time.SetCumulVarSoftUpperBound(routing.End(0), endBy, LatePenalty);

        if (problem.KeepFirst)
            routing.NextVar(routing.Start(0)).SetValues([manager.NodeToIndex(0)]);
        if (problem.KeepLast)
            routing.NextVar(manager.NodeToIndex(n - 1)).SetValues([routing.End(0)]);

        var parameters = operations_research_constraint_solver.DefaultRoutingSearchParameters();
        parameters.FirstSolutionStrategy = FirstSolutionStrategy.Types.Value.PathCheapestArc;
        parameters.LocalSearchMetaheuristic = LocalSearchMetaheuristic.Types.Value.GuidedLocalSearch;
        // La ricerca guidata usa tutto il tempo concesso: per poche tappe ne basta molto meno.
        parameters.TimeLimit = Duration.FromTimeSpan(TimeSpan.FromMilliseconds(Math.Min(timeLimit.TotalMilliseconds, 120.0 * n)));

        ct.ThrowIfCancellationRequested();
        var solution = routing.SolveWithParameters(parameters);
        if (solution is null)
            return null;

        var order = new List<int>(n);
        var current = solution.Value(routing.NextVar(routing.Start(0)));
        while (!routing.IsEnd(current))
        {
            order.Add(manager.IndexToNode(current));
            current = solution.Value(routing.NextVar(current));
        }
        return order.ToArray();
    }
}
