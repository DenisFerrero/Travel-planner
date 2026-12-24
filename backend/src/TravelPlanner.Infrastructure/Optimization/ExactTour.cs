using TravelPlanner.Application.Optimization;

namespace TravelPlanner.Infrastructure.Optimization;

/// <summary>
/// Ordine migliore provando tutte le permutazioni, con lo stesso costo di <see cref="OrToolsTourSolver"/>. Per le
/// giornate normali bastano pochi millisecondi e il risultato non dipende dal carico del server; a parità di costo
/// vince l'ordine più vicino a quello attuale.
/// </summary>
internal static class ExactTour
{
    /// <summary>Oltre, le permutazioni sono troppe (8 tappe: 40.320).</summary>
    public const int MaxStops = 8;

    public static int[] Solve(TourProblem problem, CancellationToken ct = default)
    {
        var n = problem.Count;
        var order = new int[n];
        var best = Enumerable.Range(0, n).ToArray();
        var bestCost = long.MaxValue;
        var used = new bool[n];
        Visit(0, problem.StartMinute, 0);
        return best;

        // Prossima tappa in posizione depth, partendo al minuto dato con il costo (spostamenti e penalità) già speso.
        void Visit(int depth, long minute, long cost)
        {
            for (var i = 0; i < n; i++)
            {
                if (used[i] || (problem.KeepFirst && depth == 0 && i != 0) || (problem.KeepLast && (depth == n - 1) != (i == n - 1)))
                    continue;
                ct.ThrowIfCancellationRequested();
                var travel = depth == 0 ? problem.FromStart?[i] ?? 0 : problem.Travel[order[depth - 1], i];
                var visit = OrToolsTourSolver.VisitRules(problem, i);
                // Iniziare appena possibile non è mai peggio: ritardi e fine della giornata possono solo crescere.
                var start = Math.Max(minute + travel, visit.Earliest);
                var spent = cost + travel + (visit.Latest is { } latest ? Math.Max(0, start - latest) * visit.Penalty : 0);
                var end = start + problem.Service[i];
                order[depth] = i;
                if (depth == n - 1)
                {
                    var back = problem.ToEnd?[i] ?? 0;
                    var total = spent + back + (end + back - problem.StartMinute) + OrToolsTourSolver.EndPenalty(problem, end + back);
                    if (total < bestCost)
                    {
                        bestCost = total;
                        order.CopyTo(best, 0);
                    }
                }
                else if (spent + (end - problem.StartMinute) < bestCost)
                {
                    used[i] = true;
                    Visit(depth + 1, end, spent);
                    used[i] = false;
                }
            }
        }
    }
}
