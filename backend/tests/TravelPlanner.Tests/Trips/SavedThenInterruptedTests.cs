using System.Net.Http.Json;
using System.Text;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.TestHost;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using TravelPlanner.Api.Realtime;
using TravelPlanner.Application.Auth;
using TravelPlanner.Application.Realtime;
using TravelPlanner.Application.Routing;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Trips;
using TravelPlanner.Infrastructure.Persistence;
using TravelPlanner.Tests.Infrastructure;
using TravelPlanner.Tests.Routing;

namespace TravelPlanner.Tests.Trips;

/// <summary>Servizio di percorso che, se bloccato, non risponde finché chi chiede non rinuncia.</summary>
public class StuckStreet : IStreetRoutingProvider
{
    public bool Stuck { get; set; }

    public TaskCompletionSource Entered { get; set; } = new();

    public async Task<IReadOnlyList<RouteOption>> RouteAsync(TravelMode mode, IReadOnlyList<GeoPoint> l, CancellationToken ct = default)
    {
        if (Stuck)
        {
            Entered.TrySetResult();
            await Task.Delay(Timeout.Infinite, ct);
        }
        return [new(720, 950, [[l[0].Latitude, l[0].Longitude], [l[^1].Latitude, l[^1].Longitude]], "Via Roma")];
    }

    public Task<int?[][]> MatrixAsync(TravelMode mode, IReadOnlyList<GeoPoint> points, CancellationToken ct = default) =>
        throw new RoutingUnavailableException("spento");

    public Task<bool> ProbeAsync(CancellationToken ct = default) => Task.FromResult(true);
}

public class RecordingNotifier(ITripNotifier inner) : ITripNotifier
{
    public System.Collections.Concurrent.ConcurrentBag<Guid> Revoked { get; } = [];

    public Task TripChangedAsync(TripChangedEvent change, CancellationToken ct = default) => inner.TripChangedAsync(change, ct);

    public Task TripDeletedAsync(Guid tripId, Guid byUserId, CancellationToken ct = default) => inner.TripDeletedAsync(tripId, byUserId, ct);

    public Task AccessRevokedAsync(Guid tripId, Guid userId, CancellationToken ct = default)
    {
        Revoked.Add(userId);
        return inner.AccessRevokedAsync(tripId, userId, ct);
    }

    public Task NotificationsChangedAsync(IReadOnlyCollection<Guid> userIds, CancellationToken ct = default) => inner.NotificationsChangedAsync(userIds, ct);

    public Task UserRevokedAsync(Guid userId, CancellationToken ct = default) => inner.UserRevokedAsync(userId, ct);
}

public class StuckRoutingFactory : RoutingApiFactory
{
    public StuckStreet Slow { get; } = new();

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        base.ConfigureWebHost(builder);
        builder.ConfigureTestServices(s =>
        {
            s.RemoveAll<IStreetRoutingProvider>();
            s.AddSingleton<IStreetRoutingProvider>(Slow);
            s.RemoveAll<ITripNotifier>();
            s.AddSingleton<ITripNotifier>(sp => new RecordingNotifier(ActivatorUtilities.CreateInstance<SignalRTripNotifier>(sp)));
        });
    }
}

/// <summary>R3-23: la modifica è salvata, ma chi l'ha chiesta chiude la pagina mentre si calcola la risposta.</summary>
public class SavedThenInterruptedTests(StuckRoutingFactory factory) : IClassFixture<StuckRoutingFactory>
{
    private static async Task<TripDto> ReadAsync(HttpResponseMessage response)
    {
        Assert.True(response.IsSuccessStatusCode, await response.Content.ReadAsStringAsync());
        return (await response.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
    }

    private async Task<T> DbAsync<T>(Func<AppDbContext, Task<T>> query)
    {
        using var scope = factory.Services.CreateScope();
        return await query(scope.ServiceProvider.GetRequiredService<AppDbContext>());
    }

    /// <summary>Elimina e rinuncia alla risposta mentre il servizio di percorso è fermo su una tratta mai calcolata.</summary>
    private async Task DeleteAndLeaveAsync(HttpClient client, TripDto trip, string url)
    {
        var day = trip.Days[0].Id;
        await DbAsync(async db =>
        {
            for (var i = 0; i < 2; i++)
                db.Stops.Add(new Stop
                {
                    DayId = day, Name = $"Tappa {i}", SortOrder = i, DurationMinutes = 30,
                    Location = new NetTopologySuite.Geometries.Point(7.6 + i / 10.0, 45 + Random.Shared.NextDouble() / 10) { SRID = 4326 },
                });
            return await db.SaveChangesAsync();
        });
        factory.Slow.Entered = new();
        factory.Slow.Stuck = true;
        try
        {
            using var page = new CancellationTokenSource();
            var request = client.DeleteAsync(url, page.Token);
            await factory.Slow.Entered.Task.WaitAsync(TimeSpan.FromSeconds(20));
            page.Cancel();
            await Assert.ThrowsAnyAsync<OperationCanceledException>(() => request);
        }
        finally { factory.Slow.Stuck = false; }
    }

    private async Task<(HttpClient Owner, UserDto Other, TripDto Trip)> TripAsync()
    {
        var (owner, _) = await factory.CreateUserAsync();
        var (_, other) = await factory.CreateUserAsync();
        var trip = await ReadAsync(await owner.PostAsJsonAsync("/api/trips", new { name = "Lisbona", startDate = "2027-06-01", endDate = "2027-06-03" }));
        return (owner, other, await ReadAsync(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = other.Email, role = "Editor" })));
    }

    [Fact]
    public async Task DeletedDocument_LeavesNoFile()
    {
        var (owner, _, trip) = await TripAsync();
        using var form = new MultipartFormDataContent { { new ByteArrayContent(Encoding.UTF8.GetBytes("passaporto")), "file", "prova.txt" } };
        await ReadAsync(await owner.PostAsync($"/api/trips/{trip.Id}/attachments", form));
        var document = await DbAsync(db => db.Attachments.FirstAsync(a => a.TripId == trip.Id));
        var path = Path.Combine(factory.StorageRoot, document.StorageKey);
        Assert.True(File.Exists(path));

        await DeleteAndLeaveAsync(owner, trip, $"/api/trips/{trip.Id}/attachments/{document.Id}");

        Assert.Equal(0, await DbAsync(db => db.Attachments.CountAsync(a => a.TripId == trip.Id)));
        Assert.False(File.Exists(path));
    }

    [Fact]
    public async Task RemovedMember_IsDisconnected()
    {
        var (owner, other, trip) = await TripAsync();

        await DeleteAndLeaveAsync(owner, trip, $"/api/trips/{trip.Id}/members/{other.Id}");

        Assert.Equal(1, await DbAsync(db => db.TripMembers.CountAsync(m => m.TripId == trip.Id)));
        Assert.Contains(other.Id, ((RecordingNotifier)factory.Services.GetRequiredService<ITripNotifier>()).Revoked);
    }
}
