using System.Net;
using System.Net.Http.Json;
using System.Text;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Trips;
using TravelPlanner.Application.Weather;
using TravelPlanner.Domain.Notifications;
using TravelPlanner.Infrastructure.Weather;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Trips;

/// <summary>Viaggi di prova per la pioggia: nel meteo finto i giorni pari piove dalle 14.</summary>
internal static class RainTrips
{
    public static async Task<TripDto> Read(HttpResponseMessage response)
    {
        Assert.True(response.IsSuccessStatusCode, await response.Content.ReadAsStringAsync());
        return (await response.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
    }

    public static string Iso(DateOnly date) => date.ToString("yyyy-MM-dd");

    public static DateOnly Today(ApiFactory factory) =>
        DateOnly.FromDateTime(TimeZoneInfo.ConvertTime(factory.Clock.GetUtcNow(), TimeZoneInfo.FindSystemTimeZoneById("Europe/Rome")).DateTime);

    /// <summary>Primo giorno pari da dopodomani in poi: la sera prima è sempre nel futuro.</summary>
    public static DateOnly RainyDay(ApiFactory factory)
    {
        var day = Today(factory).AddDays(2);
        // Dopo il 31 viene l'1, dispari anche lui: un giorno in più non basta.
        while (day.Day % 2 != 0)
            day = day.AddDays(1);
        return day;
    }

    /// <summary>Tappa aggiunta in fondo alla giornata; restituisce il viaggio aggiornato.</summary>
    public static async Task<TripDto> AddStop(HttpClient client, TripDto trip, Guid dayId, string name, double lat, double lon, string category, int minutes) =>
        await Read(await client.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{dayId}/stops",
            new { name, latitude = lat, longitude = lon, category, durationMinutes = minutes }));
}

public class RainTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private async Task<TripWeatherDto> Weather(HttpClient client, Guid tripId)
    {
        var response = await client.GetAsync($"/api/trips/{tripId}/weather");
        Assert.True(response.IsSuccessStatusCode, await response.Content.ReadAsStringAsync());
        return (await response.Content.ReadFromJsonAsync<TripWeatherDto>(ApiJson.Options))!;
    }

    [Fact]
    public async Task OutdoorStops_InTheRainyHours_AreMarked()
    {
        var (owner, _) = await factory.CreateUserAsync();
        var today = RainTrips.Today(factory);
        var rainy = RainTrips.RainyDay(factory);
        var trip = await RainTrips.Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Torino sotto la pioggia", startDate = RainTrips.Iso(today), endDate = RainTrips.Iso(rainy.AddDays(1)) }));
        var day = trip.Days.Single(d => d.Date == rainy).Id;
        var dry = trip.Days.Single(d => d.Date == rainy.AddDays(1)).Id;

        // 9-14 al museo, poi i giardini dalle 14 passate: piove solo da lì in poi.
        await RainTrips.AddStop(owner, trip, day, "Museo Egizio", 45.0684, 7.6844, "Museum", 300);
        await RainTrips.AddStop(owner, trip, day, "Giardini Reali", 45.0730, 7.6860, "Park", 60);
        await RainTrips.AddStop(owner, trip, day, "Piazza Castello", 45.0710, 7.6855, "Sight", 30);
        trip = await RainTrips.AddStop(owner, trip, day, "Monte dei Cappuccini", 45.0596, 7.6987, "Viewpoint", 45);
        await RainTrips.AddStop(owner, trip, dry, "Parco del Valentino", 45.0545, 7.6862, "Park", 90);

        var stops = trip.Days.Single(d => d.Id == day).Stops;
        Assert.Equal([false, true, false, true], stops.Select(s => s.Outdoor));
        // La piazza è all'aperto, il belvedere (per una volta) no: si sceglie sulla tappa.
        await RainTrips.Read(await owner.PutAsJsonAsync($"/api/trips/{trip.Id}/stops/{stops[2].Id}", new { name = "Piazza Castello", durationMinutes = 30, outdoor = true }));
        trip = await RainTrips.Read(await owner.PutAsJsonAsync($"/api/trips/{trip.Id}/stops/{stops[3].Id}", new { name = "Monte dei Cappuccini", durationMinutes = 45, outdoor = false }));
        stops = trip.Days.Single(d => d.Id == day).Stops;
        Assert.Equal([false, true, true, false], stops.Select(s => s.Outdoor));

        var weather = await Weather(owner, trip.Id);

        var rain = weather.Days.Single(d => d.DayId == day).Rain!;
        Assert.Equal(["Giardini Reali", "Piazza Castello"], rain.Select(r => r.Name));
        Assert.Equal(stops[1].ArrivalMinute, rain[0].FromMinute);
        Assert.True(rain[0].FromMinute >= 14 * 60);
        Assert.All(rain, r => Assert.Equal(80, r.Probability));
        Assert.Empty(weather.Days.Single(d => d.DayId == dry).Rain!);
        // Giornate senza tappe all'aperto: nessuna richiesta oraria per loro.
        Assert.Empty(weather.Days.Single(d => d.Date == today).Rain!);
    }

    /// <summary>Open-Meteo prevede 16 giorni, oggi compreso: una data in più farebbe rifiutare tutta la richiesta.</summary>
    [Fact]
    public async Task LongTrip_NeverAsksBeyondTheForecast()
    {
        var (owner, _) = await factory.CreateUserAsync();
        var today = RainTrips.Today(factory);
        var last = today.AddDays(15);
        var trip = await RainTrips.Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Un mese in Sardegna", startDate = RainTrips.Iso(today), endDate = RainTrips.Iso(today.AddDays(29)) }));
        foreach (var date in new[] { today.AddDays(1), last })
            await RainTrips.AddStop(owner, trip, trip.Days.Single(d => d.Date == date).Id, "Spiaggia", 39.2, 9.1, "Park", 60);

        var weather = await Weather(owner, trip.Id);

        Assert.NotNull(weather.Days.Single(d => d.Date == last).Rain);
        var call = Assert.Single(factory.Weather.HourlyCalls, c => c.Lat == 39.2);
        Assert.Equal(last, call.To);
    }

    [Fact]
    public async Task WithoutTheHourlyForecast_RainIsUnknown_ButTheDayKeepsItsForecast()
    {
        var (owner, _) = await factory.CreateUserAsync();
        var rainy = RainTrips.RainyDay(factory);
        var trip = await RainTrips.Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Aosta", startDate = RainTrips.Iso(rainy), endDate = RainTrips.Iso(rainy) }));
        await RainTrips.AddStop(owner, trip, trip.Days[0].Id, "Teatro romano", 45.7375, 7.3210, "Park", 60);

        factory.Weather.FailHourly = true;
        try
        {
            var day = Assert.Single((await Weather(owner, trip.Id)).Days);
            Assert.Equal(61, day.Code);
            Assert.Null(day.Rain);
        }
        finally
        {
            factory.Weather.FailHourly = false;
        }
    }

    [Fact]
    public async Task SwapDays_ExchangesTheProgram_AndKeepsWhatBelongsToTheDate()
    {
        var (owner, _) = await factory.CreateUserAsync();
        var (viewer, viewerUser) = await factory.CreateUserAsync();
        var today = RainTrips.Today(factory);
        var trip = await RainTrips.Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Langhe", startDate = RainTrips.Iso(today.AddDays(30)), endDate = RainTrips.Iso(today.AddDays(31)) }));
        var (first, second) = (trip.Days[0].Id, trip.Days[1].Id);
        await RainTrips.Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = viewerUser.Email, role = "Viewer" }));
        await RainTrips.Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/lodgings", new { name = "Agriturismo", latitude = 44.70, longitude = 8.03, checkIn = RainTrips.Iso(today.AddDays(30)), nights = 2 }));
        await RainTrips.Read(await owner.PatchAsJsonAsync($"/api/trips/{trip.Id}/days/{first}", new { title = "Vigne", notes = "Portare gli scarponi", startTime = "08:30" }));
        await RainTrips.AddStop(owner, trip, first, "Barolo", 44.6106, 7.9431, "Viewpoint", 60);
        await RainTrips.AddStop(owner, trip, first, "La Morra", 44.6380, 7.9330, "Viewpoint", 60);
        trip = await RainTrips.AddStop(owner, trip, second, "Museo del vino", 44.6110, 7.9440, "Museum", 90);

        trip = await RainTrips.Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{first}/swap", new { otherDayId = second }));

        var (a, b) = (trip.Days.Single(d => d.Id == first), trip.Days.Single(d => d.Id == second));
        Assert.Equal(["Museo del vino"], a.Stops.Select(s => s.Name));
        Assert.Equal(["Barolo", "La Morra"], b.Stops.Select(s => s.Name));
        Assert.Equal((null, null, "09:00"), (a.Title, a.Notes, a.StartTime));
        Assert.Equal(("Vigne", "Portare gli scarponi", "08:30"), (b.Title, b.Notes, b.StartTime));
        // Le date e l'alloggio restano dove erano.
        Assert.Equal(today.AddDays(31), b.Date);
        Assert.Equal("Agriturismo", b.Start!.Name);

        Assert.Equal(HttpStatusCode.BadRequest, (await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{first}/swap", new { otherDayId = first })).StatusCode);
        var other = await RainTrips.Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Altro", startDate = RainTrips.Iso(today), endDate = RainTrips.Iso(today) }));
        var foreign = await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{first}/swap", new { otherDayId = other.Days[0].Id });
        Assert.Equal(HttpStatusCode.BadRequest, foreign.StatusCode);
        Assert.Contains("non appartiene a questo viaggio", await foreign.Content.ReadAsStringAsync());
        Assert.Equal(HttpStatusCode.Forbidden, (await viewer.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{first}/swap", new { otherDayId = second })).StatusCode);
    }

    [Fact]
    public async Task OpenMeteoHourlyResponse_IsRead_SkippingHoursWithoutData()
    {
        const string json = """
            {"latitude":45.06,"longitude":7.68,
             "hourly":{"time":["2027-01-15T13:00","2027-01-15T14:00","2027-01-15T15:00"],
                       "precipitation_probability":[20,85,null],
                       "precipitation":[0.0,2.4,null],
                       "weather_code":[3,63,null]}}
            """;
        var handler = new StubHandler(json);
        var provider = new OpenMeteoWeatherProvider(new HttpClient(handler) { BaseAddress = new Uri("https://meteo.example/") });

        var hours = await provider.HourlyAsync(45.0625, 7.6781, new DateOnly(2027, 1, 15), new DateOnly(2027, 1, 16), "Europe/Rome");

        Assert.Equal(
            [
                new HourlyWeather(new DateTime(2027, 1, 15, 13, 0, 0), 20, 0, 3),
                new HourlyWeather(new DateTime(2027, 1, 15, 14, 0, 0), 85, 2.4, 63),
            ],
            hours);
        Assert.Equal(
            "https://meteo.example/v1/forecast?latitude=45.0625&longitude=7.6781&hourly=precipitation_probability,precipitation,weather_code&timezone=Europe%2FRome&start_date=2027-01-15&end_date=2027-01-16",
            handler.LastUri!.ToString());
    }

    /// <summary>Connessione chiusa a metà risposta: il meteo manca, la richiesta non va in errore.</summary>
    [Fact]
    public async Task InterruptedAnswer_IsAFailureOfTheService()
    {
        var error = await Record.ExceptionAsync(() => new OpenMeteoWeatherProvider(new HttpClient(new CutHandler()) { BaseAddress = new Uri("https://meteo.example/") })
            .HourlyAsync(45, 7, new DateOnly(2027, 1, 15), new DateOnly(2027, 1, 16), "Europe/Rome"));
        Assert.NotNull(error);
        Assert.True(TravelPlanner.Application.Common.ExternalCalls.IsFailure(error, CancellationToken.None), error.ToString());
    }

    private sealed class CutHandler : HttpMessageHandler
    {
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            var content = new StreamContent(new CutStream());
            content.Headers.ContentType = new("application/json");
            return Task.FromResult(new HttpResponseMessage(HttpStatusCode.OK) { Content = content });
        }
    }

    private sealed class CutStream : MemoryStream
    {
        public override ValueTask<int> ReadAsync(Memory<byte> buffer, CancellationToken cancellationToken = default) =>
            throw new HttpIOException(HttpRequestError.ResponseEnded);

        public override Task CopyToAsync(Stream destination, int bufferSize, CancellationToken cancellationToken) =>
            throw new HttpIOException(HttpRequestError.ResponseEnded);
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

/// <summary>Avvisi al gruppo: qui l'orologio va avanti, quindi un'API tutta per loro.</summary>
public class RainAlertTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private async Task<int> CheckAsync()
    {
        using var scope = factory.Services.CreateScope();
        return await scope.ServiceProvider.GetRequiredService<RainAlertService>().CheckAsync();
    }

    private async Task<List<Notification>> RainNotificationsAsync(Guid tripId)
    {
        using var scope = factory.Services.CreateScope();
        return await scope.ServiceProvider.GetRequiredService<IAppDbContext>().Notifications
            .Where(n => n.TripId == tripId && n.Kind == NotificationKind.RainExpected)
            .ToListAsync();
    }

    private void MoveTo(DateOnly date, int hour)
    {
        var rome = TimeZoneInfo.FindSystemTimeZoneById("Europe/Rome");
        var local = date.ToDateTime(new TimeOnly(hour, 0));
        factory.Clock.SetUtcNow(new DateTimeOffset(local, rome.GetUtcOffset(local)).ToUniversalTime());
    }

    [Fact]
    public async Task TheEveningBefore_TheGroupIsWarnedOnce()
    {
        var (owner, _) = await factory.CreateUserAsync();
        var (friend, friendUser) = await factory.CreateUserAsync();
        var rainy = RainTrips.RainyDay(factory);
        var trip = await RainTrips.Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Torino", startDate = RainTrips.Iso(rainy.AddDays(-1)), endDate = RainTrips.Iso(rainy) }));
        await RainTrips.Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = friendUser.Email, role = "Editor" }));
        var day = trip.Days.Single(d => d.Date == rainy).Id;
        await RainTrips.AddStop(owner, trip, day, "Museo Egizio", 45.0684, 7.6844, "Museum", 300);
        await RainTrips.AddStop(owner, trip, day, "Giardini Reali", 45.0730, 7.6860, "Park", 60);
        // Un viaggio con sole tappe al chiuso non riceve avvisi.
        var indoor = await RainTrips.Read(await friend.PostAsJsonAsync("/api/trips", new { name = "Musei", startDate = RainTrips.Iso(rainy), endDate = RainTrips.Iso(rainy) }));
        await RainTrips.AddStop(friend, indoor, indoor.Days[0].Id, "Museo del Cinema", 45.0690, 7.6933, "Museum", 120);

        // Nel pomeriggio del giorno prima è presto.
        MoveTo(rainy.AddDays(-1), 15);
        Assert.Equal(0, await CheckAsync());

        MoveTo(rainy.AddDays(-1), 19);
        Assert.Equal(1, await CheckAsync());
        var sent = await RainNotificationsAsync(trip.Id);
        Assert.Equal(2, sent.Count);
        Assert.All(sent, n =>
        {
            Assert.Equal(RainTrips.Iso(rainy), n.Subject);
            Assert.StartsWith("14:", n.Detail);
            Assert.Equal(1, n.Count);
            Assert.Equal(80, n.Amount);
            Assert.Null(n.ActorId);
            Assert.Equal("Torino", n.TripName);
        });
        Assert.Empty(await RainNotificationsAsync(indoor.Id));

        // Né più tardi la sera, né la mattina stessa: l'avviso non si ripete.
        MoveTo(rainy.AddDays(-1), 21);
        Assert.Equal(0, await CheckAsync());
        MoveTo(rainy, 8);
        Assert.Equal(0, await CheckAsync());
        Assert.Equal(2, (await RainNotificationsAsync(trip.Id)).Count);
    }
}
