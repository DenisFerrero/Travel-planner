using Microsoft.Extensions.Diagnostics.HealthChecks;
using TravelPlanner.Application.Routing;

namespace TravelPlanner.Api;

/// <summary>Stato di Valhalla e OpenTripPlanner: disattivati = sano, attivi ma irraggiungibili = degradato.</summary>
public class RoutingHealthCheck(RoutingAvailability availability, IStreetRoutingProvider street, ITransitRoutingProvider transit) : IHealthCheck
{
    public async Task<HealthCheckResult> CheckHealthAsync(HealthCheckContext context, CancellationToken cancellationToken = default)
    {
        var data = new Dictionary<string, object>();
        var degraded = new List<string>();

        async Task Check(RoutingService service, string name, Func<CancellationToken, Task<bool>> probe)
        {
            if (!availability.IsEnabled(service))
            {
                data[name] = "disabilitato";
                return;
            }
            var ok = await probe(cancellationToken);
            if (ok)
            {
                availability.ReportSuccess(service);
            }
            else
            {
                // Le richieste successive non aspettano il timeout: si passa subito alle stime.
                availability.ReportFailure(service);
                degraded.Add(name);
            }
            data[name] = ok ? "attivo" : "non raggiungibile";
        }

        await Check(RoutingService.Valhalla, "valhalla", street.ProbeAsync);
        await Check(RoutingService.Transit, "otp", transit.ProbeAsync);

        return degraded.Count == 0
            ? HealthCheckResult.Healthy("Percorsi disponibili o disattivati.", data)
            : HealthCheckResult.Degraded($"Non raggiungibili: {string.Join(", ", degraded)}. Si usano tempi stimati.", data: data);
    }
}
