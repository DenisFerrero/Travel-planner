using Microsoft.Extensions.Options;

namespace TravelPlanner.Api.Endpoints;

/// <summary>
/// Sfondo delle mappe dell'app: basemap vettoriale (file PMTiles, anche per l'uso offline) e tile raster dove manca.
/// Sta nel server e non nella build dell'app, così la stessa immagine dell'app web vale per ogni installazione.
/// </summary>
public sealed class BasemapOptions
{
    public const string SectionName = "Map";

    /// <summary>Indirizzo del file, assoluto o relativo al dominio dell'API (es. "/tiles/basemap.pmtiles"). Vuoto = tile raster.</summary>
    public string? BasemapUrl { get; set; }

    public string Attribution { get; set; } = "Protomaps © OpenStreetMap";

    /// <summary>Modello dei tile raster ({z}/{x}/{y}). Vuoto = quelli predefiniti dell'app.</summary>
    public string? TileUrl { get; set; }

    public string TileAttribution { get; set; } = "© OpenStreetMap";
}

public sealed record BasemapDto(string Url, string Attribution);

public sealed record RasterTilesDto(string Url, string Attribution);

public sealed record MapConfigDto(BasemapDto? Basemap, RasterTilesDto? Tiles = null);

public static class MapEndpoints
{
    public static IEndpointRouteBuilder MapMapEndpoints(this IEndpointRouteBuilder app)
    {
        app.MapGet("/api/map", (IOptions<BasemapOptions> options) =>
            {
                var map = options.Value;
                return Results.Ok(new MapConfigDto(
                    string.IsNullOrWhiteSpace(map.BasemapUrl) ? null : new BasemapDto(map.BasemapUrl, map.Attribution),
                    string.IsNullOrWhiteSpace(map.TileUrl) ? null : new RasterTilesDto(map.TileUrl, map.TileAttribution)));
            })
            .WithTags("Mappa")
            .RequireAuthorization();
        return app;
    }
}
