using TravelPlanner.Application.Optimization;

namespace TravelPlanner.Infrastructure.Optimization;

/// <summary>
/// Ordine buono per le giornate con molte tappe, senza limite di tempo: dall'ordine attuale e da quello "sempre alla
/// tappa più vicina" sposta gruppi di tappe e inverte tratti finché il costo cala. Il risultato è sempre lo stesso;
/// la ricerca di <see cref="OrToolsTourSolver"/> può solo migliorarlo.
/// </summary>
internal static class LocalSearchTour
{
    public static int[] Solve(TourProblem problem, CancellationToken ct = default)
    {
        var current = Improve(problem, Enumerable.Range(0, problem.Count).ToArray(), ct);
        var nearest = Improve(problem, Nearest(problem), ct);
        return Cost(problem, nearest) < Cost(problem, current) ? nearest : current;
    }

    /// <summary>Costo di un ordine: spostamenti, durata della giornata (attese comprese) e penalità.</summary>
    public static long Cost(TourProblem problem, int[] order)
    {
        long minute = problem.StartMinute, cost = 0;
        for (var k = 0; k < order.Length; k++)
        {
            var i = order[k];
            var travel = k == 0 ? problem.FromStart?[i] ?? 0 : problem.Travel[order[k - 1], i];
            var (earliest, latest, penalty) = OrToolsTourSolver.VisitRules(problem, i);
            var start = Math.Max(minute + travel, earliest);
            cost += travel + (latest is { } bound ? Math.Max(0, start - bound) * penalty : 0);
            minute = start + problem.Service[i];
        }
        var back = problem.ToEnd?[order[^1]] ?? 0;
        return cost + back + (minute + back - problem.StartMinute) + OrToolsTourSolver.EndPenalty(problem, minute + back);
    }

    private static int[] Nearest(TourProblem problem)
    {
        var n = problem.Count;
        var left = Enumerable.Range(0, n).ToList();
        var order = new List<int>(n);
        if (problem.KeepFirst)
            Take(0);
        while (left.Count > 0)
        {
            var allowed = problem.KeepLast && left.Count > 1 ? left.Where(i => i != n - 1) : left;
            Take(allowed.MinBy(i => order.Count == 0 ? problem.FromStart?[i] ?? 0 : problem.Travel[order[^1], i]));
        }
        return order.ToArray();

        void Take(int i)
        {
            order.Add(i);
            left.Remove(i);
        }
    }

    private static int[] Improve(TourProblem problem, int[] order, CancellationToken ct)
    {
        var (first, last) = (problem.KeepFirst ? 1 : 0, problem.Count - (problem.KeepLast ? 2 : 1));
        var cost = Cost(problem, order);
        while (true)
        {
            ct.ThrowIfCancellationRequested();
            var (best, bestCost) = (order, cost);
            foreach (var candidate in Neighbours(order, first, last))
                if (Cost(problem, candidate) is var c && c < bestCost)
                    (best, bestCost) = (candidate, c);
            if (bestCost == cost)
                return order;
            (order, cost) = (best, bestCost);
        }
    }

    /// <summary>Tratti invertiti e gruppi di tappe consecutive (fino a 3) spostati altrove, tra le posizioni date.</summary>
    private static IEnumerable<int[]> Neighbours(int[] order, int first, int last)
    {
        for (var a = first; a < last; a++)
            for (var b = a + 1; b <= last; b++)
            {
                var reversed = (int[])order.Clone();
                Array.Reverse(reversed, a, b - a + 1);
                yield return reversed;
            }
        for (var size = 1; size <= 3; size++)
            for (var from = first; from + size - 1 <= last; from++)
                for (var to = first; to + size - 1 <= last; to++)
                {
                    if (to == from)
                        continue;
                    var moved = order.ToList();
                    moved.RemoveRange(from, size);
                    moved.InsertRange(to, order.AsSpan(from, size).ToArray());
                    yield return moved.ToArray();
                }
    }
}
