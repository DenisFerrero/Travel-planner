using System.Collections.Concurrent;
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

    /// <summary>Dopo un errore il servizio non viene richiamato per questo intervallo, così le pagine non rallentano.</summary>
    public TimeSpan RetryAfter { get; set; } = TimeSpan.FromMinutes(1);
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
public class RoutingAvailability(IOptionsMonitor<RoutingOptions> options, TimeProvider clock)
{
    private readonly ConcurrentDictionary<RoutingService, DateTimeOffset> _failures = new();

    public bool IsEnabled(RoutingService service) => Config(service).Enabled && !string.IsNullOrWhiteSpace(Config(service).BaseUrl);

    /// <summary>Si può chiamare il servizio: attivo e senza errori recenti.</summary>
    public bool IsUsable(RoutingService service) =>
        IsEnabled(service) && (!_failures.TryGetValue(service, out var failedAt) || clock.GetUtcNow() - failedAt >= options.CurrentValue.RetryAfter);

    public void ReportFailure(RoutingService service) => _failures[service] = clock.GetUtcNow();

    public void ReportSuccess(RoutingService service) => _failures.TryRemove(service, out _);

    public RoutingStatusDto GetStatus() => new(Status(RoutingService.Valhalla), Status(RoutingService.Transit));

    private RoutingServiceStatus Status(RoutingService service) =>
        new(IsEnabled(service), IsUsable(service), _failures.TryGetValue(service, out var at) ? at : null, Config(service).Attribution);

    private RoutingServiceOptions Config(RoutingService service) =>
        service == RoutingService.Valhalla ? options.CurrentValue.Valhalla : options.CurrentValue.Transit;
}
