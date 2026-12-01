using Microsoft.Extensions.Options;
using TravelPlanner.Application.Weather;

namespace TravelPlanner.Api;

/// <summary>Controlla periodicamente la pioggia sulle giornate di oggi e domani (<see cref="RainAlertService"/>).</summary>
public class RainAlertWorker(IServiceScopeFactory scopes, IOptions<WeatherOptions> options, ILogger<RainAlertWorker> logger) : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        if (!options.Value.Enabled || !options.Value.RainAlerts)
            return;

        // Un primo giro poco dopo l'avvio, poi a intervalli regolari.
        await Task.Delay(TimeSpan.FromMinutes(1), stoppingToken);
        using var timer = new PeriodicTimer(options.Value.RainCheckInterval);
        do
        {
            try
            {
                using var scope = scopes.CreateScope();
                var sent = await scope.ServiceProvider.GetRequiredService<RainAlertService>().CheckAsync(stoppingToken);
                if (sent > 0)
                    logger.LogInformation("Avvisi di pioggia inviati: {Count}", sent);
            }
            catch (Exception e) when (e is not OperationCanceledException)
            {
                logger.LogWarning(e, "Controllo della pioggia non riuscito");
            }
        }
        while (await timer.WaitForNextTickAsync(stoppingToken));
    }
}
