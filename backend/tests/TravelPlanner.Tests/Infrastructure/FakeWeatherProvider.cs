using System.Collections.Concurrent;
using TravelPlanner.Application.Weather;

namespace TravelPlanner.Tests.Infrastructure;

/// <summary>Previsioni inventate: temperatura massima = giorno del mese, codice 61 (pioggia) nei giorni pari.</summary>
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
}
