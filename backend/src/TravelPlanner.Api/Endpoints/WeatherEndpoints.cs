using System.Security.Claims;
using TravelPlanner.Api.Auth;
using TravelPlanner.Application.ExchangeRates;
using TravelPlanner.Application.Weather;

namespace TravelPlanner.Api.Endpoints;

/// <summary>Dati esterni chiamati dall'API: previsioni meteo delle giornate (Open-Meteo) e cambi delle valute (BCE).</summary>
public static class WeatherEndpoints
{
    public static IEndpointRouteBuilder MapWeatherEndpoints(this IEndpointRouteBuilder app)
    {
        app.MapGet("/api/trips/{id:guid}/weather", async (Guid id, ClaimsPrincipal user, WeatherService service, CancellationToken ct) =>
            (await service.GetAsync(user.GetUserId(), id, ct)).ToHttpResult())
            .WithTags("Meteo")
            .RequireAuthorization();

        // Cambio suggerito per le spese in un'altra valuta (cambi di riferimento BCE).
        app.MapGet("/api/exchange-rates", async (string? from, string? to, DateOnly? date, ExchangeRateService service, CancellationToken ct) =>
            (await service.SuggestAsync(from, to, date, ct)).ToHttpResult())
            .WithTags("Cambi")
            .RequireAuthorization();

        return app;
    }
}
