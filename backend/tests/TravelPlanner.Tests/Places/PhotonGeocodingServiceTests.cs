using System.Net;
using System.Text;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Options;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Domain.Places;
using TravelPlanner.Infrastructure.Geocoding;

namespace TravelPlanner.Tests.Places;

public class PhotonGeocodingServiceTests
{
    // Estratto di una risposta reale di Photon (formato GeoJSON).
    private const string SearchResponse = """
        {
          "type": "FeatureCollection",
          "features": [
            {
              "type": "Feature",
              "geometry": { "type": "Point", "coordinates": [12.4922309, 41.8902102] },
              "properties": {
                "osm_type": "W", "osm_id": 27765390, "osm_key": "historic", "osm_value": "monument",
                "name": "Colosseo", "street": "Piazza del Colosseo", "postcode": "00184",
                "city": "Roma", "country": "Italia", "type": "house"
              }
            },
            {
              "type": "Feature",
              "geometry": { "type": "Point", "coordinates": [12.4869, 41.8925] },
              "properties": {
                "osm_type": "N", "osm_id": 123, "osm_key": "highway", "osm_value": "residential",
                "street": "Via Cavour", "housenumber": "10", "city": "Roma", "country": "Italia"
              }
            },
            { "type": "Feature", "geometry": { "type": "Point", "coordinates": [1, 2] }, "properties": {} }
          ]
        }
        """;

    private static PhotonGeocodingService CreateService(HttpMessageHandler handler, GeocodingOptions? options = null) =>
        new(new HttpClient(handler) { BaseAddress = new Uri("https://photon.test/") },
            Options.Create(options ?? new GeocodingOptions()),
            NullLogger<PhotonGeocodingService>.Instance);

    private const string EmptyResponse = """{ "type": "FeatureCollection", "features": [] }""";

    // Risposta di un'istanza importata con -extra-tags opening_hours,website,phone,...
    private const string ExtraResponse = """
        {
          "features": [
            {
              "geometry": { "coordinates": [7.6858, 45.0686] },
              "properties": {
                "osm_type": "N", "osm_id": 1, "osm_key": "tourism", "osm_value": "museum", "name": "Museo Egizio",
                "extra": { "opening_hours": "Mo 09:00-14:00; Tu-Su 09:00-18:30", "contact:website": "https://museoegizio.it", "phone": "+39 011 4406903" }
              }
            }
          ]
        }
        """;

    [Fact]
    public async Task Search_MapsFeaturesAndSendsQuery()
    {
        var handler = new StubHandler(HttpStatusCode.OK, SearchResponse);

        var results = await CreateService(handler).SearchAsync("colosseo roma", 41.9, 12.5, 5);

        Assert.Equal("https://photon.test/api?q=colosseo%20roma&limit=5&lat=41.9&lon=12.5", handler.LastRequest!.RequestUri!.AbsoluteUri);
        Assert.Equal(2, results.Count);

        var colosseo = results[0];
        Assert.Equal("Colosseo", colosseo.Name);
        Assert.Equal(41.8902102, colosseo.Latitude, 6);
        Assert.Equal(12.4922309, colosseo.Longitude, 6);
        Assert.Equal("Piazza del Colosseo, 00184 Roma, Italia", colosseo.Address);
        Assert.Equal(PlaceCategory.Sight, colosseo.Category);
        Assert.Equal("way/27765390", colosseo.OsmRef);

        // Senza nome si usa l'indirizzo.
        Assert.Equal("Via Cavour 10", results[1].Name);
        Assert.Equal("node/123", results[1].OsmRef);
    }

    [Fact]
    public async Task Search_SendsLanguage_UnlessFixedByConfiguration()
    {
        var handler = new StubHandler(HttpStatusCode.OK, EmptyResponse);
        await CreateService(handler).SearchAsync("torino", null, null, 5, "en");
        Assert.EndsWith("&lang=en", handler.LastRequest!.RequestUri!.Query);

        await CreateService(handler, new GeocodingOptions { Language = "de" }).SearchAsync("torino", null, null, 5, "en");
        Assert.EndsWith("&lang=de", handler.LastRequest!.RequestUri!.Query);
    }

    [Fact]
    public async Task Search_ReadsOpeningHoursWebsiteAndPhoneFromExtraTags()
    {
        var result = Assert.Single(await CreateService(new StubHandler(HttpStatusCode.OK, ExtraResponse)).SearchAsync("egizio", null, null, 5));

        Assert.Equal("Mo 09:00-14:00; Tu-Su 09:00-18:30", result.OpeningHours);
        Assert.Equal("https://museoegizio.it", result.Website);
        Assert.Equal("+39 011 4406903", result.Phone);
    }

    [Fact]
    public async Task Fallback_IsUsedWhenThePrimaryFailsOrFindsNothing()
    {
        var options = new GeocodingOptions { FallbackBaseUrl = "https://riserva.test" };
        var handler = new RoutingHandler(request => request.RequestUri!.Host switch
        {
            "riserva.test" => (HttpStatusCode.OK, SearchResponse),
            _ when request.RequestUri.Query.Contains("guasto") => (HttpStatusCode.BadGateway, "errore"),
            _ => (HttpStatusCode.OK, EmptyResponse),
        });
        var service = CreateService(handler, options);

        // Nessun risultato nell'istanza principale (es. un paese non importato).
        Assert.Equal(2, (await service.SearchAsync("parigi", null, null, 5, "it")).Count);
        Assert.Equal(["photon.test", "riserva.test"], handler.Hosts);
        Assert.Equal("https://riserva.test/api?q=parigi&limit=5&lang=it", handler.Requests[^1].AbsoluteUri);

        // Istanza principale guasta.
        Assert.NotNull(await service.ReverseAsync(45, 7, "it"));
        Assert.Equal("riserva.test", handler.Hosts[^1]);
    }

    [Fact]
    public async Task UnsupportedLanguage_RetriesWithoutLanguage()
    {
        // Risposta reale dell'istanza pubblica a lang=it.
        var handler = new RoutingHandler(request => request.RequestUri!.Query.Contains("lang=it")
            ? (HttpStatusCode.BadRequest, """{"lang":[{"message":"Language is not supported. Supported are: default, de, en, fr"}]}""")
            : (HttpStatusCode.OK, SearchResponse));
        var service = CreateService(handler, new GeocodingOptions { FallbackBaseUrl = "https://riserva.test" });

        Assert.Equal(2, (await service.SearchAsync("mole antonelliana", null, null, 5, "it")).Count);
        Assert.Equal(["https://photon.test/api?q=mole%20antonelliana&limit=5&lang=it", "https://photon.test/api?q=mole%20antonelliana&limit=5"],
            handler.Requests.Select(u => u.AbsoluteUri));
    }

    [Fact]
    public async Task Fallback_NotCalledWhenThePrimaryAnswers()
    {
        var handler = new RoutingHandler(_ => (HttpStatusCode.OK, SearchResponse));
        await CreateService(handler, new GeocodingOptions { FallbackBaseUrl = "https://riserva.test" }).SearchAsync("roma", null, null, 5);
        Assert.Equal(["photon.test"], handler.Hosts);
    }

    [Fact]
    public async Task Fallback_AlsoDown_ThrowsGeocodingUnavailable()
    {
        var handler = new RoutingHandler(_ => (HttpStatusCode.ServiceUnavailable, "giù"));
        var service = CreateService(handler, new GeocodingOptions { FallbackBaseUrl = "https://riserva.test" });

        await Assert.ThrowsAsync<GeocodingUnavailableException>(() => service.SearchAsync("roma", null, null, 5));
        Assert.Equal(["photon.test", "riserva.test"], handler.Hosts);
    }

    [Fact]
    public async Task Search_ProviderError_ThrowsGeocodingUnavailable()
    {
        var service = CreateService(new StubHandler(HttpStatusCode.BadGateway, "errore"));

        await Assert.ThrowsAsync<GeocodingUnavailableException>(() => service.SearchAsync("roma", null, null, 5));
    }

    [Theory]
    [InlineData("tourism", "museum", PlaceCategory.Museum)]
    [InlineData("tourism", "hotel", PlaceCategory.Accommodation)]
    [InlineData("tourism", "attraction", PlaceCategory.Sight)]
    [InlineData("amenity", "restaurant", PlaceCategory.Restaurant)]
    [InlineData("amenity", "cafe", PlaceCategory.Cafe)]
    [InlineData("shop", "bakery", PlaceCategory.Shop)]
    [InlineData("leisure", "park", PlaceCategory.Park)]
    [InlineData("railway", "station", PlaceCategory.Transport)]
    [InlineData("highway", "residential", PlaceCategory.Other)]
    public void MapCategory_TranslatesOsmTags(string key, string value, PlaceCategory expected)
    {
        Assert.Equal(expected, PhotonGeocodingService.MapCategory(key, value));
    }

    private class RoutingHandler(Func<HttpRequestMessage, (HttpStatusCode Status, string Body)> respond) : HttpMessageHandler
    {
        public List<Uri> Requests { get; } = [];

        public List<string> Hosts => Requests.Select(uri => uri.Host).ToList();

        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            Requests.Add(request.RequestUri!);
            var (status, body) = respond(request);
            return Task.FromResult(new HttpResponseMessage(status) { Content = new StringContent(body, Encoding.UTF8, "application/json") });
        }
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
