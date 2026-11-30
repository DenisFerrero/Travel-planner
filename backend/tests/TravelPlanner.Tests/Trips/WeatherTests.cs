using System.Net;
using System.Net.Http.Json;
using System.Text;
using Microsoft.AspNetCore.Hosting;
using TravelPlanner.Application.Trips;
using TravelPlanner.Application.Weather;
using TravelPlanner.Infrastructure.Weather;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Trips;

public class WeatherTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static async Task<TripDto> Read(HttpResponseMessage response)
    {
        Assert.True(response.IsSuccessStatusCode, await response.Content.ReadAsStringAsync());
        return (await response.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
    }

    private static async Task<TripWeatherDto> Weather(HttpClient client, Guid tripId)
    {
        var response = await client.GetAsync($"/api/trips/{tripId}/weather");
        Assert.True(response.IsSuccessStatusCode, await response.Content.ReadAsStringAsync());
        return (await response.Content.ReadFromJsonAsync<TripWeatherDto>(ApiJson.Options))!;
    }

    /// <summary>Oggi nel fuso dei viaggi di prova (Europe/Rome).</summary>
    private DateOnly Today()
    {
        var zone = TimeZoneInfo.FindSystemTimeZoneById("Europe/Rome");
        return DateOnly.FromDateTime(TimeZoneInfo.ConvertTime(factory.Clock.GetUtcNow(), zone).DateTime);
    }

    private static string Iso(DateOnly date) => date.ToString("yyyy-MM-dd");

    private int CallsAt(double lat, double lon) =>
        factory.Weather.Calls.Count(c => Math.Abs(c.Lat - lat) < 0.01 && Math.Abs(c.Lon - lon) < 0.01);

    [Fact]
    public async Task DaysInsideTheForecastHorizon_UseTheFirstStop_WithOneRequestPerArea()
    {
        var (owner, _) = await factory.CreateUserAsync();
        var today = Today();
        var trip = await Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Langhe", startDate = Iso(today.AddDays(1)), endDate = Iso(today.AddDays(20)) }));
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/stops", new { name = "Alba", latitude = 44.7003, longitude = 8.0353 }));
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/stops", new { name = "Barolo", latitude = 44.6106, longitude = 7.9431 }));

        var weather = await Weather(owner, trip.Id);

        Assert.True(weather.Available);
        Assert.Equal("Open-Meteo.com", weather.Source);
        // Previsioni per 16 giorni da oggi: il viaggio inizia domani, quindi 15 giornate su 20.
        Assert.Equal(15, weather.Days.Count);
        Assert.Equal(trip.Days.Take(15).Select(d => d.Id), weather.Days.Select(d => d.DayId));
        // Giornate senza tappe né alloggi: si usa la prima tappa del viaggio.
        Assert.All(weather.Days, d => Assert.Equal("Alba", d.Place));
        var first = weather.Days[0];
        Assert.Equal(today.AddDays(1), first.Date);
        Assert.Equal(first.Date.Day, first.TemperatureMax);
        Assert.Equal(first.Date.Day % 2 == 0 ? 61 : 1, first.Code);
        Assert.Equal(1, CallsAt(44.7, 8.0));

        // La seconda richiesta usa la cache.
        await Weather(owner, trip.Id);
        Assert.Equal(1, CallsAt(44.7, 8.0));
    }

    [Fact]
    public async Task DayWithoutStops_UsesTheLodgingWhereItStarts()
    {
        var (owner, _) = await factory.CreateUserAsync();
        var today = Today();
        var trip = await Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Torino e Milano", startDate = Iso(today), endDate = Iso(today.AddDays(2)) }));
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/stops", new { name = "Mole Antonelliana", latitude = 45.0690, longitude = 7.6933 }));
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/lodgings", new { name = "Hotel Milano", latitude = 45.4842, longitude = 9.2042, checkIn = Iso(today.AddDays(1)), nights = 1 }));

        var weather = await Weather(owner, trip.Id);

        Assert.Equal(["Mole Antonelliana", "Hotel Milano", "Hotel Milano"], weather.Days.Select(d => d.Place));
        Assert.Equal(1, CallsAt(45.1, 7.7));
        var milano = Assert.Single(factory.Weather.Calls, c => Math.Abs(c.Lat - 45.5) < 0.01 && Math.Abs(c.Lon - 9.2) < 0.01);
        Assert.Equal((today.AddDays(1), today.AddDays(2), "Europe/Rome"), (milano.From, milano.To, milano.TimeZone));
    }

    [Fact]
    public async Task PastOrFarTrips_HaveNoForecast_AndNoRequest()
    {
        var (owner, _) = await factory.CreateUserAsync();
        var start = Today().AddDays(40);
        var trip = await Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Lontano", startDate = Iso(start), endDate = Iso(start.AddDays(2)) }));
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/stops", new { name = "Aosta", latitude = 45.7372, longitude = 7.3201 }));

        var weather = await Weather(owner, trip.Id);

        Assert.True(weather.Available);
        Assert.Empty(weather.Days);
        Assert.Equal(0, CallsAt(45.7, 7.3));
    }

    [Fact]
    public async Task OnlyMembersSeeTheWeather()
    {
        var (owner, _) = await factory.CreateUserAsync();
        var (viewer, viewerUser) = await factory.CreateUserAsync();
        var (stranger, _) = await factory.CreateUserAsync();
        var today = Today();
        var trip = await Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Genova", startDate = Iso(today), endDate = Iso(today) }));
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/stops", new { name = "Acquario", latitude = 44.4102, longitude = 8.9262 }));
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = viewerUser.Email, role = "Viewer" }));

        Assert.Single((await Weather(viewer, trip.Id)).Days);
        Assert.Equal(HttpStatusCode.NotFound, (await stranger.GetAsync($"/api/trips/{trip.Id}/weather")).StatusCode);
    }

    [Fact]
    public async Task WhenOpenMeteoFails_DaysHaveNoForecast()
    {
        var (owner, _) = await factory.CreateUserAsync();
        var today = Today();
        var trip = await Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Bologna", startDate = Iso(today), endDate = Iso(today.AddDays(1)) }));
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/stops", new { name = "Due Torri", latitude = 44.4943, longitude = 11.3464 }));

        factory.Weather.Fail = true;
        try
        {
            var weather = await Weather(owner, trip.Id);
            Assert.True(weather.Available);
            Assert.Empty(weather.Days);
        }
        finally
        {
            factory.Weather.Fail = false;
        }

        // L'errore non resta in cache.
        Assert.Equal(2, (await Weather(owner, trip.Id)).Days.Count);
    }

    [Fact]
    public async Task Disabled_SaysSoWithoutCallingOpenMeteo()
    {
        using var disabled = factory.WithWebHostBuilder(b => b.UseSetting("Weather:Enabled", "false"));
        var token = (await factory.LoginAsync(disabled.CreateClient(), await factory.RegisterUserAsync())).AccessToken;
        var client = disabled.CreateClient();
        client.DefaultRequestHeaders.Authorization = new("Bearer", token);
        var today = Today();
        var trip = await Read(await client.PostAsJsonAsync("/api/trips", new { name = "Napoli", startDate = Iso(today), endDate = Iso(today) }));
        await Read(await client.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/stops", new { name = "Castel dell'Ovo", latitude = 40.8283, longitude = 14.2479 }));

        var weather = await Weather(client, trip.Id);

        Assert.False(weather.Available);
        Assert.Empty(weather.Days);
        Assert.Equal(0, CallsAt(40.8, 14.2));
    }

    [Fact]
    public async Task OpenMeteoResponse_IsRead_SkippingDaysWithoutData()
    {
        const string json = """
            {"latitude":45.06,"longitude":7.68,"daily_units":{"time":"iso8601"},
             "daily":{"time":["2027-01-15","2027-01-16","2027-01-17"],
                      "weather_code":[3,61,null],
                      "temperature_2m_max":[6.4,4.1,null],
                      "temperature_2m_min":[-1.2,0.5,null],
                      "precipitation_probability_max":[5,null,null],
                      "precipitation_sum":[0.0,7.3,null],
                      "wind_speed_10m_max":[9.8,21.4,null]}}
            """;
        var handler = new StubHandler(json);
        var provider = new OpenMeteoWeatherProvider(new HttpClient(handler) { BaseAddress = new Uri("https://meteo.example/") });

        var days = await provider.DailyAsync(45.0625, 7.6781, new DateOnly(2027, 1, 15), new DateOnly(2027, 1, 17), "Europe/Rome");

        Assert.Equal(
            [
                new DailyWeather(new DateOnly(2027, 1, 15), 3, 6.4, -1.2, 5, 0, 9.8),
                new DailyWeather(new DateOnly(2027, 1, 16), 61, 4.1, 0.5, null, 7.3, 21.4),
            ],
            days);
        Assert.Equal(
            "https://meteo.example/v1/forecast?latitude=45.0625&longitude=7.6781&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,precipitation_sum,wind_speed_10m_max&timezone=Europe%2FRome&start_date=2027-01-15&end_date=2027-01-17",
            handler.LastUri!.ToString());
    }

    private sealed class StubHandler(string json) : HttpMessageHandler
    {
        public Uri? LastUri { get; private set; }

        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            LastUri = request.RequestUri;
            return Task.FromResult(new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent(json, Encoding.UTF8, "application/json") });
        }
    }
}
