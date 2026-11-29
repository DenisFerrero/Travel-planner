using System.Net;
using System.Net.Http.Json;
using TravelPlanner.Application.Optimization;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Trips;
using TravelPlanner.Tests.Infrastructure;
using TravelPlanner.Tests.Routing;

namespace TravelPlanner.Tests.Optimization;

internal static class OptimizeApi
{
    /// <summary>Lungo via Po, da Piazza Castello verso il Po, inserite in ordine sparso.</summary>
    public static async Task<TripDto> CreateScrambledDayAsync(HttpClient client)
    {
        var created = await client.PostAsJsonAsync("/api/trips", new { name = "Via Po", startDate = "2027-04-10", endDate = "2027-04-10" });
        var trip = (await created.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
        var dayId = trip.Days[0].Id;
        foreach (var (name, lat, lon) in new[]
                 {
                     ("Piazza Castello", 45.0710, 7.6855),
                     ("Gran Madre", 45.0623, 7.6992),
                     ("Via Po, Università", 45.0693, 7.6891),
                     ("Piazza Vittorio", 45.0648, 7.6950),
                     ("Via Po, Rossini", 45.0675, 7.6920),
                 })
        {
            var response = await client.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{dayId}/stops", new { name, latitude = lat, longitude = lon, durationMinutes = 30 });
            trip = (await response.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
        }
        return trip;
    }

    public static async Task<OptimizationDto> OptimizeAsync(HttpClient client, TripDto trip, object? body = null)
    {
        var response = await client.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/optimize", body ?? new { });
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        return (await response.Content.ReadFromJsonAsync<OptimizationDto>(ApiJson.Options))!;
    }
}

/// <summary>Con Valhalla e OTP spenti l'ottimizzazione lavora sui tempi stimati.</summary>
public class OptimizeWithoutRoutingTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    [Fact]
    public async Task ProposesTheOrderAlongTheStreet_AndAppliesIt()
    {
        var client = await factory.CreateUserClientAsync();
        var trip = await OptimizeApi.CreateScrambledDayAsync(client);

        var result = await OptimizeApi.OptimizeAsync(client, trip);

        Assert.True(result.Improved);
        Assert.Equal("estimate", result.Source);
        Assert.Equal(TravelMode.Walk, result.Mode);
        Assert.Equal(["Piazza Castello", "Via Po, Università", "Via Po, Rossini", "Piazza Vittorio", "Gran Madre"], result.Proposed.Stops.Select(s => s.Name));
        Assert.True(result.Proposed.TravelMinutes < result.Current.TravelMinutes);
        Assert.True(result.Proposed.EndMinute < result.Current.EndMinute);
        // Nulla cambia finché non si applica.
        var unchanged = await client.GetFromJsonAsync<TripDto>($"/api/trips/{trip.Id}", ApiJson.Options);
        Assert.Equal("Gran Madre", unchanged!.Days[0].Stops[1].Name);

        var applied = await client.PutAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/order", new { stopIds = result.Proposed.Stops.Select(s => s.Id) });
        Assert.Equal(HttpStatusCode.OK, applied.StatusCode);
        trip = (await applied.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
        Assert.Equal(result.Proposed.Stops.Select(s => s.Name), trip.Days[0].Stops.Select(s => s.Name));

        // Ottimizzando di nuovo non c'è altro da migliorare.
        var again = await OptimizeApi.OptimizeAsync(client, trip);
        Assert.False(again.Improved);
        Assert.Equal(again.Current.Stops.Select(s => s.Id), again.Proposed.Stops.Select(s => s.Id));
    }

    [Fact]
    public async Task KeepsAFixedTimeVisitOnTime()
    {
        var client = await factory.CreateUserClientAsync();
        var trip = await OptimizeApi.CreateScrambledDayAsync(client);
        // La Gran Madre è prenotata alle 10:05: con l'ordine "lungo la strada" si arriverebbe tardi, andandoci subito no.
        var granMadre = trip.Days[0].Stops[1];
        await client.PutAsJsonAsync($"/api/trips/{trip.Id}/stops/{granMadre.Id}", new { name = granMadre.Name, durationMinutes = 30, fixedTime = "10:05" });

        var result = await OptimizeApi.OptimizeAsync(client, trip);

        var visit = result.Proposed.Stops.Single(s => s.Name == "Gran Madre");
        Assert.Equal(0, visit.LateMinutes);
        Assert.Equal(0, result.Proposed.LateMinutes);
    }

    [Fact]
    public async Task KeepLast_AndFreeStart()
    {
        var client = await factory.CreateUserClientAsync();
        var trip = await OptimizeApi.CreateScrambledDayAsync(client);

        var result = await OptimizeApi.OptimizeAsync(client, trip, new { keepFirst = true, keepLast = true });

        Assert.Equal("Piazza Castello", result.Proposed.Stops[0].Name);
        Assert.Equal("Via Po, Rossini", result.Proposed.Stops[^1].Name);
    }

    [Fact]
    public async Task Rules_FewStops_Viewer_InvalidOrder()
    {
        var (owner, _) = await factory.CreateUserAsync();
        var trip = await OptimizeApi.CreateScrambledDayAsync(owner);
        var dayId = trip.Days[0].Id;

        var invalid = await owner.PutAsJsonAsync($"/api/trips/{trip.Id}/days/{dayId}/order", new { stopIds = trip.Days[0].Stops.Take(3).Select(s => s.Id) });
        Assert.Equal(HttpStatusCode.BadRequest, invalid.StatusCode);

        var (viewer, viewerUser) = await factory.CreateUserAsync();
        await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = viewerUser.Email, role = "Viewer" });
        var forbidden = await viewer.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{dayId}/optimize", new { });
        Assert.Equal(HttpStatusCode.Forbidden, forbidden.StatusCode);

        var small = await owner.PostAsJsonAsync("/api/trips", new { name = "Breve", startDate = "2027-05-01", endDate = "2027-05-01" });
        var smallTrip = (await small.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
        var few = await owner.PostAsJsonAsync($"/api/trips/{smallTrip.Id}/days/{smallTrip.Days[0].Id}/optimize", new { });
        Assert.Equal(HttpStatusCode.BadRequest, few.StatusCode);
    }

    [Fact]
    public async Task Applying_ClearsWaypointsWhereThePreviousStopChanged()
    {
        var client = await factory.CreateUserClientAsync();
        var trip = await OptimizeApi.CreateScrambledDayAsync(client);
        var stops = trip.Days[0].Stops;
        await client.PutAsJsonAsync($"/api/trips/{trip.Id}/stops/{stops[1].Id}/leg", new { via = new[] { new { latitude = 45.066, longitude = 7.695 } } });
        var result = await OptimizeApi.OptimizeAsync(client, trip);

        var applied = await client.PutAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/order", new { stopIds = result.Proposed.Stops.Select(s => s.Id) });
        trip = (await applied.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;

        Assert.All(trip.Days[0].Stops.Skip(1), s => Assert.Empty(s.Leg!.Via));
    }
}

public class OptimizeWithRoutingTests(RoutingApiFactory factory) : IClassFixture<RoutingApiFactory>
{
    [Fact]
    public async Task UsesTheValhallaMatrix()
    {
        var client = await factory.CreateUserClientAsync();
        var trip = await OptimizeApi.CreateScrambledDayAsync(client);
        var calls = factory.Street.MatrixCalls;

        var result = await OptimizeApi.OptimizeAsync(client, trip);

        Assert.Equal(calls + 1, factory.Street.MatrixCalls);
        Assert.Equal("valhalla", result.Source);
        Assert.True(result.Improved);
        Assert.Equal("Gran Madre", result.Proposed.Stops[^1].Name);
    }
}
