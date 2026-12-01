using System.Globalization;
using System.Text.Json;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Routing;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Places;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Places;

public class NearbyOptions
{
    public const string SectionName = "Nearby";

    /// <summary>
    /// Overpass API (es. https://overpass-api.de/api/interpreter), facoltativa. Serve per ciò che spesso non ha un
    /// nome e che Photon quindi non conosce (bagni, bancomat, parcheggi). Vuota = solo Photon.
    /// </summary>
    public string? OverpassUrl { get; set; }

    public TimeSpan Timeout { get; set; } = TimeSpan.FromSeconds(12);

    /// <summary>Per quanto tempo si riusano i risultati di una zona.</summary>
    public TimeSpan CacheDuration { get; set; } = TimeSpan.FromMinutes(15);
}

/// <summary>Categorie della ricerca "Cosa c'è qui vicino", ciascuna con i suoi tag OpenStreetMap.</summary>
public enum NearbyCategory
{
    Restaurants,
    Cafes,
    IceCream,
    Supermarkets,
    Pharmacies,
    Toilets,
    Atms,
    TransitStops,
    Parking,
    Sights,
}

/// <param name="Name">Nullo per gli oggetti senza nome (un bancomat, un bagno): l'app mostra la categoria.</param>
/// <param name="WalkMinutes">Stima a piedi come per le tratte senza servizi di percorso (linea d'aria × 1,3).</param>
/// <param name="Opening">Aperto o no all'ora indicata; nullo se l'ora non è indicata o gli orari non sono noti.</param>
public record NearbyPlaceDto(
    string? Name,
    double Latitude,
    double Longitude,
    string? Address,
    PlaceCategory Category,
    string? OsmRef,
    string? OsmTag,
    string? OpeningHours,
    string? Website,
    string? Phone,
    int DistanceMeters,
    int WalkMinutes,
    OpeningDto? Opening);

/// <summary>
/// "Cosa c'è qui vicino": luoghi di una categoria intorno a un punto (una tappa, un pernottamento, la posizione del
/// telefono). Fonte principale Photon (la stessa della ricerca dei luoghi, con il filtro sui tag); per le categorie
/// spesso senza nome, o se Photon non risponde, l'Overpass API se configurata. Le chiamate partono solo da qui.
/// </summary>
public class NearbyService(
    IGeocodingService photon,
    INearbyPlacesSource overpass,
    IMemoryCache cache,
    IOptions<NearbyOptions> options,
    ILogger<NearbyService> logger)
{
    public const int DefaultRadius = 800;
    public const int MaxRadius = 3000;
    public const int MaxResults = 40;

    /// <summary>Tag OSM di ogni categoria (combinati in "o").</summary>
    public static IReadOnlyList<string> Tags(NearbyCategory category) => category switch
    {
        NearbyCategory.Restaurants => ["amenity:restaurant", "amenity:fast_food", "amenity:food_court"],
        NearbyCategory.Cafes => ["amenity:cafe", "amenity:bar", "amenity:pub"],
        NearbyCategory.IceCream => ["amenity:ice_cream", "shop:ice_cream"],
        NearbyCategory.Supermarkets => ["shop:supermarket", "shop:convenience"],
        NearbyCategory.Pharmacies => ["amenity:pharmacy"],
        NearbyCategory.Toilets => ["amenity:toilets"],
        // Le banche hanno quasi sempre lo sportello; i bancomat isolati spesso non hanno nome.
        NearbyCategory.Atms => ["amenity:atm", "amenity:bank"],
        NearbyCategory.TransitStops => ["highway:bus_stop", "railway:tram_stop", "railway:station", "railway:halt",
            "railway:subway_entrance", "amenity:ferry_terminal"],
        NearbyCategory.Parking => ["amenity:parking"],
        _ => ["tourism:museum", "tourism:gallery", "tourism:attraction", "tourism:viewpoint", "historic:monument"],
    };

    /// <summary>Categorie in cui gli oggetti spesso non hanno nome: con Overpass configurata si chiede prima a lei.</summary>
    public static bool OftenUnnamed(NearbyCategory category) =>
        category is NearbyCategory.Toilets or NearbyCategory.Atms or NearbyCategory.Parking;

    /// <param name="date">Giorno in cui si va (per gli orari di apertura), con <paramref name="minute"/> dalla mezzanotte.</param>
    public async Task<ServiceResult<List<NearbyPlaceDto>>> SearchAsync(double latitude, double longitude, NearbyCategory category,
        int? radius, DateOnly? date, int? minute, string? language, CancellationToken ct = default)
    {
        var errors = new Dictionary<string, string[]>();
        if (latitude is < -90 or > 90 || longitude is < -180 or > 180)
            errors["coordinates"] = ["Coordinate non valide."];
        if (radius is < 100 or > MaxRadius)
            errors["radius"] = ["Il raggio deve essere tra 100 m e 3 km."];
        if (minute is < 0 or >= 2880 || (minute is null) != (date is null))
            errors["minute"] = ["Indica giorno e ora insieme."];
        if (errors.Count > 0)
            return ServiceResult<List<NearbyPlaceDto>>.Invalid(errors);

        var meters = radius ?? DefaultRadius;
        var found = await FindAsync(latitude, longitude, category, meters, language, ct);
        var places = found
            .Select(p =>
            {
                var walk = RouteEstimator.Estimate(TravelMode.Walk, new GeoPoint(latitude, longitude), new GeoPoint(p.Latitude, p.Longitude));
                var distance = (int)Math.Round(GeoMath.DistanceMeters(latitude, longitude, p.Latitude, p.Longitude));
                return p with
                {
                    DistanceMeters = distance,
                    WalkMinutes = Math.Max(1, (int)Math.Round(walk.DurationSeconds / 60.0)),
                    Opening = date is { } d && minute is { } m ? Opening(p.OpeningHours, d, m) : null,
                };
            })
            // Photon misura il raggio a modo suo: si tiene solo ciò che è davvero entro il raggio chiesto.
            .Where(p => p.DistanceMeters <= meters * 1.1)
            .OrderBy(p => p.DistanceMeters)
            .Take(MaxResults)
            .ToList();
        return ServiceResult<List<NearbyPlaceDto>>.Ok(places);
    }

    /// <summary>Risultati delle fonti, uniti e senza doppioni; in cache per zona (circa 10 m), categoria e lingua.</summary>
    private async Task<List<NearbyPlaceDto>> FindAsync(double latitude, double longitude, NearbyCategory category, int meters, string? language,
        CancellationToken ct)
    {
        var key = string.Create(CultureInfo.InvariantCulture, $"nearby|{category}|{latitude:F4}|{longitude:F4}|{meters}|{language}");
        if (cache.TryGetValue(key, out List<NearbyPlaceDto>? cached) && cached is not null)
            return cached;

        var tags = Tags(category);
        var overpassEnabled = !string.IsNullOrWhiteSpace(options.Value.OverpassUrl);
        var results = new List<NearbyPlaceDto>();
        var photonFailed = false;
        try
        {
            results.AddRange((await photon.NearbyAsync(latitude, longitude, meters, tags, 50, language, ct)).Select(FromPhoton));
        }
        catch (GeocodingUnavailableException e)
        {
            photonFailed = true;
            if (!overpassEnabled)
                throw;
            logger.LogWarning(e, "Photon non risponde: si cercano i luoghi vicini solo su Overpass");
        }

        if (overpassEnabled && (photonFailed || OftenUnnamed(category)))
        {
            try
            {
                var extra = await overpass.AroundAsync(latitude, longitude, meters, tags, 60, language, ct);
                results.AddRange(extra.Select(FromOverpass));
            }
            catch (Exception e) when (e is HttpRequestException or TaskCanceledException or JsonException && !ct.IsCancellationRequested)
            {
                logger.LogWarning(e, "Overpass non risponde");
                if (photonFailed)
                    throw new GeocodingUnavailableException("La ricerca dei luoghi non è al momento disponibile. Riprova tra poco.", e);
            }
        }

        var unique = Deduplicate(results);
        cache.Set(key, unique, options.Value.CacheDuration);
        return unique;
    }

    /// <summary>Stesso oggetto OSM, o stesso nome a meno di 40 m (es. le due fermate ai lati della strada).</summary>
    public static List<NearbyPlaceDto> Deduplicate(IEnumerable<NearbyPlaceDto> places)
    {
        var kept = new List<NearbyPlaceDto>();
        foreach (var place in places)
        {
            var duplicate = kept.FindIndex(k =>
                (place.OsmRef is not null && k.OsmRef == place.OsmRef)
                || (place.Name is not null && string.Equals(k.Name, place.Name, StringComparison.OrdinalIgnoreCase)
                    && GeoMath.DistanceMeters(k.Latitude, k.Longitude, place.Latitude, place.Longitude) < 40));
            if (duplicate < 0)
                kept.Add(place);
            // Si tengono gli orari e i contatti da chi li ha (Photon pubblica non li importa).
            else if (kept[duplicate].OpeningHours is null && place.OpeningHours is not null)
                kept[duplicate] = kept[duplicate] with { OpeningHours = place.OpeningHours, Website = kept[duplicate].Website ?? place.Website, Phone = kept[duplicate].Phone ?? place.Phone };
        }
        return kept;
    }

    private static OpeningDto? Opening(string? hours, DateOnly date, int minute)
    {
        if (OpeningHours.Parse(hours) is not { } parsed)
            return null;
        // Oltre la mezzanotte si guarda il giorno dopo.
        var day = minute >= 1440 ? date.AddDays(1) : date;
        return OpeningDto.From(parsed.Check(day.DayOfWeek, minute % 1440, minute % 1440 + 1));
    }

    private static NearbyPlaceDto FromPhoton(GeocodingResult r) =>
        new(r.Name, r.Latitude, r.Longitude, r.Address, r.Category, r.OsmRef, r.OsmTag, r.OpeningHours, r.Website, r.Phone, 0, 0, null);

    private static NearbyPlaceDto FromOverpass(NearbyOsmPlace p) =>
        new(p.Name, p.Latitude, p.Longitude, p.Address, p.Category, p.OsmRef, p.OsmTag, p.OpeningHours, p.Website, p.Phone, 0, 0, null);
}
