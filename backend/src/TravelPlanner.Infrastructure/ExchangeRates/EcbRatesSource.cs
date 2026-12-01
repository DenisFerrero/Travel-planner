using System.Globalization;
using System.Xml.Linq;
using TravelPlanner.Application.ExchangeRates;

namespace TravelPlanner.Infrastructure.ExchangeRates;

/// <summary>
/// Cambi di riferimento della Banca Centrale Europea dai file XML ufficiali (pubblicati ogni giorno lavorativo verso
/// le 16 CET; uso libero con citazione della fonte).
/// </summary>
public class EcbRatesSource(HttpClient http) : IEcbRatesSource
{
    public async Task<IReadOnlyList<EcbDay>> FetchAsync(EcbPeriod period, CancellationToken ct = default)
    {
        var file = period switch
        {
            EcbPeriod.Latest => "eurofxref-daily.xml",
            EcbPeriod.Last90Days => "eurofxref-hist-90d.xml",
            _ => "eurofxref-hist.xml",
        };
        using var response = await http.GetAsync(file, HttpCompletionOption.ResponseHeadersRead, ct);
        response.EnsureSuccessStatusCode();
        await using var stream = await response.Content.ReadAsStreamAsync(ct);
        return Parse(await XDocument.LoadAsync(stream, LoadOptions.None, ct));
    }

    /// <summary>
    /// Legge i giorni dal formato gesmes della BCE: <c>&lt;Cube time="2026-11-27"&gt;&lt;Cube currency="USD" rate="1.0412"/&gt;…</c>.
    /// </summary>
    public static IReadOnlyList<EcbDay> Parse(XDocument document)
    {
        var days = new List<EcbDay>();
        foreach (var day in document.Descendants().Where(e => e.Name.LocalName == "Cube" && e.Attribute("time") is not null))
        {
            var date = DateOnly.ParseExact(day.Attribute("time")!.Value, "yyyy-MM-dd", CultureInfo.InvariantCulture);
            var rates = new Dictionary<string, decimal>();
            foreach (var rate in day.Elements().Where(e => e.Name.LocalName == "Cube"))
                if (rate.Attribute("currency")?.Value is { Length: 3 } currency
                    && decimal.TryParse(rate.Attribute("rate")?.Value, NumberStyles.Float, CultureInfo.InvariantCulture, out var value)
                    && value > 0)
                    rates[currency.ToUpperInvariant()] = value;
            if (rates.Count > 0)
                days.Add(new EcbDay(date, rates));
        }
        return days;
    }
}
