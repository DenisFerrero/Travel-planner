using TravelPlanner.Application.Notifications;

namespace TravelPlanner.Api;

/// <summary>Controlla periodicamente i conti aperti dei viaggi finiti (<see cref="DebtReminderService"/>).</summary>
public class DebtReminderWorker(IServiceScopeFactory scopes, ILogger<DebtReminderWorker> logger) : BackgroundService
{
    public static readonly TimeSpan Interval = TimeSpan.FromMinutes(30);

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        // Un primo giro poco dopo l'avvio, poi a intervalli regolari.
        await Task.Delay(TimeSpan.FromMinutes(1), stoppingToken);
        using var timer = new PeriodicTimer(Interval);
        do
        {
            try
            {
                using var scope = scopes.CreateScope();
                var sent = await scope.ServiceProvider.GetRequiredService<DebtReminderService>().CheckAsync(stoppingToken);
                if (sent > 0)
                    logger.LogInformation("Promemoria dei conti inviati: {Count}", sent);
            }
            catch (Exception e) when (e is not OperationCanceledException)
            {
                logger.LogWarning(e, "Controllo dei conti aperti non riuscito");
            }
        }
        while (await timer.WaitForNextTickAsync(stoppingToken));
    }
}
