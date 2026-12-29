using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Domain.Auth;
using TravelPlanner.Domain.Notifications;
using TravelPlanner.Domain.Places;
using TravelPlanner.Domain.Routing;
using TravelPlanner.Domain.Trips;
using TravelPlanner.Tests.Routing;

namespace TravelPlanner.Tests.Hosting;

/// <summary>Pulizia giornaliera dei dati che non servono più: solo quelli oltre il limite, il resto resta.</summary>
public class DataRetentionTests(RoutingApiFactory factory) : IClassFixture<RoutingApiFactory>
{
    private async Task<int> CleanAsync()
    {
        using var scope = factory.Services.CreateScope();
        return await scope.ServiceProvider.GetRequiredService<DataRetentionService>().CleanAsync();
    }

    [Fact]
    public async Task OldRowsGo_RecentOnesStay()
    {
        var (client, user) = await factory.CreateUserAsync();
        var trip = await TripApi.CreateTorinoDayAsync(client);
        var now = factory.Clock.GetUtcNow();
        var today = DateOnly.FromDateTime(now.UtcDateTime);
        var dayId = trip.Days[0].Id;

        using (var scope = factory.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<IAppDbContext>();
            RefreshToken Token(string hash, int expiredDaysAgo) =>
                new() { UserId = user.Id, TokenHash = hash, CreatedAt = now.AddDays(-60), ExpiresAt = now.AddDays(-expiredDaysAgo) };
            db.RefreshTokens.AddRange(Token("scaduto-da-tempo", 31), Token("scaduto-da-poco", 29));
            Notification Notice(int daysAgo) =>
                new() { UserId = user.Id, TripName = "Torino", Kind = NotificationKind.TripChanged, ActorName = "Bea", CreatedAt = now.AddDays(-daysAgo) };
            db.Notifications.AddRange(Notice(91), Notice(89));
            db.RainAlerts.AddRange(
                new RainAlert { DayId = dayId, TripId = trip.Id, Date = today.AddDays(-31), SentAt = now.AddDays(-32) },
                new RainAlert { DayId = dayId, TripId = trip.Id, Date = today.AddDays(-29), SentAt = now.AddDays(-30) });
            TripChange Change(int daysAgo) =>
                new() { TripId = trip.Id, Entity = "stop", EntityId = Guid.NewGuid(), Op = "upsert", UserId = user.Id, CreatedAt = now.AddDays(-daysAgo) };
            db.TripChanges.AddRange(Change(366), Change(364));
            RouteCacheEntry Route(string key, int usedDaysAgo) =>
                new() { Key = key, Mode = TravelMode.Walk, Provider = "valhalla", Options = "[]", CreatedAt = now.AddDays(-400), UsedAt = now.AddDays(-usedDaysAgo) };
            DeletedStop Deleted(int daysAgo) =>
                new() { StopId = Guid.NewGuid(), TripId = trip.Id, DayId = dayId, DeletedAt = now.AddDays(-daysAgo), Content = new StopCopy($"Da {daysAgo} giorni", 45, 7, null,
                    PlaceCategory.Other, null, null, 0, null, 60, null, null, 0, [], null, null, null, null, [], [], [], [], [], []) };
            db.DeletedStops.AddRange(Deleted(31), Deleted(29));
            db.RouteCache.AddRange(Route("prova|non-usato", 366), Route("prova|usato", 364));
            await db.SaveChangesAsync();
        }

        Assert.Equal(6, await CleanAsync());

        using (var scope = factory.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<IAppDbContext>();
            var tokens = await db.RefreshTokens.Where(t => t.UserId == user.Id).Select(t => t.TokenHash).ToListAsync();
            Assert.Contains("scaduto-da-poco", tokens);
            Assert.DoesNotContain("scaduto-da-tempo", tokens);
            // La sessione aperta dal test resta.
            Assert.Contains(await db.RefreshTokens.Where(t => t.UserId == user.Id).ToListAsync(), t => t.IsActive(now));
            Assert.Equal(89, (now - (await db.Notifications.SingleAsync(n => n.UserId == user.Id)).CreatedAt).Days);
            Assert.Equal([today.AddDays(-29)], await db.RainAlerts.Where(a => a.TripId == trip.Id).Select(a => a.Date).ToListAsync());
            var changes = await db.TripChanges.Where(c => c.TripId == trip.Id).Select(c => c.CreatedAt).ToListAsync();
            Assert.DoesNotContain(changes, c => c < now.AddDays(-365));
            Assert.Contains(changes, c => Math.Abs((c - now.AddDays(-364)).TotalSeconds) < 1);
            // Le modifiche fatte creando il viaggio restano.
            Assert.Contains(changes, c => c >= now.AddMinutes(-5));
            Assert.Equal("Da 29 giorni", (await db.DeletedStops.SingleAsync(d => d.TripId == trip.Id)).Content.Name);
            var routes = await db.RouteCache.Select(e => e.Key).ToListAsync();
            Assert.Contains("prova|usato", routes);
            Assert.DoesNotContain("prova|non-usato", routes);
            // Percorsi delle tratte del viaggio appena calcolati.
            Assert.Contains(routes, k => k.StartsWith("Walk|", StringComparison.Ordinal));
        }

        var status = factory.Services.GetRequiredService<BackgroundJobMonitor>().Get(BackgroundJob.DataRetention);
        Assert.Equal((6, 0), (status!.Count, status.Failures));

        // Un secondo giro non trova più niente.
        Assert.Equal(0, await CleanAsync());
    }

    [Fact]
    public async Task RouteReadByALeg_IsMarkedAsUsed()
    {
        var (client, _) = await factory.CreateUserAsync();
        var trip = await TripApi.CreateTorinoDayAsync(client);
        var now = factory.Clock.GetUtcNow();
        var old = now.AddDays(-400);

        using (var scope = factory.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<IAppDbContext>();
            Assert.NotEqual(0, await db.RouteCache.Where(e => e.Key.StartsWith("Walk|")).ExecuteUpdateAsync(s => s.SetProperty(e => e.UsedAt, old)));
        }

        // Aprire il viaggio legge i percorsi delle tratte dalla cache e li segna come usati.
        await TripApi.ReadAsync(await client.GetAsync($"/api/trips/{trip.Id}"));
        Assert.Equal(0, await CleanAsync());

        using (var scope = factory.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<IAppDbContext>();
            Assert.All(await db.RouteCache.Where(e => e.Key.StartsWith("Walk|")).ToListAsync(),
                e => Assert.True(Math.Abs((e.UsedAt - now).TotalSeconds) < 1, $"{e.Key}: {e.UsedAt}"));
        }
    }
}
