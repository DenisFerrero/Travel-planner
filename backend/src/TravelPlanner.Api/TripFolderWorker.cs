using TravelPlanner.Application.Trips;

namespace TravelPlanner.Api;

/// <summary>
/// Riallinea cartelle dei file e album delle foto (<see cref="TripFolderService"/>): subito per i viaggi appena
/// modificati, e tutti all'avvio e ogni <see cref="FullSyncInterval"/> (file salvati prima della M37, giri non
/// riusciti perché Immich non rispondeva).
/// </summary>
public class TripFolderWorker(IServiceScopeFactory scopes, TripFolderQueue queue, ILogger<TripFolderWorker> logger) : BackgroundService
{
    public static readonly TimeSpan FullSyncInterval = TimeSpan.FromMinutes(30);

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        await Task.Delay(TimeSpan.FromSeconds(30), stoppingToken);
        var nextFull = DateTimeOffset.UtcNow;
        while (!stoppingToken.IsCancellationRequested)
        {
            if (DateTimeOffset.UtcNow >= nextFull)
            {
                await RunAsync(service => service.SyncAllAsync(stoppingToken), "tutti i viaggi");
                nextFull = DateTimeOffset.UtcNow + FullSyncInterval;
            }

            using var wait = CancellationTokenSource.CreateLinkedTokenSource(stoppingToken);
            wait.CancelAfter(nextFull - DateTimeOffset.UtcNow);
            (Guid TripId, bool Check) item;
            try
            {
                item = await queue.DequeueAsync(wait.Token);
            }
            catch (OperationCanceledException) when (!stoppingToken.IsCancellationRequested)
            {
                continue;
            }
            await RunAsync(service => service.SyncAsync(item.TripId, item.Check, stoppingToken), $"viaggio {item.TripId}");
        }
    }

    private async Task RunAsync(Func<TripFolderService, Task> action, string what)
    {
        try
        {
            using var scope = scopes.CreateScope();
            await action(scope.ServiceProvider.GetRequiredService<TripFolderService>());
        }
        catch (Exception e) when (e is not OperationCanceledException)
        {
            logger.LogWarning(e, "Cartelle non allineate ({What})", what);
        }
    }
}
