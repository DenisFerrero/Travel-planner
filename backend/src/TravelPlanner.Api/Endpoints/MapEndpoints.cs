using Microsoft.Extensions.Options;

namespace TravelPlanner.Api.Endpoints;

/// <summary>Basemap vettoriale (file PMTiles) da cui l'app disegna la mappa e scarica le zone per l'uso offline.</summary>
public sealed class BasemapOptions
{
    public const string SectionName = "Map";

    /// <summary>Indirizzo del file, assoluto o relativo al dominio dell'API (es. "/tiles/basemap.pmtiles"). Vuoto = tile raster.</summary>
    public string? BasemapUrl { get; set; }

    public string Attribution { get; set; } = "Protomaps © OpenStreetMap";
}

public sealed record BasemapDto(string Url, string Attribution);

public sealed record MapConfigDto(BasemapDto? Basemap);

public static class MapEndpoints
{
    public static IEndpointRouteBuilder MapMapEndpoints(this IEndpointRouteBuilder app)
    {
        app.MapGet("/api/map", (IOptions<BasemapOptions> options) =>
            {
                var map = options.Value;
                return Results.Ok(new MapConfigDto(string.IsNullOrWhiteSpace(map.BasemapUrl) ? null : new BasemapDto(map.BasemapUrl, map.Attribution)));
            })
            .WithTags("Mappa")
            .RequireAuthorization();
        return app;
    }
}
