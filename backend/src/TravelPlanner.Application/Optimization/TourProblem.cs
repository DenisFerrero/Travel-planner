namespace TravelPlanner.Application.Optimization;

/// <summary>
/// Ordine di visita di una giornata come problema di percorso con finestre orarie.
/// Indici delle tappe 0..N-1 nell'ordine attuale; tempi in minuti dalla mezzanotte.
/// </summary>
/// <param name="Travel">Tempo di spostamento da i a j.</param>
/// <param name="Service">Durata della visita di ciascuna tappa.</param>
/// <param name="FixedMinute">Orario fisso: la visita non inizia prima, e arrivare dopo è penalizzato.</param>
/// <param name="Window">Apertura del luogo nel giorno (prima apertura, ultima chiusura): uscirne è penalizzato.</param>
/// <param name="KeepFirst">La prima tappa attuale resta la prima (es. partenza dall'alloggio).</param>
/// <param name="KeepLast">L'ultima tappa attuale resta l'ultima.</param>
/// <param name="FromStart">Tempo dal punto di partenza (es. l'hotel) a ciascuna tappa; null = nessun punto di partenza.</param>
/// <param name="ToEnd">Tempo da ciascuna tappa al punto di arrivo; null = nessun punto di arrivo.</param>
/// <param name="EndBy">Entro quando finire (es. l'ora in cui essere in stazione): dopo è penalizzato come un ritardo.</param>
public record TourProblem(
    int[,] Travel,
    int[] Service,
    int StartMinute,
    int?[] FixedMinute,
    (int Open, int Close)?[] Window,
    bool KeepFirst,
    bool KeepLast,
    int[]? FromStart = null,
    int[]? ToEnd = null,
    int? EndBy = null)
{
    public int Count => Service.Length;
}

/// <summary>Risolve il problema e restituisce l'ordine di visita (permutazione degli indici).</summary>
public interface ITourSolver
{
    int[] Solve(TourProblem problem, TimeSpan timeLimit, CancellationToken ct = default);
}

public class OptimizationOptions
{
    public const string SectionName = "Optimization";

    /// <summary>Tempo massimo di ricerca del solutore per ogni richiesta.</summary>
    public TimeSpan TimeLimit { get; set; } = TimeSpan.FromSeconds(2);

    /// <summary>Con i mezzi pubblici la matrice richiede una ricerca OTP per coppia: oltre questo numero di tappe si stima.</summary>
    public int MaxTransitStops { get; set; } = 8;
}
