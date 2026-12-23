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
    public void NormalDays_DoNotDependOnTheTimeLimit()
    {
        // Prima, con il server carico, il tempo scadeva senza una soluzione e l'ordine attuale sembrava il migliore.
        Assert.Equal([0, 2, 4, 3, 1], _solver.Solve(Line([0, 4, 1, 3, 2]), TimeSpan.Zero));
        Assert.Equal([0, 5, 2, 7, 4, 3, 6, 1], _solver.Solve(Line([0, 7, 2, 5, 4, 1, 6, 3]), TimeSpan.Zero));
    }

    [Fact]
    public void AnOrderAlreadyBest_StaysAsItIs()
    {
        // Tutte le tappe nello stesso posto: ogni ordine costa uguale, si tiene quello attuale.
        Assert.Equal([0, 1, 2, 3, 4], _solver.Solve(Line([1, 1, 1, 1, 1], keepFirst: false), Limit));
    }

    [Fact]
    public void RoundTripFromTheHotel_KeepsTheCurrentDirection_WhenBothCostTheSame()
    {
        // Hotel in posizione 5, tappe 0, 2, 4, 1: in avanti (0, 1, 2, 4) o al contrario il giro dura uguale.
        int[] positions = [0, 2, 4, 1];
        var toHotel = positions.Select(p => (5 - p) * 10).ToArray();
        var problem = Line(positions, keepFirst: false) with { FromStart = toHotel, ToEnd = toHotel };

        Assert.Equal([0, 3, 1, 2], _solver.Solve(problem, Limit));
    }

    [Fact]
    public void ManyStops_AreStillVisitedInOrder()
    {
        // Oltre le tappe del calcolo esatto, anche se OR-Tools non ha il tempo di trovare nulla.
        var order = _solver.Solve(Line([0, 9, 1, 8, 2, 7, 3, 6, 4, 5]), TimeSpan.Zero);

        Assert.Equal([0, 2, 4, 6, 8, 9, 7, 5, 3, 1], order);
    }

    [Fact]
    public void FixedTime_CountsAlsoWithOpeningHours()
    {
        // Prenotata alle 10:15 in un luogo aperto tutto il giorno: gli orari di apertura non fanno dimenticare l'orario.
        var fixedAt = new int?[] { null, null, null, 10 * 60 + 15 };
        var windows = new (int, int)?[] { null, null, null, (8 * 60, 20 * 60) };
        var order = _solver.Solve(Line([0, 1, 2, 4], fixedAt: fixedAt, windows: windows), Limit);

        Assert.Equal(3, order[1]);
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
