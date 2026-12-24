using System.Globalization;
using System.Net;
using System.Net.Http.Json;
using System.Text.Json.Serialization;
using System.Text.RegularExpressions;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Domain.Places;

namespace TravelPlanner.Infrastructure.Geocoding;

public class GeocodingOptions
{
    public const string SectionName = "Geocoding";

    /// <summary>
    /// Istanza Photon. In sviluppo si può usare quella pubblica (uso moderato); in produzione quella self-hosted
    /// (servizio "photon", dati da infra/scripts/build-geocoding.sh).
    /// </summary>
    public string PhotonBaseUrl { get; set; } = "https://photon.komoot.io";

    /// <summary>
    /// Istanza di riserva (es. quella pubblica), usata se la principale non risponde o non trova nulla: un'istanza
    /// self-hosted contiene solo i paesi importati. Vuota = nessuna riserva.
    /// </summary>
    public string? FallbackBaseUrl { get; set; }

    /// <summary>Lingua fissa dei risultati (es. "de"). Vuota = quella della richiesta.</summary>
    public string? Language { get; set; }

    public TimeSpan Timeout { get; set; } = TimeSpan.FromSeconds(8);
}

/// <summary>Ricerca luoghi su OpenStreetMap tramite Photon (https://github.com/komoot/photon).</summary>
public class PhotonGeocodingService(HttpClient http, IOptions<GeocodingOptions> options, ILogger<PhotonGeocodingService> logger) : IGeocodingService
{
    private readonly GeocodingOptions _options = options.Value;

    public async Task<IReadOnlyList<GeocodingResult>> SearchAsync(string query, double? latitude, double? longitude, int limit, string? language = null, CancellationToken ct = default)
    {
        var url = $"api?q={Uri.EscapeDataString(query)}&limit={limit}";
        if (latitude is { } lat && longitude is { } lon)
            url += $"&lat={Format(lat)}&lon={Format(lon)}";
        return await GetAsync(url, language, ct);
    }

    public async Task<GeocodingResult?> ReverseAsync(double latitude, double longitude, string? language = null, CancellationToken ct = default) =>
        (await GetAsync($"reverse?lat={Format(latitude)}&lon={Format(longitude)}&limit=1", language, ct)).FirstOrDefault();

    // "reverse" con raggio (in km) e più filtri osm_tag, che Photon combina in "o": risultati in ordine di distanza.
    public async Task<IReadOnlyList<GeocodingResult>> NearbyAsync(double latitude, double longitude, int radiusMeters, IReadOnlyList<string> osmTags,
        int limit, string? language = null, CancellationToken ct = default)
    {
        var url = $"reverse?lat={Format(latitude)}&lon={Format(longitude)}&radius={Format(radiusMeters / 1000.0)}&limit={limit}";
        url += string.Concat(osmTags.Select(tag => $"&osm_tag={Uri.EscapeDataString(tag)}"));
        return await GetAsync(url, language, ct);
    }

    private async Task<IReadOnlyList<GeocodingResult>> GetAsync(string relativeUrl, string? language, CancellationToken ct)
    {
        var lang = string.IsNullOrEmpty(_options.Language) ? language : _options.Language;
        if (!string.IsNullOrEmpty(lang))
            relativeUrl += $"&lang={Uri.EscapeDataString(lang)}";

        var fallback = FallbackUri();
        try
        {
            var results = await FetchAsync(new Uri(relativeUrl, UriKind.Relative), ct);
            if (results.Count > 0 || fallback is null)
                return results;
        }
        catch (Exception e) when (IsUnavailable(e, ct))
        {
            // Senza la ricerca né la posizione, che stanno nell'indirizzo: nei log non devono restare.
            logger.LogWarning("Ricerca Photon non riuscita ({Path}): {Error}", PathOf(relativeUrl), e.Message);
            if (fallback is null)
                throw new GeocodingUnavailableException("La ricerca dei luoghi non è al momento disponibile. Riprova tra poco.", e);
        }

        try
        {
            return await FetchAsync(new Uri(fallback, relativeUrl), ct);
        }
        catch (Exception e) when (IsUnavailable(e, ct))
        {
            logger.LogWarning("Ricerca Photon di riserva non riuscita ({Path}): {Error}", PathOf(relativeUrl), e.Message);
            throw new GeocodingUnavailableException("La ricerca dei luoghi non è al momento disponibile. Riprova tra poco.", e);
        }
    }

    private async Task<IReadOnlyList<GeocodingResult>> FetchAsync(Uri url, CancellationToken ct)
    {
        try
        {
            return await FetchOnceAsync(url, ct);
        }
        catch (HttpRequestException e) when (e.StatusCode == HttpStatusCode.BadRequest && url.OriginalString.Contains("&lang="))
        {
            // Ogni istanza conosce solo le lingue con cui è stata importata (quella pubblica: default, de, en, fr):
            // senza lingua i nomi arrivano come sono scritti sul posto.
            var withoutLanguage = Regex.Replace(url.OriginalString, "&lang=[^&]*", "");
            return await FetchOnceAsync(new Uri(withoutLanguage, url.IsAbsoluteUri ? UriKind.Absolute : UriKind.Relative), ct);
        }
    }

    private async Task<IReadOnlyList<GeocodingResult>> FetchOnceAsync(Uri url, CancellationToken ct)
    {
        var collection = await http.GetFromJsonAsync<PhotonFeatureCollection>(url, ct) ?? new PhotonFeatureCollection();
        return collection.Features.Select(ToResult).OfType<GeocodingResult>().ToList();
    }

    /// <summary>L'istanza di riserva, se configurata e diversa dalla principale.</summary>
    private Uri? FallbackUri()
    {
        if (string.IsNullOrWhiteSpace(_options.FallbackBaseUrl))
            return null;
        var fallback = new Uri(_options.FallbackBaseUrl.TrimEnd('/') + "/");
        return fallback == http.BaseAddress ? null : fallback;
    }

    private static string PathOf(string url) => url.Split('?')[0];

    private static bool IsUnavailable(Exception e, CancellationToken ct) =>
        ExternalCalls.IsFailure(e, ct);

    internal static GeocodingResult? ToResult(PhotonFeature feature)
    {
        if (feature.Geometry?.Coordinates is not [var lon, var lat, ..])
            return null;

        var p = feature.Properties ?? new PhotonProperties();
        var street = string.Join(' ', new[] { p.Street, p.HouseNumber }.Where(s => !string.IsNullOrWhiteSpace(s)));
        var locality = string.Join(' ', new[] { p.Postcode, p.City ?? p.Town ?? p.Village }.Where(s => !string.IsNullOrWhiteSpace(s)));
        var addressParts = new[] { street, locality, p.Country }.Where(s => !string.IsNullOrWhiteSpace(s)).ToList();
        var address = addressParts.Count > 0 ? string.Join(", ", addressParts) : null;
        var name = p.Name ?? (street.Length > 0 ? street : address);
        if (string.IsNullOrWhiteSpace(name))
            return null;

        var osmRef = p.OsmType switch
        {
            "N" => $"node/{p.OsmId}",
            "W" => $"way/{p.OsmId}",
            "R" => $"relation/{p.OsmId}",
            _ => null,
        };
        var osmTag = p.OsmKey is null ? null : $"{p.OsmKey}={p.OsmValue}";
        var extra = p.Extra ?? [];
        return new GeocodingResult(name, lat, lon, address, MapCategory(p.OsmKey, p.OsmValue), osmRef, osmTag,
            OpeningHours: Extra(extra, 255, "opening_hours"),
            Website: Extra(extra, 500, "website", "contact:website", "url"),
            Phone: Extra(extra, 50, "phone", "contact:phone"));
    }

    /// <summary>Primo tag OSM presente tra quelli indicati; scartato se più lungo di quanto accetta il luogo.</summary>
    private static string? Extra(Dictionary<string, string> extra, int maxLength, params string[] keys) =>
        keys.Select(key => extra.GetValueOrDefault(key)?.Trim()).FirstOrDefault(value => !string.IsNullOrEmpty(value)) is { } value
            && value.Length <= maxLength ? value : null;

    /// <summary>Traduce la coppia chiave/valore OSM nella categoria dell'app.</summary>
    internal static PlaceCategory MapCategory(string? key, string? value) => (key, value) switch
    {
        ("tourism", "museum" or "gallery") => PlaceCategory.Museum,
        ("tourism", "viewpoint") => PlaceCategory.Viewpoint,
        ("tourism", "hotel" or "hostel" or "guest_house" or "apartment" or "motel" or "camp_site" or "chalet") => PlaceCategory.Accommodation,
        ("tourism", _) or ("historic", _) => PlaceCategory.Sight,
        ("amenity", "restaurant" or "fast_food" or "food_court") => PlaceCategory.Restaurant,
        ("amenity", "cafe" or "ice_cream") => PlaceCategory.Cafe,
        ("amenity", "bar" or "pub" or "biergarten") => PlaceCategory.Bar,
        ("amenity", "bus_station" or "ferry_terminal") => PlaceCategory.Transport,
        ("amenity", "place_of_worship" or "theatre" or "arts_centre") => PlaceCategory.Sight,
        ("shop", _) => PlaceCategory.Shop,
        ("leisure", "park" or "garden" or "nature_reserve") => PlaceCategory.Park,
        ("railway", "station" or "halt" or "tram_stop" or "subway_entrance") => PlaceCategory.Transport,
        ("public_transport", _) or ("aeroway", "aerodrome" or "terminal") => PlaceCategory.Transport,
        ("highway", "bus_stop") => PlaceCategory.Transport,
        _ => PlaceCategory.Other,
    };

    private static string Format(double value) => value.ToString("0.######", CultureInfo.InvariantCulture);
}

internal class PhotonFeatureCollection
{
    [JsonPropertyName("features")]
    public List<PhotonFeature> Features { get; set; } = [];
}

internal class PhotonFeature
{
    [JsonPropertyName("geometry")]
    public PhotonGeometry? Geometry { get; set; }

    [JsonPropertyName("properties")]
    public PhotonProperties? Properties { get; set; }
}

internal class PhotonGeometry
{
    [JsonPropertyName("coordinates")]
    public double[]? Coordinates { get; set; }
}

internal class PhotonProperties
{
    [JsonPropertyName("name")] public string? Name { get; set; }
    [JsonPropertyName("street")] public string? Street { get; set; }
    [JsonPropertyName("housenumber")] public string? HouseNumber { get; set; }
    [JsonPropertyName("postcode")] public string? Postcode { get; set; }
    [JsonPropertyName("city")] public string? City { get; set; }
    [JsonPropertyName("town")] public string? Town { get; set; }
    [JsonPropertyName("village")] public string? Village { get; set; }
    [JsonPropertyName("country")] public string? Country { get; set; }
    [JsonPropertyName("osm_type")] public string? OsmType { get; set; }
    [JsonPropertyName("osm_id")] public long? OsmId { get; set; }
    [JsonPropertyName("osm_key")] public string? OsmKey { get; set; }
    [JsonPropertyName("osm_value")] public string? OsmValue { get; set; }
    [JsonPropertyName("extra")] public Dictionary<string, string>? Extra { get; set; }
}
