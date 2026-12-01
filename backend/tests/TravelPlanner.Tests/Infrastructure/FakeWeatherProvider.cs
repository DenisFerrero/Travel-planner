using System.Collections.Concurrent;
using TravelPlanner.Application.Weather;

namespace TravelPlanner.Tests.Infrastructure;

/// <summary>
/// Previsioni inventate: temperatura massima = giorno del mese, codice 61 (pioggia) nei giorni pari. Ora per ora,
/// nei giorni pari piove dalle 14 (80%, 1,5 mm); il resto del tempo 10%.
/// </summary>
public class FakeWeatherProvider : IWeatherProvider
{
    public ConcurrentQueue<(double Lat, double Lon, DateOnly From, DateOnly To, string TimeZone)> Calls { get; } = new();

    /// <summary>Se vero, simula Open-Meteo che non risponde.</summary>
    public bool Fail { get; set; }

    public Task<IReadOnlyList<DailyWeather>> DailyAsync(double latitude, double longitude, DateOnly from, DateOnly to, string timeZone, CancellationToken ct = default)
    {
        if (Fail)
            throw new HttpRequestException("Open-Meteo non raggiungibile");
        Calls.Enqueue((latitude, longitude, from, to, timeZone));
        var days = new List<DailyWeather>();
        for (var d = from; d <= to; d = d.AddDays(1))
            days.Add(new DailyWeather(d, d.Day % 2 == 0 ? 61 : 1, d.Day, d.Day - 8, d.Day % 2 == 0 ? 80 : 10, d.Day % 2 == 0 ? 6.5 : 0, 12));
        return Task.FromResult<IReadOnlyList<DailyWeather>>(days);
    }

    public ConcurrentQueue<(double Lat, double Lon, DateOnly From, DateOnly To, string TimeZone)> HourlyCalls { get; } = new();

    /// <summary>Se vero, simula Open-Meteo che non risponde solo alla previsione oraria.</summary>
    public bool FailHourly { get; set; }

    public Task<IReadOnlyList<HourlyWeather>> HourlyAsync(double latitude, double longitude, DateOnly from, DateOnly to, string timeZone, CancellationToken ct = default)
    {
        if (Fail || FailHourly)
            throw new HttpRequestException("Open-Meteo non raggiungibile");
        HourlyCalls.Enqueue((latitude, longitude, from, to, timeZone));
        var hours = new List<HourlyWeather>();
        for (var d = from; d <= to; d = d.AddDays(1))
            for (var h = 0; h < 24; h++)
            {
                var rain = d.Day % 2 == 0 && h >= 14;
                hours.Add(new HourlyWeather(d.ToDateTime(new TimeOnly(h, 0)), rain ? 80 : 10, rain ? 1.5 : 0, rain ? 61 : 1));
            }
        return Task.FromResult<IReadOnlyList<HourlyWeather>>(hours);
    }
}
