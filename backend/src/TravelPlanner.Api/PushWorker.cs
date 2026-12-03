using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Notifications;

namespace TravelPlanner.Api;

/// <summary>
/// Manda le notifiche push (<see cref="PushService"/>): subito per gli utenti con notifiche appena salvate, e ogni
/// <see cref="SweepInterval"/> per quelle rimaste indietro (API riavviata, servizio push che non rispondeva), insieme
/// alla pulizia dei dispositivi senza più una sessione.
/// </summary>
public class PushWorker(IServiceScopeFactory scopes, PushQueue queue, IOptions<PushOptions> options, TimeProvider clock, ILogger<PushWorker> logger)
    : BackgroundService
{
    public static readonly TimeSpan SweepInterval = TimeSpan.FromMinutes(10);

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        var nextSweep = DateTimeOffset.UtcNow + TimeSpan.FromMinutes(1);
        while (!stoppingToken.IsCancellationRequested)
        {
            if (DateTimeOffset.UtcNow >= nextSweep)
            {
                await RunAsync(SweepAsync, "giro periodico", stoppingToken);
                nextSweep = DateTimeOffset.UtcNow + SweepInterval;
            }

            using var wait = CancellationTokenSource.CreateLinkedTokenSource(stoppingToken);
            wait.CancelAfter(nextSweep - DateTimeOffset.UtcNow);
            Guid userId;
            try
            {
                userId = await queue.DequeueAsync(wait.Token);
            }
            catch (OperationCanceledException) when (!stoppingToken.IsCancellationRequested)
            {
                continue;
            }
            await RunAsync((service, _, ct) => service.SendPendingAsync(userId, ct), "notifiche nuove", stoppingToken);
        }
    }

    private async Task<int> SweepAsync(PushService service, IAppDbContext db, CancellationToken ct)
    {
        var from = clock.GetUtcNow() - options.Value.MaxDelay;
        var users = await db.Notifications
            .Where(n => n.ReadAt == null && n.CreatedAt >= from && (n.PushedAt == null || n.PushedAt < n.CreatedAt))
            .Select(n => n.UserId)
            .Distinct()
            .ToListAsync(ct);
        foreach (var user in users)
            await service.SendPendingAsync(user, ct);
        return await service.CleanupAsync(ct);
    }

    private async Task RunAsync(Func<PushService, IAppDbContext, CancellationToken, Task<int>> action, string what, CancellationToken ct)
    {
        try
        {
            using var scope = scopes.CreateScope();
            await action(scope.ServiceProvider.GetRequiredService<PushService>(), scope.ServiceProvider.GetRequiredService<IAppDbContext>(), ct);
        }
        catch (Exception e) when (e is not OperationCanceledException)
        {
            logger.LogWarning(e, "Notifiche push non inviate ({What})", what);
        }
    }
}
