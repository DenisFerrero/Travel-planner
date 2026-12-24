using System.Net.Http.Json;
using System.Text.Json;
using TravelPlanner.Application.Routing;

namespace TravelPlanner.Infrastructure.Routing;

internal static class RoutingResponse
{
    /// <summary>
    /// Corpo di una risposta riuscita di un servizio di percorso. Vuoto, interrotto o non JSON (es. la pagina di un
    /// proxy) vale come servizio che non risponde: si stimano le tratte, non fallisce la richiesta.
    /// </summary>
    public static async Task<T> ReadAsync<T>(HttpResponseMessage response, string service, CancellationToken ct)
    {
        try
        {
            return await response.Content.ReadFromJsonAsync<T>(ct) ?? throw new RoutingUnavailableException($"Risposta di {service} vuota.");
        }
        catch (Exception e) when (e is JsonException or IOException or HttpRequestException or NotSupportedException
            || (e is OperationCanceledException && !ct.IsCancellationRequested))
        {
            throw new RoutingUnavailableException($"Risposta di {service} non leggibile.", e);
        }
    }
}
