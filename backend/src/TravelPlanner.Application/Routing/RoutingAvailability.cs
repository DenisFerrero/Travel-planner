using System.Collections.Concurrent;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;

namespace TravelPlanner.Application.Routing;

public class RoutingServiceOptions
{
    /// <summary>False per spegnere il servizio (es. server sotto carico): l'API usa le stime.</summary>
    public bool Enabled { get; set; }

    public string BaseUrl { get; set; } = "";

    public TimeSpan Timeout { get; set; } = TimeSpan.FromSeconds(8);

    /// <summary>Crediti dei dati da mostrare nell'app (es. licenza del feed GTFS).</summary>
    public string? Attribution { get; set; }
}

public class RoutingOptions
{
    public const string SectionName = "Routing";

    public RoutingServiceOptions Valhalla { get; set; } = new() { BaseUrl = "http://localhost:8002" };

    public RoutingServiceOptions Transit { get; set; } = new() { BaseUrl = "http://localhost:8080", Timeout = TimeSpan.FromSeconds(10) };

    /// <summary>
    /// Dopo un errore il servizio non viene richiamato per questo intervallo, così le pagine non rallentano; poi lo
    /// ricontrolla una sonda in background, non la richiesta di un utente.
    /// </summary>
    public TimeSpan RetryAfter { get; set; } = TimeSpan.FromMinutes(1);

    /// <summary>
    /// Tempo per i percorsi in una sola risposta: oltre, le tratte che mancano si stimano e si calcolano alla lettura
    /// successiva. L'app aspetta 20 secondi, poi direbbe che la modifica (già salvata) non è riuscita.
    /// </summary>
    public TimeSpan MaxWait { get; set; } = TimeSpan.FromSeconds(8);
}

public enum RoutingService
{
    Valhalla,
    Transit,
}

public record RoutingServiceStatus(bool Enabled, bool Available, DateTimeOffset? LastFailureAt, string? Attribution);

public record RoutingStatusDto(RoutingServiceStatus Street, RoutingServiceStatus Transit);

/// <summary>
/// Stato dei servizi di percorso: disattivati da configurazione oppure in pausa dopo un errore
/// (interruttore automatico). Singleton condiviso da tutte le richieste.
/// </summary>
public class RoutingAvailability(IOptionsMonitor<RoutingOptions> options, TimeProvider clock, IServiceScopeFactory scopes, ILogger<RoutingAvailability> logger)
{
    private readonly ConcurrentDictionary<RoutingService, DateTimeOffset> _failures = new();
    private readonly ConcurrentDictionary<RoutingService, Task> _probes = new();

    public bool IsEnabled(RoutingService service) => Config(service).Enabled && !string.IsNullOrWhiteSpace(Config(service).BaseUrl);

    /// <summary>
    /// Si può chiamare il servizio: attivo e senza errori recenti. Finita la pausa dopo un errore non si riprova con
    /// la richiesta di un utente, che aspetterebbe il rifiuto o il timeout (su Windows ~4 s per una porta chiusa): parte
    /// una sonda in background e il servizio torna utilizzabile quando risponde.
    /// </summary>
    public bool IsUsable(RoutingService service)
    {
        if (!IsEnabled(service))
            return false;
        if (!_failures.TryGetValue(service, out var failedAt))
            return true;
        if (clock.GetUtcNow() - failedAt >= options.CurrentValue.RetryAfter)
            StartProbe(service);
        return false;
    }

    public void ReportFailure(RoutingService service) => _failures[service] = clock.GetUtcNow();

    public void ReportSuccess(RoutingService service) => _failures.TryRemove(service, out _);

    /// <summary>Sonda in corso per <paramref name="service"/>, se c'è (per i test).</summary>
    public Task? PendingProbe(RoutingService service) => _probes.TryGetValue(service, out var probe) ? probe : null;

    public RoutingStatusDto GetStatus() => new(Status(RoutingService.Valhalla), Status(RoutingService.Transit));

    private void StartProbe(RoutingService service)
    {
        var started = new TaskCompletionSource();
        if (!_probes.TryAdd(service, started.Task))
            return;
        _ = Task.Run(async () =>
        {
            try
            {
                using var scope = scopes.CreateScope();
                var ok = service == RoutingService.Valhalla
                    ? await scope.ServiceProvider.GetRequiredService<IStreetRoutingProvider>().ProbeAsync()
                    : await scope.ServiceProvider.GetRequiredService<ITransitRoutingProvider>().ProbeAsync();
                if (ok)
                {
                    logger.LogInformation("Servizio di percorso {Service} di nuovo raggiungibile", service);
                    ReportSuccess(service);
                }
                else
                    ReportFailure(service);
            }
            catch (Exception e)
            {
                logger.LogWarning(e, "Sonda del servizio di percorso {Service} non riuscita", service);
                ReportFailure(service);
            }
            finally
            {
                _probes.TryRemove(service, out _);
                started.SetResult();
            }
        });
    }

    private RoutingServiceStatus Status(RoutingService service) =>
        new(IsEnabled(service), IsUsable(service), _failures.TryGetValue(service, out var at) ? at : null, Config(service).Attribution);

    private RoutingServiceOptions Config(RoutingService service) =>
        service == RoutingService.Valhalla ? options.CurrentValue.Valhalla : options.CurrentValue.Transit;
}
