using System.Text.RegularExpressions;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Domain.Currencies;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.ExchangeRates;

public class ExchangeRateOptions
{
    public const string SectionName = "ExchangeRates";

    /// <summary>Spento = nessun cambio suggerito: nelle spese in altra valuta il cambio si scrive a mano.</summary>
    public bool Enabled { get; set; } = true;

    /// <summary>Cartella dei file XML dei cambi di riferimento BCE.</summary>
    public string BaseUrl { get; set; } = "https://www.ecb.europa.eu/stats/eurofxref/";

    public TimeSpan Timeout { get; set; } = TimeSpan.FromSeconds(15);

    /// <summary>Dopo uno scaricamento riuscito non si richiede lo stesso file prima di questo intervallo.</summary>
    public TimeSpan RefreshInterval { get; set; } = TimeSpan.FromHours(3);

    /// <summary>Dopo un errore della BCE si riprova solo dopo questo intervallo.</summary>
    public TimeSpan RetryAfterFailure { get; set; } = TimeSpan.FromMinutes(10);
}

/// <summary>File dei cambi BCE: l'ultimo giorno, gli ultimi 90 giorni o tutto lo storico (dal 1999).</summary>
public enum EcbPeriod
{
    Latest,
    Last90Days,
    All,
}

/// <summary>Cambi di un giorno: unità di ogni valuta per 1 euro.</summary>
public record EcbDay(DateOnly Date, IReadOnlyDictionary<string, decimal> PerEuro);

/// <summary>Scarica i cambi di riferimento della BCE (nell'infrastruttura).</summary>
public interface IEcbRatesSource
{
    Task<IReadOnlyList<EcbDay>> FetchAsync(EcbPeriod period, CancellationToken ct = default);
}

/// <summary>
/// Cambio suggerito: 1 <see cref="From"/> = <see cref="Rate"/> <see cref="To"/>, dai cambi BCE del giorno
/// <see cref="Date"/> (l'ultimo giorno lavorativo fino alla data chiesta). <see cref="Available"/> falso: nessun
/// suggerimento (servizio spento, BCE non raggiungibile o valuta che la BCE non pubblica).
/// </summary>
public record ExchangeRateDto(bool Available, string From, string To, decimal? Rate, DateOnly? Date, string Source);

/// <summary>
/// Cambi suggeriti per le spese in un'altra valuta, dai cambi di riferimento della Banca Centrale Europea. Si
/// scaricano al bisogno (mai dall'app) e restano nel database: i cambi di un giorno passato non cambiano più.
/// </summary>
public partial class ExchangeRateService(
    IAppDbContext db,
    IEcbRatesSource source,
    IMemoryCache cache,
    IOptions<ExchangeRateOptions> options,
    TimeProvider clock,
    BackgroundJobMonitor monitor,
    ILogger<ExchangeRateService> logger)
{
    public const string Source = "BCE";

    /// <summary>Giorni senza cambi (fine settimana, feste) oltre i quali un cambio non vale più per la data chiesta.</summary>
    private const int LookbackDays = 7;

    public async Task<ServiceResult<ExchangeRateDto>> SuggestAsync(string? from, string? to, DateOnly? date, CancellationToken ct = default)
    {
        var errors = new ValidationErrors();
        from = from?.Trim().ToUpperInvariant() ?? "";
        to = to?.Trim().ToUpperInvariant() ?? "";
        errors.Require(CurrencyCode().IsMatch(from), "from", "Valuta non valida: usa il codice di tre lettere, es. EUR.");
        errors.Require(CurrencyCode().IsMatch(to), "to", "Valuta non valida: usa il codice di tre lettere, es. EUR.");
        if (errors.Any)
            return ServiceResult<ExchangeRateDto>.Invalid(errors.ToDictionary());

        // Per una data futura vale il cambio più recente.
        var today = DateOnly.FromDateTime(clock.GetUtcNow().UtcDateTime);
        var target = date is { } d && d < today ? d : today;
        if (from == to)
            return Ok(new ExchangeRateDto(true, from, to, 1m, target, Source));
        if (!options.Value.Enabled)
            return Ok(Unavailable(from, to));

        var found = await FindAsync(from, to, target, ct);
        if (found is null || found.Value.Date < target)
        {
            await RefreshAsync(target, today, ct);
            found = await FindAsync(from, to, target, ct) ?? found;
        }
        return Ok(found is { } f ? new ExchangeRateDto(true, from, to, f.Rate, f.Date, Source) : Unavailable(from, to));
    }

    private static ServiceResult<ExchangeRateDto> Ok(ExchangeRateDto dto) => ServiceResult<ExchangeRateDto>.Ok(dto);

    private static ExchangeRateDto Unavailable(string from, string to) => new(false, from, to, null, null, Source);

    /// <summary>Il giorno più recente, fino a <paramref name="target"/>, con i cambi di entrambe le valute.</summary>
    private async Task<(DateOnly Date, decimal Rate)?> FindAsync(string from, string to, DateOnly target, CancellationToken ct)
    {
        var needed = new[] { from, to }.Where(c => c != "EUR").ToArray();
        var since = target.AddDays(-LookbackDays);
        var rows = await db.ExchangeRates.AsNoTracking()
            .Where(r => r.Date <= target && r.Date >= since && needed.Contains(r.Currency))
            .ToListAsync(ct);
        foreach (var day in rows.GroupBy(r => r.Date).OrderByDescending(g => g.Key))
        {
            var perEuro = day.ToDictionary(r => r.Currency, r => r.PerEuro);
            perEuro["EUR"] = 1m;
            if (perEuro.ContainsKey(from) && perEuro.ContainsKey(to))
                return (day.Key, Cross(perEuro[from], perEuro[to]));
        }
        return null;
    }

    /// <summary>Cifre significative del cambio suggerito: più di quante ne pubblica la BCE (di solito 5 o 6).</summary>
    private const int SignificantDigits = 10;

    /// <summary>
    /// Quanti "to" vale 1 "from", con i cambi per 1 euro di entrambe. Arrotondato a cifre significative (al più i
    /// decimali che la spesa salva): con un numero fisso di decimali 1 IDR = 0,0000584 EUR perderebbe fino all'1%.
    /// </summary>
    public static decimal Cross(decimal fromPerEuro, decimal toPerEuro) => Significant(toPerEuro / fromPerEuro);

    private static decimal Significant(decimal value)
    {
        if (value <= 0)
            return value;
        var magnitude = (int)Math.Floor(Math.Log10((double)value));
        var decimals = Math.Clamp(SignificantDigits - 1 - magnitude, 0, Expense.RateDecimals);
        return Math.Round(value, decimals, MidpointRounding.AwayFromZero) / 1.000000000000000000000000000000000m;
    }

    /// <summary>
    /// Scarica il file più piccolo che contiene la data e salva i giorni mancanti. Un file già scaricato di recente
    /// (o che ha appena dato errore) non si richiede: le richieste non bloccano mai la spesa.
    /// </summary>
    private async Task RefreshAsync(DateOnly target, DateOnly today, CancellationToken ct)
    {
        var period = target >= today.AddDays(-3) ? EcbPeriod.Latest
            : target >= today.AddDays(-85) ? EcbPeriod.Last90Days
            : EcbPeriod.All;
        var key = period == EcbPeriod.All ? $"ecb:{period}:{target:yyyyMMdd}" : $"ecb:{period}";
        if (cache.TryGetValue(key, out _))
            return;

        IReadOnlyList<EcbDay> days;
        try
        {
            days = await source.FetchAsync(period, ct);
        }
        catch (Exception e) when (e is HttpRequestException or TaskCanceledException or IOException or FormatException or System.Xml.XmlException)
        {
            logger.LogWarning(e, "Cambi BCE non disponibili ({Period})", period);
            cache.Set(key, false, options.Value.RetryAfterFailure);
            monitor.Failed(BackgroundJob.ExchangeRates, e);
            return;
        }
        cache.Set(key, true, options.Value.RefreshInterval);
        monitor.Report(BackgroundJob.ExchangeRates, count: days.Count);

        // Dallo storico completo servono solo i giorni intorno alla data chiesta.
        if (period == EcbPeriod.All)
            days = [.. days.Where(d => d.Date >= target.AddDays(-LookbackDays) && d.Date <= target)];
        if (days.Count == 0)
            return;
        var first = days.Min(d => d.Date);
        var stored = (await db.ExchangeRates.Where(r => r.Date >= first).Select(r => r.Date).Distinct().ToListAsync(ct)).ToHashSet();
        foreach (var day in days.Where(d => !stored.Contains(d.Date)))
            foreach (var (currency, perEuro) in day.PerEuro.Where(r => r.Key != "EUR" && r.Value > 0))
                db.ExchangeRates.Add(new ExchangeRate { Date = day.Date, Currency = currency, PerEuro = perEuro });
        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException e)
        {
            // Un'altra richiesta ha salvato gli stessi giorni nel frattempo.
            logger.LogDebug(e, "Cambi BCE già salvati");
            db.ChangeTracker.Clear();
        }
    }

    [GeneratedRegex("^[A-Z]{3}$")]
    private static partial Regex CurrencyCode();
}
