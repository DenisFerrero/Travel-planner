using TravelPlanner.Application.Optimization;
using TravelPlanner.Infrastructure.Optimization;

namespace TravelPlanner.Tests.Optimization;

public class TourSolverTests
{
    private static readonly TimeSpan Limit = TimeSpan.FromMilliseconds(500);
    private readonly OrToolsTourSolver _solver = new();

    /// <summary>Tappe lungo una strada: il tempo è la distanza tra le posizioni (10 minuti per unità).</summary>
    private static TourProblem Line(int[] positions, bool keepFirst = true, bool keepLast = false, int?[]? fixedAt = null, (int, int)?[]? windows = null)
    {
        var n = positions.Length;
        var travel = new int[n, n];
        for (var i = 0; i < n; i++)
            for (var j = 0; j < n; j++)
                travel[i, j] = Math.Abs(positions[i] - positions[j]) * 10;
        return new TourProblem(travel, Enumerable.Repeat(30, n).ToArray(), 9 * 60, fixedAt ?? new int?[n], windows ?? new (int, int)?[n], keepFirst, keepLast);
    }

    [Fact]
    public void ScrambledStopsAlongAStreet_AreVisitedInOrder()
    {
        // Posizioni 0, 4, 1, 3, 2: l'ordine attuale va avanti e indietro.
        var order = _solver.Solve(Line([0, 4, 1, 3, 2]), Limit);

        Assert.Equal([0, 2, 4, 3, 1], order);
    }

    [Fact]
    public void KeepLast_EndsAtTheLastStop()
    {
        var order = _solver.Solve(Line([0, 4, 1, 3, 2], keepLast: true), Limit);

        Assert.Equal(0, order[0]);
        Assert.Equal(4, order[^1]);
        Assert.Equal(5, order.Distinct().Count());
    }

    [Fact]
    public void FreeStart_PicksTheBestEnd()
    {
        var order = _solver.Solve(Line([2, 0, 4, 1, 3], keepFirst: false), Limit);

        // Si parte da un capo della strada.
        Assert.Contains(order[0], new[] { 1, 2 });
        Assert.Equal(5, order.Distinct().Count());
    }

    [Fact]
    public void FixedTime_ComesBeforeFartherStops()
    {
        // La tappa in fondo (posizione 4) è prenotata alle 10:15: andandoci subito si arriva alle 10:10.
        var fixedAt = new int?[] { null, null, null, 10 * 60 + 15 };
        var order = _solver.Solve(Line([0, 1, 2, 4], fixedAt: fixedAt), Limit);

        Assert.Equal(3, order[1]);
    }

    [Fact]
    public void ClosingTime_PullsTheVisitEarlier()
    {
        // Il luogo in posizione 3 chiude alle 10:30: va visitato prima degli altri.
        var windows = new (int, int)?[] { null, null, null, (9 * 60, 10 * 60 + 30) };
        var order = _solver.Solve(Line([0, 1, 2, 3], windows: windows), Limit);

        Assert.Equal(3, order[1]);
    }

    [Fact]
    public void TwoStops_StayAsTheyAre()
    {
        Assert.Equal([0, 1], _solver.Solve(Line([0, 5]), Limit));
    }
}
