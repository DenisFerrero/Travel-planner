using System.Globalization;
using System.Net.Http.Json;
using System.Text.Json.Serialization;
using TravelPlanner.Application.Weather;

namespace TravelPlanner.Infrastructure.Weather;

/// <summary>Previsioni giornaliere e orarie da Open-Meteo (https://open-meteo.com, dati CC BY 4.0).</summary>
public class OpenMeteoWeatherProvider(HttpClient http) : IWeatherProvider
{
    public async Task<IReadOnlyList<DailyWeather>> DailyAsync(double latitude, double longitude, DateOnly from, DateOnly to, string timeZone, CancellationToken ct = default)
    {
        const string daily = "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,precipitation_sum,wind_speed_10m_max";
        var url = FormattableString.Invariant(
            $"v1/forecast?latitude={latitude:0.####}&longitude={longitude:0.####}&daily={daily}&timezone={Uri.EscapeDataString(timeZone)}&start_date={from:yyyy-MM-dd}&end_date={to:yyyy-MM-dd}");
        var response = await http.GetFromJsonAsync<Response>(url, ct);
        if (response?.Daily is not { } d)
            return [];

        var days = new List<DailyWeather>();
        for (var i = 0; i < d.Time.Count; i++)
        {
            // Giorni senza dati (es. oltre l'orizzonte del modello): si saltano.
            if (At(d.WeatherCode, i) is not { } code || At(d.TemperatureMax, i) is not { } max || At(d.TemperatureMin, i) is not { } min)
                continue;
            days.Add(new DailyWeather(
                DateOnly.ParseExact(d.Time[i], "yyyy-MM-dd", CultureInfo.InvariantCulture),
                (int)code,
                max,
                min,
                At(d.PrecipitationProbability, i) is { } p ? (int)Math.Round(p) : null,
                At(d.Precipitation, i) ?? 0,
                At(d.WindSpeed, i) ?? 0));
        }
        return days;
    }

    public async Task<IReadOnlyList<HourlyWeather>> HourlyAsync(double latitude, double longitude, DateOnly from, DateOnly to, string timeZone, CancellationToken ct = default)
    {
        const string hourly = "precipitation_probability,precipitation,weather_code";
        var url = FormattableString.Invariant(
            $"v1/forecast?latitude={latitude:0.####}&longitude={longitude:0.####}&hourly={hourly}&timezone={Uri.EscapeDataString(timeZone)}&start_date={from:yyyy-MM-dd}&end_date={to:yyyy-MM-dd}");
        var response = await http.GetFromJsonAsync<Response>(url, ct);
        if (response?.Hourly is not { } h)
            return [];

        var hours = new List<HourlyWeather>();
        for (var i = 0; i < h.Time.Count; i++)
        {
            // Ore senza dati (oltre l'orizzonte del modello): si saltano.
            if (At(h.WeatherCode, i) is not { } code)
                continue;
            hours.Add(new HourlyWeather(
                DateTime.ParseExact(h.Time[i], "yyyy-MM-dd'T'HH:mm", CultureInfo.InvariantCulture),
                At(h.PrecipitationProbability, i) is { } p ? (int)Math.Round(p) : null,
                At(h.Precipitation, i) ?? 0,
                (int)code));
        }
        return hours;
    }

    private static double? At(List<double?>? values, int i) => values is not null && i < values.Count ? values[i] : null;

    private sealed class Response
    {
        [JsonPropertyName("daily")]
        public Daily? Daily { get; set; }

        [JsonPropertyName("hourly")]
        public Hourly? Hourly { get; set; }
    }

    private sealed class Hourly
    {
        [JsonPropertyName("time")]
        public List<string> Time { get; set; } = [];

        [JsonPropertyName("precipitation_probability")]
        public List<double?>? PrecipitationProbability { get; set; }

        [JsonPropertyName("precipitation")]
        public List<double?>? Precipitation { get; set; }

        [JsonPropertyName("weather_code")]
        public List<double?>? WeatherCode { get; set; }
    }

    private sealed class Daily
    {
        [JsonPropertyName("time")]
        public List<string> Time { get; set; } = [];

        [JsonPropertyName("weather_code")]
        public List<double?>? WeatherCode { get; set; }

        [JsonPropertyName("temperature_2m_max")]
        public List<double?>? TemperatureMax { get; set; }

        [JsonPropertyName("temperature_2m_min")]
        public List<double?>? TemperatureMin { get; set; }

        [JsonPropertyName("precipitation_probability_max")]
        public List<double?>? PrecipitationProbability { get; set; }

        [JsonPropertyName("precipitation_sum")]
        public List<double?>? Precipitation { get; set; }

        [JsonPropertyName("wind_speed_10m_max")]
        public List<double?>? WindSpeed { get; set; }
    }
}
