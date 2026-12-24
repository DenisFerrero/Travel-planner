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

    /// <summary>Probabilità oraria (%) da cui un'ora conta come piovosa (oppure almeno 1 mm di pioggia nell'ora).</summary>
    public int RainProbability { get; set; } = 60;

    /// <summary>Avvisi di pioggia al gruppo (la sera prima o la mattina); con il meteo spento non partono comunque.</summary>
    public bool RainAlerts { get; set; } = true;

    /// <summary>Ogni quanto il server controlla le giornate di oggi e domani.</summary>
    public TimeSpan RainCheckInterval { get; set; } = TimeSpan.FromMinutes(30);
}

/// <summary>Previsione di un giorno in un punto. <see cref="Code"/>: codice meteo WMO (0 sereno … 99 temporale con grandine).</summary>
public record DailyWeather(DateOnly Date, int Code, double TemperatureMax, double TemperatureMin, int? PrecipitationProbability, double Precipitation, double WindMax);

/// <summary>Previsione di un'ora in un punto; <see cref="Time"/> è l'inizio dell'ora, nel fuso del viaggio.</summary>
public record HourlyWeather(DateTime Time, int? PrecipitationProbability, double Precipitation, int Code);

/// <summary>Previsioni giornaliere e orarie (Open-Meteo nell'infrastruttura).</summary>
public interface IWeatherProvider
{
    Task<IReadOnlyList<DailyWeather>> DailyAsync(double latitude, double longitude, DateOnly from, DateOnly to, string timeZone, CancellationToken ct = default);

    /// <summary>Ore dei giorni da <paramref name="from"/> a <paramref name="to"/> compresi.</summary>
    Task<IReadOnlyList<HourlyWeather>> HourlyAsync(double latitude, double longitude, DateOnly from, DateOnly to, string timeZone, CancellationToken ct = default);
}

/// <summary>
/// Pioggia prevista mentre si visita una tappa all'aperto: da <see cref="FromMinute"/> (minuti dalla mezzanotte della
/// giornata, come gli orari delle tappe), con la probabilità più alta e i millimetri delle ore della visita.
/// </summary>
public record StopRainDto(Guid StopId, string Name, int FromMinute, int Probability, double Precipitation);

/// <summary>
/// Meteo di una giornata nel punto in cui si trova (prima tappa o partenza). Temperature in °C, pioggia in mm, vento in km/h.
/// <see cref="Rain"/>: tappe all'aperto sotto la pioggia nelle ore della visita (null = previsione oraria non disponibile).
/// </summary>
public record DayWeatherDto(
    Guid DayId,
    DateOnly Date,
    string Place,
    int Code,
    double TemperatureMax,
    double TemperatureMin,
    int? PrecipitationProbability,
    double Precipitation,
    double WindMax,
    List<StopRainDto>? Rain = null);

/// <summary>
/// Meteo del viaggio: solo le giornate dentro l'orizzonte della previsione. <see cref="Available"/> = servizio attivo;
/// <see cref="Source"/> va citata (licenza CC BY 4.0).
/// </summary>
public record TripWeatherDto(bool Available, string Source, List<DayWeatherDto> Days);

/// <summary>
/// Previsioni per le giornate del viaggio, una richiesta per zona (posizioni arrotondate a circa 10 km). Per le
/// tappe all'aperto si guarda anche la previsione oraria nelle ore della visita.
/// </summary>
public class WeatherService(
    IAppDbContext db,
    TripMutator mutator,
    TripDtoBuilder dtos,
    IWeatherProvider provider,
    IMemoryCache cache,
    IOptions<WeatherOptions> options,
    TimeProvider clock,
    ILogger<WeatherService> logger)
{
    public const string Source = "Open-Meteo.com";

    /// <summary>Un'ora con almeno questi millimetri conta come piovosa anche con una probabilità bassa.</summary>
    public const double RainyHourMillimeters = 1.0;

    public async Task<ServiceResult<TripWeatherDto>> GetAsync(Guid userId, Guid tripId, CancellationToken ct = default)
    {
        if (await mutator.GetRoleAsync(tripId, userId, ct) is null)
            return ServiceResult<TripWeatherDto>.NotFound();
        if (!options.Value.Enabled)
            return ServiceResult<TripWeatherDto>.Ok(new TripWeatherDto(false, Source, []));

        var trip = await LoadTripAsync(tripId, ct);
        var today = Today(trip);
        var last = today.AddDays(options.Value.ForecastDays - 1);
        var fallback = trip.Days.SelectMany(d => d.Stops).OrderBy(s => s.SortOrder).FirstOrDefault();

        var wanted = new List<(TripDay Day, string Place, double Lat, double Lon)>();
        foreach (var day in trip.Days.Where(d => d.Date >= today && d.Date <= last).OrderBy(d => d.Date))
        {
            if (day.Stops.OrderBy(s => s.SortOrder).FirstOrDefault() is { } first)
                wanted.Add((day, first.Name, first.Location.Y, first.Location.X));
            else if (DayAnchors.Start(day, trip.Lodgings) is { } anchor)
                wanted.Add((day, anchor.Name, anchor.Latitude, anchor.Longitude));
            else if (fallback is not null)
                wanted.Add((day, fallback.Name, fallback.Location.Y, fallback.Location.X));
        }

        var rain = await RainAsync(trip, wanted.Select(w => w.Day).ToList(), ct);
        var result = new List<DayWeatherDto>();
        foreach (var area in wanted.GroupBy(w => (Math.Round(w.Lat, 1), Math.Round(w.Lon, 1))))
        {
            var from = area.Min(w => w.Day.Date);
            var to = area.Max(w => w.Day.Date);
            var forecast = await ForecastAsync(area.Key.Item1, area.Key.Item2, from, to, trip.TimeZone, ct);
            foreach (var (day, place, _, _) in area)
                if (forecast.FirstOrDefault(f => f.Date == day.Date) is { } f)
                    result.Add(new DayWeatherDto(day.Id, day.Date, place, f.Code, f.TemperatureMax, f.TemperatureMin, f.PrecipitationProbability, f.Precipitation,
                        f.WindMax, rain.GetValueOrDefault(day.Id)));
        }
        return ServiceResult<TripWeatherDto>.Ok(new TripWeatherDto(true, Source, [.. result.OrderBy(d => d.Date)]));
    }

    /// <summary>Viaggio con quanto serve per orari e previsioni.</summary>
    internal Task<Trip> LoadTripAsync(Guid tripId, CancellationToken ct) =>
        db.Trips.AsNoTracking()
            .Include(t => t.Days).ThenInclude(d => d.Stops)
            .Include(t => t.Lodgings)
            .Include(t => t.Journeys).ThenInclude(j => j.Legs)
            .FirstAsync(t => t.Id == tripId, ct);

    /// <summary>Oggi nel fuso della destinazione.</summary>
    internal DateOnly Today(Trip trip) => DateOnly.FromDateTime(TimeZoneInfo.ConvertTime(clock.GetUtcNow(), Zone(trip)).DateTime);

    internal static TimeZoneInfo Zone(Trip trip) => TimeZoneInfo.TryFindSystemTimeZoneById(trip.TimeZone, out var z) ? z : TimeZoneInfo.Utc;

    /// <summary>
    /// Tappe all'aperto sotto la pioggia, per giornata: lista vuota se non ce ne sono, null se la previsione oraria non
    /// è disponibile. Una richiesta per zona per tutte le giornate indicate.
    /// </summary>
    internal async Task<Dictionary<Guid, List<StopRainDto>?>> RainAsync(Trip trip, IReadOnlyList<TripDay> days, CancellationToken ct)
    {
        var result = new Dictionary<Guid, List<StopRainDto>?>();
        var outdoorDays = new List<(TripDay Day, List<Stop> Stops)>();
        foreach (var day in days)
        {
            var outdoor = day.Stops.Where(s => s.IsOutdoor).ToList();
            if (outdoor.Count == 0)
                result[day.Id] = [];
            else
                outdoorDays.Add((day, outdoor));
        }
        if (outdoorDays.Count == 0)
            return result;

        // Le visite possono finire dopo mezzanotte: si chiede anche il giorno dopo l'ultima giornata, ma mai oltre i
        // giorni che Open-Meteo prevede: rifiuterebbe tutta la richiesta, e nessuna giornata avrebbe i segni di pioggia.
        var from = outdoorDays.Min(d => d.Day.Date);
        var to = outdoorDays.Max(d => d.Day.Date).AddDays(1);
        var last = Today(trip).AddDays(options.Value.ForecastDays - 1);
        if (to > last && last >= from)
            to = last;
        var areas = new Dictionary<(double, double, string), Dictionary<DateTime, HourlyWeather>?>();
        var journeys = await JourneyContext.ForTripAsync(db, trip, ct);
        foreach (var (day, outdoor) in outdoorDays)
        {
            var dto = await dtos.DayAsync(day, trip.Lodgings, journeys, trip.TimeZone, callProviders: true, ct);
            var times = dto.Stops.ToDictionary(s => s.Id);
            var rainy = new List<StopRainDto>();
            var available = true;
            foreach (var stop in outdoor.OrderBy(s => s.SortOrder))
            {
                // Ore della previsione nello stesso fuso degli orari della tappa (quello del luogo in cui si è).
                var zone = times[stop.Id].TimeZone ?? dto.TimeZone ?? trip.TimeZone;
                var key = (Math.Round(stop.Location.Y, 1), Math.Round(stop.Location.X, 1), zone);
                if (!areas.TryGetValue(key, out var hours))
                    areas[key] = hours = (await HourlyAsync(key.Item1, key.Item2, from, to, zone, ct))?.ToDictionary(h => h.Time);
                if (hours is null)
                {
                    available = false;
                    break;
                }
                var time = times[stop.Id];
                if (StopRain(stop, day.Date, time.ArrivalMinute, time.DepartureMinute, hours, options.Value.RainProbability) is { } rain)
                    rainy.Add(rain);
            }
            result[day.Id] = available ? rainy : null;
        }
        return result;
    }

    /// <summary>
    /// Pioggia nelle ore toccate dalla visita (almeno l'ora d'arrivo): null se nessuna è piovosa. Le ore senza dati si
    /// saltano.
    /// </summary>
    public static StopRainDto? StopRain(Stop stop, DateOnly date, int arrivalMinute, int departureMinute, IReadOnlyDictionary<DateTime, HourlyWeather> hours,
        int threshold)
    {
        var midnight = date.ToDateTime(TimeOnly.MinValue);
        var end = Math.Max(departureMinute, arrivalMinute + 1);
        int? from = null;
        var probability = 0;
        var millimeters = 0.0;
        for (var hour = arrivalMinute / 60; hour <= (end - 1) / 60; hour++)
        {
            if (!hours.TryGetValue(midnight.AddHours(hour), out var h))
                continue;
            var p = h.PrecipitationProbability ?? 0;
            probability = Math.Max(probability, p);
            millimeters += h.Precipitation;
            if (from is null && (p >= threshold || h.Precipitation >= RainyHourMillimeters))
                from = Math.Max(arrivalMinute, hour * 60);
        }
        return from is { } start ? new StopRainDto(stop.Id, stop.Name, start, probability, Math.Round(millimeters, 1)) : null;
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
        catch (Exception e) when (ExternalCalls.IsFailure(e, ct))
        {
            // Il meteo è un di più: senza risposta le giornate restano senza previsione.
            logger.LogWarning(e, "Previsioni non disponibili per {Lat},{Lon}", lat, lon);
            return [];
        }
    }

    /// <summary>Previsione oraria in cache; null se Open-Meteo non risponde.</summary>
    private async Task<IReadOnlyList<HourlyWeather>?> HourlyAsync(double lat, double lon, DateOnly from, DateOnly to, string timeZone, CancellationToken ct)
    {
        var key = $"weather-hourly:{lat:0.0}:{lon:0.0}:{from:yyyyMMdd}:{to:yyyyMMdd}:{timeZone}";
        if (cache.TryGetValue(key, out IReadOnlyList<HourlyWeather>? cached) && cached is not null)
            return cached;
        try
        {
            var forecast = await provider.HourlyAsync(lat, lon, from, to, timeZone, ct);
            cache.Set(key, forecast, options.Value.CacheDuration);
            return forecast;
        }
        catch (Exception e) when (ExternalCalls.IsFailure(e, ct))
        {
            logger.LogWarning(e, "Previsioni orarie non disponibili per {Lat},{Lon}", lat, lon);
            return null;
        }
    }
}
