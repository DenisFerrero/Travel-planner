using System.Net;
using System.Net.Http.Json;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using TravelPlanner.Application.Routing;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Trips;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Routing;

/// <summary>Valhalla e OTP finti: contano le chiamate e possono simulare un guasto.</summary>
public class FakeStreetRouting : IStreetRoutingProvider
{
    public int Calls;
    public bool Fail { get; set; }

    public Task<IReadOnlyList<RouteOption>> RouteAsync(TravelMode mode, GeoPoint from, GeoPoint to, CancellationToken ct = default)
    {
        Interlocked.Increment(ref Calls);
        if (Fail)
            throw new RoutingUnavailableException("spento");
        IReadOnlyList<RouteOption> options =
        [
            new(mode == TravelMode.Bike ? 300 : 720, 950, [[from.Latitude, from.Longitude], [45.066, 7.682], [to.Latitude, to.Longitude]], "Via Roma"),
            new(mode == TravelMode.Bike ? 360 : 840, 1100, [[from.Latitude, from.Longitude], [to.Latitude, to.Longitude]], "Via Lagrange"),
        ];
        return Task.FromResult(options);
    }

    public Task<bool> ProbeAsync(CancellationToken ct = default) => Task.FromResult(!Fail);
}

public class FakeTransitRouting : ITransitRoutingProvider
{
    public int Calls;
    public DateTime? LastDeparture;

    public Task<IReadOnlyList<RouteOption>> PlanAsync(GeoPoint from, GeoPoint to, DateOnly day, DateTime departure, string timeZone, CancellationToken ct = default)
    {
        Interlocked.Increment(ref Calls);
        LastDeparture = departure;
        var start = (int)(departure - day.ToDateTime(TimeOnly.MinValue)).TotalMinutes;
        // Il tram passa 7 minuti dopo la partenza dalla tappa e impiega 9 minuti.
        IReadOnlyList<RouteOption> options =
        [
            new(16 * 60, 2400, [[from.Latitude, from.Longitude], [to.Latitude, to.Longitude]], "Tram 4",
                [
                    new("WALK", null, null, "Origine", "Porta Nuova", start + 3, start + 7, 250, [[from.Latitude, from.Longitude]]),
                    new("TRAM", "4", "Falchera", "Porta Nuova", "Castello", start + 7, start + 16, 2150, [[to.Latitude, to.Longitude]]),
                ],
                start + 3, start + 16),
        ];
        return Task.FromResult(options);
    }

    public Task<bool> ProbeAsync(CancellationToken ct = default) => Task.FromResult(true);
}

/// <summary>API con i servizi di percorso attivi ma sostituiti da quelli finti.</summary>
public class RoutingApiFactory : ApiFactory
{
    public FakeStreetRouting Street { get; } = new();

    public FakeTransitRouting Transit { get; } = new();

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        base.ConfigureWebHost(builder);
        builder.UseSetting("Routing:Valhalla:Enabled", "true");
        builder.UseSetting("Routing:Transit:Enabled", "true");
        builder.ConfigureTestServices(services =>
        {
            services.RemoveAll<IStreetRoutingProvider>();
            services.AddSingleton<IStreetRoutingProvider>(Street);
            services.RemoveAll<ITransitRoutingProvider>();
            services.AddSingleton<ITransitRoutingProvider>(Transit);
        });
    }
}

internal static class TripApi
{
    // Torino: Porta Nuova → Piazza Castello → Mole Antonelliana.
    public static async Task<TripDto> CreateTorinoDayAsync(HttpClient client)
    {
        var created = await client.PostAsJsonAsync("/api/trips", new { name = "Torino", startDate = "2027-04-10", endDate = "2027-04-10" });
        Assert.True(created.StatusCode == HttpStatusCode.Created, $"{created.StatusCode}: {await created.Content.ReadAsStringAsync()}");
        var trip = (await created.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
        var dayId = trip.Days[0].Id;
        foreach (var stop in new[]
                 {
                     new { name = "Porta Nuova", latitude = 45.0625, longitude = 7.6786, durationMinutes = 15 },
                     new { name = "Piazza Castello", latitude = 45.0710, longitude = 7.6855, durationMinutes = 45 },
                     new { name = "Mole Antonelliana", latitude = 45.0690, longitude = 7.6933, durationMinutes = 90 },
                 })
        {
            var response = await client.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{dayId}/stops", stop);
            Assert.True(response.IsSuccessStatusCode, $"{response.StatusCode}: {await response.Content.ReadAsStringAsync()}");
            trip = (await response.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
        }
        return trip;
    }

    public static async Task<TripDto> ReadAsync(HttpResponseMessage response)
    {
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        return (await response.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
    }
}

/// <summary>Configurazione predefinita dei test: Valhalla e OTP disattivati, come su una VPS sotto carico.</summary>
public class LegsWithoutRoutingTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    [Fact]
    public async Task Disabled_EstimatesLegsAndSchedulesWithThem()
    {
        var client = await factory.CreateUserClientAsync();

        var trip = await TripApi.CreateTorinoDayAsync(client);

        var stops = trip.Days[0].Stops;
        Assert.Null(stops[0].Leg);
        var leg = stops[1].Leg!;
        Assert.Equal(TravelMode.Walk, leg.Mode);
        Assert.True(leg.IsDefaultMode);
        Assert.Equal("estimate", leg.Source);
        Assert.Equal("disabled", leg.EstimateReason);
        Assert.InRange(leg.DurationMinutes, 10, 25);
        Assert.Equal(2, leg.Path.Length);
        // 09:00 + 15 min a Porta Nuova + la tratta stimata.
        Assert.Equal(540 + 15 + leg.DurationMinutes, stops[1].ArrivalMinute);
    }

    [Fact]
    public async Task Disabled_TransitStillGetsAnEstimate()
    {
        var client = await factory.CreateUserClientAsync();
        var trip = await TripApi.CreateTorinoDayAsync(client);

        trip = await TripApi.ReadAsync(await client.PutAsJsonAsync($"/api/trips/{trip.Id}/stops/{trip.Days[0].Stops[2].Id}/leg", new { mode = "Transit" }));

        var leg = trip.Days[0].Stops[2].Leg!;
        Assert.Equal(TravelMode.Transit, leg.Mode);
        Assert.False(leg.IsDefaultMode);
        Assert.Equal("estimate", leg.Source);
        Assert.Null(leg.Steps);
    }

    [Fact]
    public async Task Disabled_StatusAndHealthReportIt()
    {
        var client = await factory.CreateUserClientAsync();

        var status = await client.GetFromJsonAsync<RoutingStatusDto>("/api/routing/status", ApiJson.Options);
        Assert.False(status!.Street.Enabled);
        Assert.False(status.Transit.Available);
        Assert.Contains("GTT", status.Transit.Attribution);

        var health = await factory.CreateClient().GetAsync("/health");
        Assert.Equal(HttpStatusCode.OK, health.StatusCode);
        Assert.Equal("Healthy", await health.Content.ReadAsStringAsync());
    }

    [Fact]
    public async Task DayDefaultMode_AppliesToLegsWithoutOwnMode()
    {
        var client = await factory.CreateUserClientAsync();
        var trip = await TripApi.CreateTorinoDayAsync(client);

        trip = await TripApi.ReadAsync(await client.PatchAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}", new { startTime = "09:00", defaultMode = "Bike" }));

        Assert.Equal(TravelMode.Bike, trip.Days[0].DefaultMode);
        Assert.All(trip.Days[0].Stops.Skip(1), s => Assert.Equal(TravelMode.Bike, s.Leg!.Mode));
    }
}

public class LegsWithRoutingTests(RoutingApiFactory factory) : IClassFixture<RoutingApiFactory>
{
    [Fact]
    public async Task Valhalla_RoutesAreUsedCachedAndSelectable()
    {
        var client = await factory.CreateUserClientAsync();
        var trip = await TripApi.CreateTorinoDayAsync(client);

        var leg = trip.Days[0].Stops[1].Leg!;
        Assert.Equal("valhalla", leg.Source);
        Assert.Null(leg.EstimateReason);
        Assert.Equal(12, leg.DurationMinutes);
        Assert.Equal(2, leg.Options.Count);
        Assert.Equal("Via Roma", leg.Options[0].Summary);
        Assert.Equal(3, leg.Path.Length);

        // Dalla cache: nessuna nuova chiamata.
        var calls = factory.Street.Calls;
        await client.GetFromJsonAsync<TripDto>($"/api/trips/{trip.Id}", ApiJson.Options);
        Assert.Equal(calls, factory.Street.Calls);

        // Scelta della seconda alternativa (via Lagrange).
        trip = await TripApi.ReadAsync(await client.PutAsJsonAsync($"/api/trips/{trip.Id}/stops/{trip.Days[0].Stops[1].Id}/leg", new { option = 1 }));
        leg = trip.Days[0].Stops[1].Leg!;
        Assert.Equal(1, leg.OptionIndex);
        Assert.Equal(14, leg.DurationMinutes);
        Assert.Equal(540 + 15 + 14, trip.Days[0].Stops[1].ArrivalMinute);
    }

    [Fact]
    public async Task Transit_UsesDepartureTimeAndCountsWaiting()
    {
        var client = await factory.CreateUserClientAsync();
        var trip = await TripApi.CreateTorinoDayAsync(client);
        var target = trip.Days[0].Stops[1];

        trip = await TripApi.ReadAsync(await client.PutAsJsonAsync($"/api/trips/{trip.Id}/stops/{target.Id}/leg", new { mode = "Transit" }));

        // Partenza da Porta Nuova alle 09:15 (09:00 + 15 min di visita).
        Assert.Equal(new DateTime(2027, 4, 10, 9, 15, 0), factory.Transit.LastDeparture);
        var leg = trip.Days[0].Stops[1].Leg!;
        Assert.Equal("otp", leg.Source);
        Assert.Equal(16, leg.DurationMinutes);
        Assert.Equal("4", leg.Steps![1].Line);
        Assert.Equal(555 + 16, trip.Days[0].Stops[1].ArrivalMinute);
    }

}

/// <summary>Istanza separata: il test sposta in avanti l'orologio finto, che le altre classi condividono.</summary>
public class LegsWithFailingRoutingTests(RoutingApiFactory factory) : IClassFixture<RoutingApiFactory>
{
    [Fact]
    public async Task ProviderDown_FallsBackToEstimate_AndPausesCalls()
    {
        var client = await factory.CreateUserClientAsync();
        factory.Street.Fail = true;
        try
        {
            var created = await client.PostAsJsonAsync("/api/trips", new { name = "Guasto", startDate = "2027-05-01", endDate = "2027-05-01" });
            var trip = (await created.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
            var dayId = trip.Days[0].Id;
            await client.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{dayId}/stops", new { name = "A", latitude = 45.05, longitude = 7.66 });
            var calls = factory.Street.Calls;
            trip = await TripApi.ReadAsync(await client.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{dayId}/stops", new { name = "B", latitude = 45.06, longitude = 7.67 }));

            var leg = trip.Days[0].Stops[1].Leg!;
            Assert.Equal("estimate", leg.Source);
            Assert.Equal("unavailable", leg.EstimateReason);
            Assert.Equal(calls + 1, factory.Street.Calls);

            // Interruttore aperto: per un minuto Valhalla non viene richiamato.
            await client.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{dayId}/stops", new { name = "C", latitude = 45.07, longitude = 7.68 });
            Assert.Equal(calls + 1, factory.Street.Calls);
            var status = await client.GetFromJsonAsync<RoutingStatusDto>("/api/routing/status", ApiJson.Options);
            Assert.True(status!.Street.Enabled);
            Assert.False(status.Street.Available);

            // Dopo il minuto si riprova; il servizio è tornato.
            factory.Street.Fail = false;
            factory.Clock.Advance(TimeSpan.FromMinutes(2));
            trip = await TripApi.ReadAsync(await client.GetAsync($"/api/trips/{trip.Id}"));
            Assert.All(trip.Days[0].Stops.Skip(1), s => Assert.Equal("valhalla", s.Leg!.Source));
        }
        finally
        {
            factory.Street.Fail = false;
        }
    }
}
