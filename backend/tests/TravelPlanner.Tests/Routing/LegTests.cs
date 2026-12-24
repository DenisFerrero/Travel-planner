using System.Data.Common;
using System.Net;
using System.Net.Http.Json;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.TestHost;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Diagnostics;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using TravelPlanner.Application.Routing;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Trips;
using TravelPlanner.Infrastructure.Persistence;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Routing;

/// <summary>Valhalla e OTP finti: contano le chiamate e possono simulare un guasto.</summary>
public class FakeStreetRouting : IStreetRoutingProvider
{
    public int Calls;
    public bool Fail { get; set; }
    public bool NoRoute { get; set; }
    public IReadOnlyList<GeoPoint>? LastLocations;

    public Task<IReadOnlyList<RouteOption>> RouteAsync(TravelMode mode, IReadOnlyList<GeoPoint> locations, CancellationToken ct = default)
    {
        Interlocked.Increment(ref Calls);
        LastLocations = locations;
        var (from, to) = (locations[0], locations[^1]);
        if (locations.Count > 2)
        {
            IReadOnlyList<RouteOption> through = [new(1080, 1400, [.. locations.Select(p => new[] { p.Latitude, p.Longitude })], "Via Po")];
            return Task.FromResult(through);
        }
        if (Fail)
            throw new RoutingUnavailableException("spento");
        if (NoRoute)
            return Task.FromResult<IReadOnlyList<RouteOption>>([]);
        IReadOnlyList<RouteOption> options =
        [
            new(mode == TravelMode.Bike ? 300 : 720, 950, [[from.Latitude, from.Longitude], [45.066, 7.682], [to.Latitude, to.Longitude]], "Via Roma"),
            new(mode == TravelMode.Bike ? 360 : 840, 1100, [[from.Latitude, from.Longitude], [to.Latitude, to.Longitude]], "Via Lagrange"),
        ];
        return Task.FromResult(options);
    }

    public int MatrixCalls;

    /// <summary>Un minuto ogni 100 m in linea d'aria: abbastanza per verificare l'ordine.</summary>
    public Task<int?[][]> MatrixAsync(TravelMode mode, IReadOnlyList<GeoPoint> points, CancellationToken ct = default)
    {
        Interlocked.Increment(ref MatrixCalls);
        if (Fail)
            throw new RoutingUnavailableException("spento");
        var matrix = points.Select(a => points.Select(b => (int?)(int)(TravelPlanner.Application.Places.GeoMath.DistanceMeters(a.Latitude, a.Longitude, b.Latitude, b.Longitude) * 0.6)).ToArray()).ToArray();
        return Task.FromResult(matrix);
    }

    public Task<bool> ProbeAsync(CancellationToken ct = default) => Task.FromResult(!Fail);
}

public class FakeTransitRouting : ITransitRoutingProvider
{
    public int Calls;
    public DateTime? LastDeparture;
    public bool LastArriveBy;

    public Task<IReadOnlyList<RouteOption>> PlanAsync(GeoPoint from, GeoPoint to, DateOnly day, DateTime departure, string timeZone, CancellationToken ct = default,
        bool arriveBy = false)
    {
        Interlocked.Increment(ref Calls);
        LastDeparture = departure;
        LastArriveBy = arriveBy;
        var start = (int)(departure - day.ToDateTime(TimeOnly.MinValue)).TotalMinutes;
        // Arrivando entro un'ora: il tram arriva 5 minuti prima (si parte a piedi 21 minuti prima di quell'ora).
        if (arriveBy)
            start -= 21;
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

/// <summary>I percorsi salvati si richiedono di nuovo quando possono essere cambiati (R4-12, R2-21).</summary>
public class RouteCacheAgeTests(RoutingApiFactory factory) : IClassFixture<RoutingApiFactory>
{
    private async Task AgeAsync(int days)
    {
        using var scope = factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        await db.RouteCache.ExecuteUpdateAsync(s => s.SetProperty(e => e.CreatedAt, e => e.CreatedAt.AddDays(-days)));
    }

    [Fact]
    public async Task NoRoute_IsAskedAgainTheDayAfter_AndAnOldRouteSurvivesAFailure()
    {
        var client = await factory.CreateUserClientAsync();
        factory.Street.NoRoute = true;
        var trip = await TripApi.CreateTorinoDayAsync(client);
        Assert.Equal("noRoute", trip.Days[0].Stops[1].Leg!.EstimateReason);

        // La zona è stata aggiunta: finché il risultato è fresco non si richiede.
        factory.Street.NoRoute = false;
        var calls = factory.Street.Calls;
        trip = await TripApi.ReadAsync(await client.GetAsync($"/api/trips/{trip.Id}"));
        Assert.Equal(calls, factory.Street.Calls);

        await AgeAsync(2);
        trip = await TripApi.ReadAsync(await client.GetAsync($"/api/trips/{trip.Id}"));
        Assert.Equal("valhalla", trip.Days[0].Stops[1].Leg!.Source);

        // Il risultato nuovo sostituisce il vecchio: alla lettura dopo non si chiede più.
        calls = factory.Street.Calls;
        await TripApi.ReadAsync(await client.GetAsync($"/api/trips/{trip.Id}"));
        Assert.Equal(calls, factory.Street.Calls);

        // Vecchio, ma il servizio non risponde: resta il percorso che c'era, non una stima.
        await AgeAsync(200);
        factory.Street.Fail = true;
        try
        {
            trip = await TripApi.ReadAsync(await client.GetAsync($"/api/trips/{trip.Id}"));
            Assert.Equal("valhalla", trip.Days[0].Stops[1].Leg!.Source);
            Assert.Null(trip.Days[0].Stops[1].Leg!.EstimateReason);
        }
        finally
        {
            factory.Street.Fail = false;
            factory.Services.GetRequiredService<RoutingAvailability>().ReportSuccess(RoutingService.Valhalla);
        }
    }

    [Theory]
    [InlineData(TravelMode.Walk, false, 30, 100, false)]
    [InlineData(TravelMode.Walk, false, 30, 181, true)]
    [InlineData(TravelMode.Transit, false, 60, 6, false)]
    [InlineData(TravelMode.Transit, false, 60, 8, true)]
    [InlineData(TravelMode.Transit, false, 5, 2, true)]
    [InlineData(TravelMode.Transit, false, -1, 400, false)]
    [InlineData(TravelMode.Transit, true, 200, 2, true)]
    [InlineData(TravelMode.Transit, true, 200, 0, false)]
    public void IsStale_DependsOnModeAndDate(TravelMode mode, bool indicative, int daysToTrip, int age, bool expected)
    {
        var now = new DateTimeOffset(2027, 3, 1, 12, 0, 0, TimeSpan.Zero);
        var entry = new Domain.Routing.RouteCacheEntry { Key = "k", Mode = mode, Provider = "otp", Options = "[]", CreatedAt = now.AddDays(-age), UsedAt = now };
        RouteOption[] options = [new(600, 1000, [], Indicative: indicative)];
        Assert.Equal(expected, LegPlanner.IsStale(entry, options, new DateOnly(2027, 3, 1).AddDays(daysToTrip), now));
    }
}

/// <summary>Configurazione predefinita dei test: Valhalla e OTP disattivati, come su un server sotto carico.</summary>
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
    public async Task Disabled_WaypointsBendTheEstimate()
    {
        var client = await factory.CreateUserClientAsync();
        var trip = await TripApi.CreateTorinoDayAsync(client);
        var direct = trip.Days[0].Stops[1].Leg!;

        trip = await TripApi.ReadAsync(await client.PutAsJsonAsync($"/api/trips/{trip.Id}/stops/{trip.Days[0].Stops[1].Id}/leg",
            new { via = new[] { new { latitude = 45.0640, longitude = 7.6900 } } }));

        var bent = trip.Days[0].Stops[1].Leg!;
        Assert.Equal("estimate", bent.Source);
        Assert.Equal(3, bent.Path.Length);
        Assert.True(bent.DistanceMeters > direct.DistanceMeters);
    }

    [Fact]
    public async Task Waypoints_TooMany_Rejected()
    {
        var client = await factory.CreateUserClientAsync();
        var trip = await TripApi.CreateTorinoDayAsync(client);
        var via = Enumerable.Range(0, 6).Select(i => new { latitude = 45.06 + i * 0.001, longitude = 7.68 }).ToArray();

        var response = await client.PutAsJsonAsync($"/api/trips/{trip.Id}/stops/{trip.Days[0].Stops[1].Id}/leg", new { via });

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
    }

    [Fact]
    public async Task MovingStops_ClearsWaypointsWhereThePreviousStopChanged()
    {
        var client = await factory.CreateUserClientAsync();
        var trip = await TripApi.CreateTorinoDayAsync(client);
        var stops = trip.Days[0].Stops;
        await client.PutAsJsonAsync($"/api/trips/{trip.Id}/stops/{stops[2].Id}/leg", new { mode = "Bike", via = new[] { new { latitude = 45.0675, longitude = 7.6920 } } });

        // Piazza Castello in fondo: la Mole ora arriva da Porta Nuova.
        trip = await TripApi.ReadAsync(await client.PostAsJsonAsync($"/api/trips/{trip.Id}/stops/{stops[1].Id}/move", new { position = 2 }));

        var mole = trip.Days[0].Stops[1];
        Assert.Equal("Mole Antonelliana", mole.Name);
        Assert.Empty(mole.Leg!.Via);
        Assert.Equal(TravelMode.Bike, mole.Leg.Mode);
    }

    [Fact]
    public async Task OpeningHours_WarnAboutVisitsOutsideThem()
    {
        var client = await factory.CreateUserClientAsync();
        var trip = await TripApi.CreateTorinoDayAsync(client);
        var mole = trip.Days[0].Stops[2];

        // Sabato 10 aprile 2027: il museo è aperto solo dal pomeriggio.
        trip = await TripApi.ReadAsync(await client.PutAsJsonAsync($"/api/trips/{trip.Id}/stops/{mole.Id}",
            new { name = mole.Name, durationMinutes = 90, openingHours = "Mo-Fr 09:00-19:00; Sa-Su 14:00-19:00" }));
        var opening = trip.Days[0].Stops[2].Opening!;
        Assert.Equal("beforeOpening", opening.Status);
        Assert.Equal(14 * 60, opening.OpensAt);
        Assert.Equal("14:00–19:00", opening.Hours);

        trip = await TripApi.ReadAsync(await client.PutAsJsonAsync($"/api/trips/{trip.Id}/stops/{mole.Id}",
            new { name = mole.Name, durationMinutes = 90, openingHours = "Mo-Fr 09:00-19:00" }));
        Assert.Equal("closed", trip.Days[0].Stops[2].Opening!.Status);

        trip = await TripApi.ReadAsync(await client.PutAsJsonAsync($"/api/trips/{trip.Id}/stops/{mole.Id}",
            new { name = mole.Name, durationMinutes = 90 }));
        Assert.Null(trip.Days[0].Stops[2].Opening);

        var invalid = await client.PutAsJsonAsync($"/api/trips/{trip.Id}/stops/{mole.Id}", new { name = mole.Name, durationMinutes = 90, openingHours = "di mattina" });
        Assert.Equal(HttpStatusCode.BadRequest, invalid.StatusCode);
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
    public async Task Waypoints_AreSentToValhalla_AndReturnedWithTheLeg()
    {
        var client = await factory.CreateUserClientAsync();
        var trip = await TripApi.CreateTorinoDayAsync(client);
        var mole = trip.Days[0].Stops[2];

        trip = await TripApi.ReadAsync(await client.PutAsJsonAsync($"/api/trips/{trip.Id}/stops/{mole.Id}/leg",
            new { via = new[] { new { latitude = 45.0675, longitude = 7.6920 } } }));

        Assert.Equal(3, factory.Street.LastLocations!.Count);
        Assert.Equal(45.0675, factory.Street.LastLocations[1].Latitude);
        var leg = trip.Days[0].Stops[2].Leg!;
        Assert.Equal("valhalla", leg.Source);
        Assert.Equal("Via Po", Assert.Single(leg.Options).Summary);
        Assert.Equal([45.0675, 7.6920], Assert.Single(leg.Via));

        // Con i mezzi i punti restano salvati ma non si usano; tornando a piedi valgono di nuovo.
        trip = await TripApi.ReadAsync(await client.PutAsJsonAsync($"/api/trips/{trip.Id}/stops/{mole.Id}/leg", new { mode = "Transit" }));
        Assert.Empty(trip.Days[0].Stops[2].Leg!.Via);
        trip = await TripApi.ReadAsync(await client.PutAsJsonAsync($"/api/trips/{trip.Id}/stops/{mole.Id}/leg", new { mode = (string?)null }));
        Assert.Single(trip.Days[0].Stops[2].Leg!.Via);

        trip = await TripApi.ReadAsync(await client.PutAsJsonAsync($"/api/trips/{trip.Id}/stops/{mole.Id}/leg", new { via = Array.Empty<object>() }));
        Assert.Empty(trip.Days[0].Stops[2].Leg!.Via);
        Assert.Equal(2, trip.Days[0].Stops[2].Leg!.Options.Count);
    }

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

    [Fact]
    public async Task Transit_BeforeATrain_ArrivesInTime()
    {
        var client = await factory.CreateUserClientAsync();
        var trip = await TripApi.CreateTorinoDayAsync(client);
        var station = new { name = "Torino Porta Susa", latitude = 45.0718, longitude = 7.6651 };
        var response = await client.PostAsJsonAsync($"/api/trips/{trip.Id}/journeys", new
        {
            legs = new object[]
            {
                new { kind = "Transit", from = new { name = "Mole Antonelliana", latitude = 45.0690, longitude = 7.6933 }, to = station },
                new { kind = "Train", from = station, to = new { name = "Milano Centrale", latitude = 45.4859, longitude = 9.2035 }, departureDate = "2027-04-10",
                    departureTime = "18:00", arrivalDate = "2027-04-10", arrivalTime = "19:00" },
            },
        });
        trip = await TripApi.ReadAsync(response.StatusCode == HttpStatusCode.OK ? response : throw new Exception(await response.Content.ReadAsStringAsync()));

        // Arrivo in stazione entro le 17:50 (10 minuti prima del treno): OpenTripPlanner cerca "arrivo entro".
        Assert.True(factory.Transit.LastArriveBy);
        Assert.Equal(new DateTime(2027, 4, 10, 17, 50, 0), factory.Transit.LastDeparture);
        var leg = trip.Journeys[0].Legs[0];
        Assert.Equal(("otp", 18), (leg.Route!.Source, leg.Route.DurationMinutes));
        Assert.Equal(("17:32", "17:50"), (leg.Departure!.Time, leg.Arrival!.Time));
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

            // Dopo il minuto il servizio è tornato: la lettura non lo aspetta (ancora stime), lo ricontrolla una sonda
            // in background e la lettura dopo ha i percorsi veri.
            factory.Street.Fail = false;
            factory.Clock.Advance(TimeSpan.FromMinutes(2));
            trip = await TripApi.ReadAsync(await client.GetAsync($"/api/trips/{trip.Id}"));
            Assert.All(trip.Days[0].Stops.Skip(1), s => Assert.Equal("estimate", s.Leg!.Source));
            Assert.Equal(calls + 1, factory.Street.Calls);
            if (factory.Services.GetRequiredService<RoutingAvailability>().PendingProbe(RoutingService.Valhalla) is { } probe)
                await probe;
            trip = await TripApi.ReadAsync(await client.GetAsync($"/api/trips/{trip.Id}"));
            Assert.All(trip.Days[0].Stops.Skip(1), s => Assert.Equal("valhalla", s.Leg!.Source));
        }
        finally
        {
            factory.Street.Fail = false;
        }
    }
}

/// <summary>Conta le letture della cache dei percorsi.</summary>
public class RouteCacheReads : DbCommandInterceptor
{
    public int Count;

    private void Record(DbCommand command)
    {
        if (command.CommandText.Contains("FROM route_cache", StringComparison.Ordinal))
            Interlocked.Increment(ref Count);
    }

    public override InterceptionResult<DbDataReader> ReaderExecuting(DbCommand command, CommandEventData eventData, InterceptionResult<DbDataReader> result)
    {
        Record(command);
        return result;
    }

    public override ValueTask<InterceptionResult<DbDataReader>> ReaderExecutingAsync(DbCommand command, CommandEventData eventData,
        InterceptionResult<DbDataReader> result, CancellationToken cancellationToken = default)
    {
        Record(command);
        return ValueTask.FromResult(result);
    }
}

public class CountingRoutingApiFactory : RoutingApiFactory
{
    public RouteCacheReads Reads { get; } = new();

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        base.ConfigureWebHost(builder);
        builder.ConfigureTestServices(services => services.ConfigureDbContext<AppDbContext>(o => o.AddInterceptors(Reads)));
    }
}

public class LegCacheTests(CountingRoutingApiFactory factory) : IClassFixture<CountingRoutingApiFactory>
{
    [Theory]
    [InlineData("Transit")]
    [InlineData("Car")]
    public async Task LegFromHome_HidesStopsAndStreets_AndNeverReachesTheDatabase(string kind)
    {
        // R2-02: fermata sotto casa e vie percorse erano nella risposta. R3-05: le coordinate della Casa nella tabella
        // dei percorsi, anche dopo aver eliminato l'account.
        static async Task<TripDto> Created(HttpResponseMessage r) => (await r.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
        var (anna, annaUser) = await factory.CreateUserAsync();
        const double lat = 45.06251, lon = 7.67861;
        await anna.PutAsJsonAsync("/api/me/home", new { name = "Casa", latitude = lat, longitude = lon });
        var trip = await Created(await anna.PostAsJsonAsync("/api/trips", new { name = "T", startDate = "2027-04-10", endDate = "2027-04-11" }));
        trip = await Created(await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/journeys", new
        {
            date = "2027-04-10",
            legs = new object[] { new { kind, from = new { homeUserId = annaUser.Id }, to = new { name = "Castello", latitude = 45.071, longitude = 7.6855 } } },
        }));

        var route = trip.Journeys[0].Legs[0].Route!;
        Assert.NotEqual("estimate", route.Source);
        Assert.True(route.DurationMinutes > 0);
        Assert.Null(route.Steps);
        Assert.Empty(route.Path);
        var option = Assert.Single(route.Options);
        Assert.Equal((null, null, null), (option.Summary, option.StartMinute, option.EndMinute));

        using var scope = factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        Assert.False(await db.RouteCache.AnyAsync(e => e.Key.Contains("45.06251")));
        // Le chiamate successive non richiedono di nuovo il percorso.
        var again = await TripApi.ReadAsync(await anna.GetAsync($"/api/trips/{trip.Id}"));
        Assert.Equal(route.DurationMinutes, again.Journeys[0].Legs[0].Route!.DurationMinutes);
    }

    [Fact]
    public async Task Trip_ReadsTheRouteCacheInOneGo_NotOneQueryPerLeg()
    {
        var client = await factory.CreateUserClientAsync();
        var trip = await TripApi.CreateTorinoDayAsync(client);
        trip = await TripApi.ReadAsync(await client.PutAsJsonAsync($"/api/trips/{trip.Id}", new { name = "Torino", startDate = "2027-04-10", endDate = "2027-04-11" }));
        foreach (var (name, lat, lon) in new[] { ("Egizio", 45.0683, 7.6843), ("Valentino", 45.0545, 7.6866), ("Lingotto", 45.0313, 7.6648) })
            trip = await TripApi.ReadAsync(await client.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[1].Id}/stops", new { name, latitude = lat, longitude = lon }));
        // Una tratta coi mezzi pubblici: la sua chiave dipende dall'ora, che si conosce solo con le tratte prima.
        trip = await TripApi.ReadAsync(await client.PutAsJsonAsync($"/api/trips/{trip.Id}/stops/{trip.Days[1].Stops[2].Id}/leg", new { mode = "Transit" }));
        var stops = trip.Days.SelectMany(d => d.Stops).Where(s => s.Leg is not null).ToList();
        Assert.Equal(4, stops.Count);
        Assert.All(stops, s => Assert.NotEqual("estimate", s.Leg!.Source));

        var before = factory.Reads.Count;
        var again = await TripApi.ReadAsync(await client.GetAsync($"/api/trips/{trip.Id}"));
        // Un giro per tutte le tratte (quella coi mezzi con un'ora stimata), uno per l'ora giusta di quella coi mezzi.
        Assert.Equal(2, factory.Reads.Count - before);
        Assert.Equal(trip.Days.SelectMany(d => d.Stops).Select(s => (s.ArrivalMinute, s.Leg?.Source)),
            again.Days.SelectMany(d => d.Stops).Select(s => (s.ArrivalMinute, s.Leg?.Source)));
    }
}
