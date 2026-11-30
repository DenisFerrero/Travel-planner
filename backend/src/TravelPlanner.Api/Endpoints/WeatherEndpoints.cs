using System.Security.Claims;
using TravelPlanner.Api.Auth;
using TravelPlanner.Application.Weather;

namespace TravelPlanner.Api.Endpoints;

/// <summary>Previsioni meteo delle giornate del viaggio (Open-Meteo).</summary>
public static class WeatherEndpoints
{
    public static IEndpointRouteBuilder MapWeatherEndpoints(this IEndpointRouteBuilder app)
    {
        app.MapGet("/api/trips/{id:guid}/weather", async (Guid id, ClaimsPrincipal user, WeatherService service, CancellationToken ct) =>
            (await service.GetAsync(user.GetUserId(), id, ct)).ToHttpResult())
            .WithTags("Meteo")
            .RequireAuthorization();

        return app;
    }
}
