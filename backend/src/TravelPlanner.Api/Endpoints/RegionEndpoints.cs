using System.Globalization;
using Microsoft.Extensions.Options;
using TravelPlanner.Application.Routing;

namespace TravelPlanner.Api.Endpoints;

/// <summary>
/// Zone coperte dall'installazione: i file infra/regions/&lt;nome&gt;.env delle regioni attive (REGIONS in
/// .env.production), gli stessi usati dagli script che preparano percorsi, basemap e ricerca dei luoghi.
/// L'app li usa per avvisare quando un viaggio esce dalle zone con percorsi reali e mappa dettagliata.
/// </summary>
public sealed class RegionOptions
{
    public const string SectionName = "Regions";

    /// <summary>Cartella dei file delle regioni (nel container: /regions).</summary>
    public string? Directory { get; set; }

    /// <summary>Regioni attive, separate da spazi o virgole (es. "torino milano"). Vuoto = nessuna zona dichiarata.</summary>
    public string? Active { get; set; }
}

/// <param name="Bbox">Riquadro [ovest, sud, est, nord] in gradi.</param>
/// <param name="Routing">Percorsi reali a piedi, in bici e in auto (Valhalla attivo).</param>
/// <param name="Transit">Orari dei mezzi pubblici (OTP attivo e feed GTFS per la regione).</param>
/// <param name="Basemap">Mappa vettoriale dettagliata, scaricabile per l'uso offline.</param>
public sealed record RegionDto(string Id, string Name, double[] Bbox, bool Routing, bool Transit, bool Basemap);

public static class RegionEndpoints
{
    public static IEndpointRouteBuilder MapRegionEndpoints(this IEndpointRouteBuilder app)
    {
        app.MapGet("/api/regions", (IOptionsSnapshot<RegionOptions> regions, IOptionsSnapshot<RoutingOptions> routing,
                IOptionsSnapshot<BasemapOptions> map, ILoggerFactory loggers) =>
                Results.Ok(Load(regions.Value, routing.Value, map.Value, loggers.CreateLogger("Regions"))))
            .WithTags("Mappa")
            .RequireAuthorization();
        return app;
    }

    internal static List<RegionDto> Load(RegionOptions options, RoutingOptions routing, BasemapOptions map, ILogger logger)
    {
        var result = new List<RegionDto>();
        if (string.IsNullOrWhiteSpace(options.Directory) || string.IsNullOrWhiteSpace(options.Active))
            return result;

        foreach (var id in options.Active.Split([' ', ',', ';'], StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries).Distinct())
        {
            var path = Path.Combine(options.Directory, id + ".env");
            // Il nome finisce in un percorso: niente cartelle o "..".
            if (id.IndexOfAny(['/', '\\', '.']) >= 0 || !File.Exists(path))
            {
                logger.LogWarning("Regione {Region} indicata in REGIONS ma senza file {Path}", id, path);
                continue;
            }

            var values = ReadEnvFile(path);
            if (ParseBbox(values.GetValueOrDefault("BBOX")) is not { } bbox)
            {
                logger.LogWarning("Regione {Region}: manca BBOX valido in {Path}", id, path);
                continue;
            }

            result.Add(new RegionDto(
                id,
                values.GetValueOrDefault("NAME") is { Length: > 0 } name ? name : id,
                bbox,
                Routing: routing.Valhalla.Enabled,
                Transit: routing.Transit.Enabled && !string.IsNullOrWhiteSpace(values.GetValueOrDefault("GTFS_URLS")),
                Basemap: !string.IsNullOrWhiteSpace(map.BasemapUrl)));
        }
        return result;
    }

    /// <summary>Righe CHIAVE=valore come le legge bash (commenti con #, valori anche tra virgolette).</summary>
    internal static Dictionary<string, string> ReadEnvFile(string path)
    {
        var values = new Dictionary<string, string>(StringComparer.Ordinal);
        foreach (var raw in File.ReadLines(path))
        {
            var line = raw.Trim();
            if (line.Length == 0 || line.StartsWith('#') || line.IndexOf('=') is not (> 0 and var eq))
                continue;
            var value = line[(eq + 1)..].Trim();
            if (value.Length >= 2 && (value[0] is '"' or '\'') && value[^1] == value[0])
                value = value[1..^1];
            values[line[..eq].Trim()] = value;
        }
        return values;
    }

    internal static double[]? ParseBbox(string? text)
    {
        var parts = text?.Split(',', StringSplitOptions.TrimEntries) ?? [];
        if (parts.Length != 4)
            return null;
        var numbers = new double[4];
        for (var i = 0; i < 4; i++)
            if (!double.TryParse(parts[i], NumberStyles.Float, CultureInfo.InvariantCulture, out numbers[i]))
                return null;
        var (west, south, east, north) = (numbers[0], numbers[1], numbers[2], numbers[3]);
        return west is >= -180 and <= 180 && east is >= -180 and <= 180 && south is >= -90 and <= 90 && north is >= -90 and <= 90
            && west < east && south < north ? numbers : null;
    }
}
