using TravelPlanner.Application.Common;

namespace TravelPlanner.Api;

/// <summary>Cancella ogni giorno i dati che non servono più (<see cref="DataRetentionService"/>).</summary>
public class DataRetentionWorker(IServiceScopeFactory scopes, ILogger<DataRetentionWorker> logger) : BackgroundService
{
    public static readonly TimeSpan Interval = TimeSpan.FromDays(1);

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        // Un primo giro qualche minuto dopo l'avvio (dopo gli altri lavori), poi ogni giorno.
        await Task.Delay(TimeSpan.FromMinutes(5), stoppingToken);
        using var timer = new PeriodicTimer(Interval);
        do
        {
            try
            {
                using var scope = scopes.CreateScope();
                var deleted = await scope.ServiceProvider.GetRequiredService<DataRetentionService>().CleanAsync(stoppingToken);
                if (deleted > 0)
                    logger.LogInformation("Dati vecchi cancellati: {Count} righe", deleted);
            }
            catch (Exception e) when (e is not OperationCanceledException)
            {
                logger.LogWarning(e, "Pulizia dei dati vecchi non riuscita");
            }
        }
        while (await timer.WaitForNextTickAsync(stoppingToken));
    }
}
