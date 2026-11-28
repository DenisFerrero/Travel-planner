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

    private static PhotonGeocodingService CreateService(StubHandler handler) =>
        new(new HttpClient(handler) { BaseAddress = new Uri("https://photon.test/") },
            Options.Create(new GeocodingOptions()),
            NullLogger<PhotonGeocodingService>.Instance);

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
