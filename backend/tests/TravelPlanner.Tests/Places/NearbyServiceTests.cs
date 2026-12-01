using System.Net;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Options;
using System.Text;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Places;
using TravelPlanner.Domain.Places;
using TravelPlanner.Infrastructure.Geocoding;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Places;

public class NearbyServiceTests
{
    // Il Colosseo: i luoghi finti sono a qualche decina o centinaia di metri.
    private const double Lat = 41.8902;
    private const double Lon = 12.4922;

    private sealed class FakeOverpass : INearbyPlacesSource
    {
        public bool Fail { get; set; }
        public int Calls { get; private set; }
        public List<NearbyOsmPlace> Places { get; } = [];

        public Task<IReadOnlyList<NearbyOsmPlace>> AroundAsync(double latitude, double longitude, int radiusMeters, IReadOnlyList<string> osmTags,
            int limit, string? language = null, CancellationToken ct = default)
        {
            Calls++;
            if (Fail)
                throw new HttpRequestException("Overpass occupato", null, HttpStatusCode.GatewayTimeout);
            return Task.FromResult<IReadOnlyList<NearbyOsmPlace>>(Places.ToList());
        }
    }

    private static NearbyService Create(FakeGeocodingService photon, FakeOverpass overpass, string? overpassUrl = null) =>
        new(photon, overpass, new MemoryCache(new MemoryCacheOptions()),
            Options.Create(new NearbyOptions { OverpassUrl = overpassUrl }), NullLogger<NearbyService>.Instance);

    private static NearbyOsmPlace Toilet(string? name, double lat, double lon, string osmRef) =>
        new(name, lat, lon, null, PlaceCategory.Other, osmRef, "amenity=toilets", null, null, null);

    [Fact]
    public void EveryCategory_HasOsmTags()
    {
        foreach (var category in Enum.GetValues<NearbyCategory>())
            Assert.All(NearbyService.Tags(category), tag => Assert.Matches("^[a-z_]+:[a-z_]+$", tag));
        Assert.Contains("amenity:pharmacy", NearbyService.Tags(NearbyCategory.Pharmacies));
        Assert.True(NearbyService.OftenUnnamed(NearbyCategory.Toilets));
        Assert.False(NearbyService.OftenUnnamed(NearbyCategory.Restaurants));
    }

    [Fact]
    public async Task Results_AreWithinRadius_SortedByDistance_WithWalkEstimate()
    {
        var photon = new FakeGeocodingService();
        photon.Nearby.Insert(0, new GeocodingResult("Gelateria", 41.8904, 12.4923, null, PlaceCategory.Cafe, "node/3", "amenity=ice_cream"));
        var service = Create(photon, new FakeOverpass());

        var result = await service.SearchAsync(Lat, Lon, NearbyCategory.Cafes, 800, null, null, "it");

        Assert.Null(result.Error);
        // "Bar Lontano" è a più di 2 km: fuori dal raggio.
        Assert.Equal(["Caffè del Colosseo", "Gelateria"], result.Value!.Select(p => p.Name).Order());
        Assert.Equal("Gelateria", result.Value![0].Name);
        Assert.True(result.Value[0].DistanceMeters < result.Value[1].DistanceMeters);
        // 25 m in linea d'aria × 1,3 a 4,5 km/h: meno di un minuto, arrotondato a 1.
        Assert.Equal(1, result.Value[0].WalkMinutes);
        Assert.Null(result.Value[0].Opening);
        Assert.Equal(["amenity:cafe", "amenity:bar", "amenity:pub"], photon.LastNearby!.Value.Tags);
    }

    [Fact]
    public async Task Opening_IsCheckedAtTheGivenTime()
    {
        var service = Create(new FakeGeocodingService(), new FakeOverpass());

        var morning = await service.SearchAsync(Lat, Lon, NearbyCategory.Cafes, 800, new DateOnly(2027, 4, 10), 9 * 60, "it");
        var night = await service.SearchAsync(Lat, Lon, NearbyCategory.Cafes, 800, new DateOnly(2027, 4, 10), 22 * 60, "it");

        Assert.Equal("open", morning.Value!.Single().Opening!.Status);
        Assert.Equal("afterClosing", night.Value!.Single().Opening!.Status);
    }

    [Fact]
    public async Task Overpass_IsUsedOnlyWhenConfigured_ForOftenUnnamedCategories()
    {
        var photon = new FakeGeocodingService();
        photon.Nearby.Clear();
        photon.Nearby.Add(new GeocodingResult("Bagno pubblico Colosseo", 41.8905, 12.4925, null, PlaceCategory.Other, "node/10", "amenity=toilets"));
        var overpass = new FakeOverpass();
        // Lo stesso bagno (stesso oggetto OSM, con gli orari) e uno senza nome.
        overpass.Places.Add(Toilet("Bagno pubblico Colosseo", 41.8905, 12.4925, "node/10") with { OpeningHours = "24/7" });
        overpass.Places.Add(Toilet(null, 41.8898, 12.4915, "node/11"));

        var withoutOverpass = await Create(photon, overpass).SearchAsync(Lat, Lon, NearbyCategory.Toilets, 500, null, null, null);
        Assert.Single(withoutOverpass.Value!);
        Assert.Equal(0, overpass.Calls);

        var service = Create(photon, overpass, "https://overpass.test/api/interpreter");
        var toilets = await service.SearchAsync(Lat, Lon, NearbyCategory.Toilets, 500, null, null, null);
        Assert.Equal(2, toilets.Value!.Count);
        Assert.Equal("24/7", toilets.Value.Single(p => p.Name is not null).OpeningHours);
        Assert.Contains(toilets.Value, p => p.Name is null);

        // Per i ristoranti basta Photon.
        await service.SearchAsync(Lat, Lon, NearbyCategory.Restaurants, 500, null, null, null);
        Assert.Equal(1, overpass.Calls);
    }

    [Fact]
    public async Task Overpass_ReplacesPhoton_WhenPhotonIsDown()
    {
        var photon = new FakeGeocodingService { Unavailable = true };
        var overpass = new FakeOverpass();
        overpass.Places.Add(new NearbyOsmPlace("Farmacia Celimontana", 41.8890, 12.4930, null, PlaceCategory.Other, "node/20",
            "amenity=pharmacy", null, null, null));

        var result = await Create(photon, overpass, "https://overpass.test/").SearchAsync(Lat, Lon, NearbyCategory.Pharmacies, null, null, null, null);
        Assert.Equal("Farmacia Celimontana", result.Value!.Single().Name);

        overpass.Fail = true;
        await Assert.ThrowsAsync<GeocodingUnavailableException>(() =>
            Create(photon, overpass, "https://overpass.test/").SearchAsync(Lat, Lon, NearbyCategory.Pharmacies, null, null, null, null));
        await Assert.ThrowsAsync<GeocodingUnavailableException>(() =>
            Create(photon, overpass).SearchAsync(Lat, Lon, NearbyCategory.Pharmacies, null, null, null, null));
    }

    [Fact]
    public async Task Results_AreCachedByArea()
    {
        var photon = new FakeGeocodingService();
        var service = Create(photon, new FakeOverpass());

        await service.SearchAsync(Lat, Lon, NearbyCategory.Cafes, 800, null, null, "it");
        photon.Nearby.Clear();
        var again = await service.SearchAsync(Lat + 0.00001, Lon, NearbyCategory.Cafes, 800, new DateOnly(2027, 4, 10), 600, "it");

        Assert.Single(again.Value!);
        Assert.Equal("open", again.Value![0].Opening!.Status);
        Assert.Empty((await service.SearchAsync(Lat, Lon, NearbyCategory.Restaurants, 800, null, null, "it")).Value!);
    }

    [Theory]
    [InlineData(95, 12.0, 50, null, "coordinates")]
    [InlineData(41.0, 12.0, 50, null, "radius")]
    [InlineData(41.0, 12.0, 800, 600, "minute")]
    public async Task InvalidRequests_AreRejected(double lat, double lon, int radius, int? minute, string field)
    {
        var result = await Create(new FakeGeocodingService(), new FakeOverpass()).SearchAsync(lat, lon, NearbyCategory.Cafes, radius, null, minute, null);
        Assert.Equal(ServiceError.Validation, result.Error);
        Assert.Contains(field, result.ValidationErrors!.Keys);
    }

    [Fact]
    public void SameNameNearby_IsMergedOnce()
    {
        NearbyPlaceDto Stop(string osmRef, double lat) =>
            new("Colosseo", lat, 12.4922, null, PlaceCategory.Transport, osmRef, "highway=bus_stop", null, null, null, 0, 0, null);

        // Le due fermate ai lati della strada (20 m) diventano una; un'altra fermata omonima a 300 m no.
        var merged = NearbyService.Deduplicate([Stop("node/1", 41.8900), Stop("node/2", 41.89018), Stop("node/3", 41.8927)]);
        Assert.Equal(["node/1", "node/3"], merged.Select(p => p.OsmRef));
    }
}

public class NearbySourcesTests
{
    [Fact]
    public async Task Photon_AsksReverseWithRadiusAndTags()
    {
        var handler = new StubHandler(HttpStatusCode.OK, """{ "features": [] }""");
        var photon = new PhotonGeocodingService(new HttpClient(handler) { BaseAddress = new Uri("https://photon.test/") },
            Options.Create(new GeocodingOptions()), NullLogger<PhotonGeocodingService>.Instance);

        await photon.NearbyAsync(45.069, 7.6933, 600, ["amenity:cafe", "amenity:ice_cream"], 50);

        Assert.Equal("https://photon.test/reverse?lat=45.069&lon=7.6933&radius=0.6&limit=50&osm_tag=amenity%3Acafe&osm_tag=amenity%3Aice_cream",
            handler.LastRequest!.RequestUri!.AbsoluteUri);
    }

    [Fact]
    public void Overpass_QueryHasOneClausePerTag()
    {
        var query = OverpassNearbySource.Query(45.069, 7.6933, 600, ["amenity:toilets", "amenity:atm"], 60);
        Assert.Equal("""[out:json][timeout:10];(nwr["amenity"="toilets"](around:600,45.069,7.6933);nwr["amenity"="atm"](around:600,45.069,7.6933););out center tags 60;""", query);
    }

    [Fact]
    public async Task Overpass_ElementsBecomePlaces()
    {
        // Risposta inventata nel formato di Overpass: un nodo con nome in più lingue, un'area (centro) senza nome
        // ma con il gestore, un elemento senza i tag cercati.
        const string response = """
            {
              "elements": [
                { "type": "node", "id": 1, "lat": 45.0701, "lon": 7.6940,
                  "tags": { "amenity": "atm", "name": "Bancomat", "name:en": "Cash machine", "operator": "Banca Sella",
                            "addr:street": "Via Po", "addr:housenumber": "12", "addr:city": "Torino", "opening_hours": "24/7" } },
                { "type": "way", "id": 2, "center": { "lat": 45.0688, "lon": 7.6920 },
                  "tags": { "amenity": "toilets", "operator": "Comune di Torino" } },
                { "type": "node", "id": 3, "lat": 45.07, "lon": 7.69, "tags": { "amenity": "bench" } },
                { "type": "node", "id": 4, "lat": 45.07, "lon": 7.69 }
              ]
            }
            """;
        var handler = new StubHandler(HttpStatusCode.OK, response);
        var source = new OverpassNearbySource(new HttpClient(handler) { BaseAddress = new Uri("https://overpass.test/api/interpreter") });

        var places = await source.AroundAsync(45.069, 7.6933, 600, ["amenity:toilets", "amenity:atm"], 60, "en");

        Assert.Equal(HttpMethod.Post, handler.LastRequest!.Method);
        Assert.Equal(2, places.Count);
        var atm = places[0];
        Assert.Equal("Cash machine", atm.Name);
        Assert.Equal("Via Po 12, Torino", atm.Address);
        Assert.Equal("node/1", atm.OsmRef);
        Assert.Equal("amenity=atm", atm.OsmTag);
        Assert.Equal("24/7", atm.OpeningHours);
        var toilets = places[1];
        Assert.Equal("Comune di Torino", toilets.Name);
        Assert.Equal(45.0688, toilets.Latitude);
        Assert.Equal("way/2", toilets.OsmRef);
    }

    private class StubHandler(HttpStatusCode status, string body) : HttpMessageHandler
    {
        public HttpRequestMessage? LastRequest { get; private set; }

        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            LastRequest = request;
            return Task.FromResult(new HttpResponseMessage(status) { Content = new StringContent(body, Encoding.UTF8, "application/json") });
        }
    }
}
