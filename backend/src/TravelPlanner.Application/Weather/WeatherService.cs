using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Weather;

public class WeatherOptions
{
    public const string SectionName = "Weather";

    /// <summary>Spento = l'app non mostra il meteo e nessuna posizione esce dal server.</summary>
    public bool Enabled { get; set; } = true;

    /// <summary>Istanza Open-Meteo: quella pubblica (uso non commerciale) oppure una self-hosted.</summary>
    public string BaseUrl { get; set; } = "https://api.open-meteo.com";

    public TimeSpan Timeout { get; set; } = TimeSpan.FromSeconds(8);

    /// <summary>Per quanto tempo si riusa una previsione già scaricata.</summary>
    public TimeSpan CacheDuration { get; set; } = TimeSpan.FromHours(3);

    /// <summary>Giorni di previsione disponibili da oggi (Open-Meteo arriva a 16).</summary>
    public int ForecastDays { get; set; } = 16;
}

/// <summary>Previsione di un giorno in un punto. <see cref="Code"/>: codice meteo WMO (0 sereno … 99 temporale con grandine).</summary>
public record DailyWeather(DateOnly Date, int Code, double TemperatureMax, double TemperatureMin, int? PrecipitationProbability, double Precipitation, double WindMax);

/// <summary>Previsioni giornaliere (Open-Meteo nell'infrastruttura).</summary>
public interface IWeatherProvider
{
    Task<IReadOnlyList<DailyWeather>> DailyAsync(double latitude, double longitude, DateOnly from, DateOnly to, string timeZone, CancellationToken ct = default);
}

/// <summary>Meteo di una giornata nel punto in cui si trova (prima tappa o partenza). Temperature in °C, pioggia in mm, vento in km/h.</summary>
public record DayWeatherDto(
    Guid DayId,
    DateOnly Date,
    string Place,
    int Code,
    double TemperatureMax,
    double TemperatureMin,
    int? PrecipitationProbability,
    double Precipitation,
    double WindMax);

/// <summary>
/// Meteo del viaggio: solo le giornate dentro l'orizzonte della previsione. <see cref="Available"/> = servizio attivo;
/// <see cref="Source"/> va citata (licenza CC BY 4.0).
/// </summary>
public record TripWeatherDto(bool Available, string Source, List<DayWeatherDto> Days);

/// <summary>Previsioni per le giornate del viaggio, una richiesta per zona (posizioni arrotondate a circa 10 km).</summary>
public class WeatherService(
    IAppDbContext db,
    TripMutator mutator,
    IWeatherProvider provider,
    IMemoryCache cache,
    IOptions<WeatherOptions> options,
    TimeProvider clock,
    ILogger<WeatherService> logger)
{
    public const string Source = "Open-Meteo.com";

    public async Task<ServiceResult<TripWeatherDto>> GetAsync(Guid userId, Guid tripId, CancellationToken ct = default)
    {
        if (await mutator.GetRoleAsync(tripId, userId, ct) is null)
            return ServiceResult<TripWeatherDto>.NotFound();
        if (!options.Value.Enabled)
            return ServiceResult<TripWeatherDto>.Ok(new TripWeatherDto(false, Source, []));

        var trip = await db.Trips.AsNoTracking()
            .Include(t => t.Days).ThenInclude(d => d.Stops)
            .Include(t => t.Lodgings)
            .Include(t => t.Transfers)
            .FirstAsync(t => t.Id == tripId, ct);

        var zone = TimeZoneInfo.TryFindSystemTimeZoneById(trip.TimeZone, out var z) ? z : TimeZoneInfo.Utc;
        var today = DateOnly.FromDateTime(TimeZoneInfo.ConvertTime(clock.GetUtcNow(), zone).DateTime);
        var last = today.AddDays(options.Value.ForecastDays - 1);
        var fallback = trip.Days.SelectMany(d => d.Stops).OrderBy(s => s.SortOrder).FirstOrDefault();

        var wanted = new List<(TripDay Day, string Place, double Lat, double Lon)>();
        foreach (var day in trip.Days.Where(d => d.Date >= today && d.Date <= last).OrderBy(d => d.Date))
        {
            if (day.Stops.OrderBy(s => s.SortOrder).FirstOrDefault() is { } first)
                wanted.Add((day, first.Name, first.Location.Y, first.Location.X));
            else if (DayAnchors.Start(day, trip.Lodgings, DayTransfers.For(day, trip.Transfers)) is { } anchor)
                wanted.Add((day, anchor.Name, anchor.Latitude, anchor.Longitude));
            else if (fallback is not null)
                wanted.Add((day, fallback.Name, fallback.Location.Y, fallback.Location.X));
        }

        var result = new List<DayWeatherDto>();
        foreach (var area in wanted.GroupBy(w => (Math.Round(w.Lat, 1), Math.Round(w.Lon, 1))))
        {
            var from = area.Min(w => w.Day.Date);
            var to = area.Max(w => w.Day.Date);
            var forecast = await ForecastAsync(area.Key.Item1, area.Key.Item2, from, to, trip.TimeZone, ct);
            foreach (var (day, place, _, _) in area)
                if (forecast.FirstOrDefault(f => f.Date == day.Date) is { } f)
                    result.Add(new DayWeatherDto(day.Id, day.Date, place, f.Code, f.TemperatureMax, f.TemperatureMin, f.PrecipitationProbability, f.Precipitation, f.WindMax));
        }
        return ServiceResult<TripWeatherDto>.Ok(new TripWeatherDto(true, Source, [.. result.OrderBy(d => d.Date)]));
    }

    private async Task<IReadOnlyList<DailyWeather>> ForecastAsync(double lat, double lon, DateOnly from, DateOnly to, string timeZone, CancellationToken ct)
    {
        var key = $"weather:{lat:0.0}:{lon:0.0}:{from:yyyyMMdd}:{to:yyyyMMdd}:{timeZone}";
        if (cache.TryGetValue(key, out IReadOnlyList<DailyWeather>? cached) && cached is not null)
            return cached;
        try
        {
            var forecast = await provider.DailyAsync(lat, lon, from, to, timeZone, ct);
            cache.Set(key, forecast, options.Value.CacheDuration);
            return forecast;
        }
        catch (Exception e) when (e is HttpRequestException or TaskCanceledException or System.Text.Json.JsonException)
        {
            // Il meteo è un di più: senza risposta le giornate restano senza previsione.
            logger.LogWarning(e, "Previsioni non disponibili per {Lat},{Lon}", lat, lon);
            return [];
        }
    }
}
