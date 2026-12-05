using System.Net;
using System.Net.Http.Json;
using TravelPlanner.Application.Places;
using TravelPlanner.Domain.Places;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Places;

public class PlaceTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    // Luoghi reali di Roma, con distanze note dal Colosseo.
    private static object Colosseo(params string[] tags) => new { name = "Colosseo", latitude = 41.8902, longitude = 12.4922, category = "Sight", tags, defaultVisitMinutes = 90 };
    private static object Pantheon(params string[] tags) => new { name = "Pantheon", latitude = 41.8986, longitude = 12.4769, category = "Sight", tags };
    private static object Trattoria() => new { name = "Trattoria da Enzo", latitude = 41.8885, longitude = 12.4768, category = "Restaurant", address = "Via dei Vascellari 29, Roma" };
    private static object Duomo() => new { name = "Duomo di Milano", latitude = 45.4642, longitude = 9.1916, category = "Sight" };

    private static async Task<PlaceDto> CreateAsync(HttpClient client, object body)
    {
        var response = await client.PostAsJsonAsync("/api/places", body);
        Assert.Equal(HttpStatusCode.Created, response.StatusCode);
        return (await response.Content.ReadFromJsonAsync<PlaceDto>(ApiJson.Options))!;
    }

    private static async Task<List<PlaceDto>> ListAsync(HttpClient client, string query = "") =>
        (await client.GetFromJsonAsync<List<PlaceDto>>($"/api/places{query}", ApiJson.Options))!;

    [Fact]
    public async Task Create_Get_Update_Delete()
    {
        var client = await factory.CreateUserClientAsync();

        var created = await CreateAsync(client, new
        {
            name = "  Colosseo ",
            latitude = 41.8902,
            longitude = 12.4922,
            category = "Sight",
            openingHours = "Mo-Su 09:00-19:00",
            website = "https://colosseo.it",
            tags = new[] { "Da vedere", "antica roma" },
        });
        Assert.Equal("Colosseo", created.Name);
        Assert.Equal(new[] { "antica roma", "da vedere" }, created.Tags);
        Assert.Equal(PlaceCategory.Sight, created.Category);

        var fetched = await client.GetFromJsonAsync<PlaceDto>($"/api/places/{created.Id}", ApiJson.Options);
        Assert.Equal(41.8902, fetched!.Latitude, 6);
        Assert.Equal(12.4922, fetched.Longitude, 6);

        var update = await client.PutAsJsonAsync($"/api/places/{created.Id}", new { name = "Anfiteatro Flavio", latitude = 41.8902, longitude = 12.4922, notes = "Prenotare online", tags = new[] { "da vedere" } });
        update.EnsureSuccessStatusCode();
        var updated = (await update.Content.ReadFromJsonAsync<PlaceDto>(ApiJson.Options))!;
        Assert.Equal("Anfiteatro Flavio", updated.Name);
        Assert.Equal(PlaceCategory.Other, updated.Category);
        Assert.Equal(new[] { "da vedere" }, updated.Tags);
        Assert.Null(updated.OpeningHours);

        Assert.Equal(HttpStatusCode.NoContent, (await client.DeleteAsync($"/api/places/{created.Id}")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await client.GetAsync($"/api/places/{created.Id}")).StatusCode);
    }

    [Fact]
    public async Task Places_AreIsolatedBetweenUsers()
    {
        var alice = await factory.CreateUserClientAsync();
        var bob = await factory.CreateUserClientAsync();
        var place = await CreateAsync(alice, Colosseo());

        Assert.Empty(await ListAsync(bob));
        Assert.Equal(HttpStatusCode.NotFound, (await bob.GetAsync($"/api/places/{place.Id}")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await bob.PutAsJsonAsync($"/api/places/{place.Id}", Pantheon())).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await bob.DeleteAsync($"/api/places/{place.Id}")).StatusCode);
        Assert.Single(await ListAsync(alice));
    }

    [Fact]
    public async Task Create_InvalidInput_ReturnsFieldErrors()
    {
        var client = await factory.CreateUserClientAsync();

        var response = await client.PostAsJsonAsync("/api/places", new { name = "", latitude = 95, longitude = 200, website = "colosseo.it", defaultVisitMinutes = -5 });

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        var problem = await response.Content.ReadFromJsonAsync<ValidationProblem>();
        Assert.Equivalent(new[] { "name", "latitude", "longitude", "website", "defaultVisitMinutes" }, problem!.Errors.Keys, strict: true);
    }

    [Fact]
    public async Task Tags_AreNormalizedAndReused()
    {
        var client = await factory.CreateUserClientAsync();
        await CreateAsync(client, Colosseo("Antica Roma", "da vedere"));
        await CreateAsync(client, Pantheon(" antica roma "));

        var tags = await client.GetFromJsonAsync<List<TagDto>>("/api/tags");

        Assert.Equal(["antica roma", "da vedere"], tags!.Select(t => t.Name));
        Assert.Equal(2, tags!.Single(t => t.Name == "antica roma").PlaceCount);

        Assert.Equal(HttpStatusCode.NoContent, (await client.DeleteAsync($"/api/tags/{tags![0].Id}")).StatusCode);
        Assert.All(await ListAsync(client), p => Assert.DoesNotContain("antica roma", p.Tags));
    }

    [Fact]
    public async Task List_FiltersBySearchCategoryAndTag()
    {
        var client = await factory.CreateUserClientAsync();
        await CreateAsync(client, Colosseo("antica roma"));
        await CreateAsync(client, Pantheon());
        await CreateAsync(client, Trattoria());

        Assert.Equal(["Trattoria da Enzo"], (await ListAsync(client, "?q=vascellari")).Select(p => p.Name));
        Assert.Equal(["Trattoria da Enzo"], (await ListAsync(client, "?category=Restaurant")).Select(p => p.Name));
        Assert.Equal(["Colosseo"], (await ListAsync(client, "?tag=Antica%20Roma")).Select(p => p.Name));
        Assert.Equal(["Colosseo", "Pantheon", "Trattoria da Enzo"], (await ListAsync(client)).Select(p => p.Name));
    }

    [Fact]
    public async Task List_FiltersByAreaAndDistance()
    {
        var client = await factory.CreateUserClientAsync();
        await CreateAsync(client, Pantheon());
        await CreateAsync(client, Colosseo());
        await CreateAsync(client, Duomo());

        // Riquadro attorno al centro di Roma.
        var inRome = await ListAsync(client, "?minLon=12.40&minLat=41.85&maxLon=12.55&maxLat=41.95");
        Assert.Equal(["Colosseo", "Pantheon"], inRome.Select(p => p.Name));

        // Vicino al Colosseo: ordinati per distanza, il Pantheon è a ~1,6 km, Milano esclusa dal raggio.
        var near = await ListAsync(client, "?nearLat=41.8902&nearLon=12.4922&radiusKm=5");
        Assert.Equal(["Colosseo", "Pantheon"], near.Select(p => p.Name));
        Assert.Equal(0, near[0].DistanceMeters!.Value, 1);
        Assert.InRange(near[1].DistanceMeters!.Value, 1500, 1700);

        var invalid = await client.GetAsync("/api/places?minLon=12.4&maxLon=12.5");
        Assert.Equal(HttpStatusCode.BadRequest, invalid.StatusCode);
    }

    [Fact]
    public async Task Collections_GroupPlaces()
    {
        var client = await factory.CreateUserClientAsync();
        var create = await client.PostAsJsonAsync("/api/collections", new { name = "Roma", color = "#f2b134" });
        Assert.Equal(HttpStatusCode.Created, create.StatusCode);
        var roma = (await create.Content.ReadFromJsonAsync<CollectionDto>())!;
        Assert.Equal("#F2B134", roma.Color);

        var colosseo = await CreateAsync(client, new { name = "Colosseo", latitude = 41.8902, longitude = 12.4922, collectionIds = new[] { roma.Id } });
        var pantheon = await CreateAsync(client, Pantheon());
        Assert.Equal(HttpStatusCode.NoContent, (await client.PutAsync($"/api/collections/{roma.Id}/places/{pantheon.Id}", null)).StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, (await client.PutAsync($"/api/collections/{roma.Id}/places/{pantheon.Id}", null)).StatusCode);

        var inCollection = await ListAsync(client, $"?collectionId={roma.Id}");
        Assert.Equal(["Colosseo", "Pantheon"], inCollection.Select(p => p.Name));
        Assert.Equal(2, (await client.GetFromJsonAsync<List<CollectionDto>>("/api/collections"))!.Single().PlaceCount);

        Assert.Equal(HttpStatusCode.NoContent, (await client.DeleteAsync($"/api/collections/{roma.Id}/places/{colosseo.Id}")).StatusCode);
        Assert.Equal(["Pantheon"], (await ListAsync(client, $"?collectionId={roma.Id}")).Select(p => p.Name));

        // Eliminare la collezione non elimina i luoghi.
        Assert.Equal(HttpStatusCode.NoContent, (await client.DeleteAsync($"/api/collections/{roma.Id}")).StatusCode);
        Assert.Equal(2, (await ListAsync(client)).Count);
    }

    [Fact]
    public async Task Collections_NameConflictAndOwnership()
    {
        var alice = await factory.CreateUserClientAsync();
        var bob = await factory.CreateUserClientAsync();
        var roma = (await (await alice.PostAsJsonAsync("/api/collections", new { name = "Roma" })).Content.ReadFromJsonAsync<CollectionDto>())!;

        var duplicate = await alice.PostAsJsonAsync("/api/collections", new { name = "ROMA" });
        Assert.Equal(HttpStatusCode.Conflict, duplicate.StatusCode);

        // Bob può usare lo stesso nome, ma non la collezione di Alice.
        Assert.Equal(HttpStatusCode.Created, (await bob.PostAsJsonAsync("/api/collections", new { name = "Roma" })).StatusCode);
        var bobPlace = await bob.PostAsJsonAsync("/api/places", new { name = "Colosseo", latitude = 41.8902, longitude = 12.4922, collectionIds = new[] { roma.Id } });
        Assert.Equal(HttpStatusCode.BadRequest, bobPlace.StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await bob.DeleteAsync($"/api/collections/{roma.Id}")).StatusCode);

        var invalidColor = await alice.PostAsJsonAsync("/api/collections", new { name = "Napoli", color = "giallo" });
        Assert.Equal(HttpStatusCode.BadRequest, invalidColor.StatusCode);
    }

    [Fact]
    public async Task Endpoints_RequireAuthentication()
    {
        var anonymous = factory.CreateClient();

        Assert.Equal(HttpStatusCode.Unauthorized, (await anonymous.GetAsync("/api/places")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await anonymous.GetAsync("/api/collections")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await anonymous.GetAsync("/api/geocoding/search?q=roma")).StatusCode);
    }

    [Fact]
    public async Task Geocoding_SearchAndReverse()
    {
        var client = await factory.CreateUserClientAsync();

        var results = await client.GetFromJsonAsync<List<GeocodingResultBody>>("/api/geocoding/search?q=colosseo&lat=41.9&lon=12.5&limit=50");
        Assert.Equal("Colosseo", Assert.Single(results!).Name);
        Assert.Equal(("colosseo", 41.9, 12.5, 25, "it"), factory.Geocoding.LastSearch);

        // I nomi dei luoghi nella lingua dell'app.
        using var english = new HttpRequestMessage(HttpMethod.Get, "/api/geocoding/search?q=colosseo");
        english.Headers.AcceptLanguage.ParseAdd("en-GB");
        Assert.Equal(HttpStatusCode.OK, (await client.SendAsync(english)).StatusCode);
        Assert.Equal("en", factory.Geocoding.LastSearch!.Value.Language);

        Assert.Equal(HttpStatusCode.BadRequest, (await client.GetAsync("/api/geocoding/search?q=c")).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await client.GetAsync("/api/geocoding/reverse?lat=41.89&lon=12.49")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await client.GetAsync("/api/geocoding/reverse?lat=85&lon=12.49")).StatusCode);
    }

    [Fact]
    public async Task Geocoding_IsLimitedPerUser()
    {
        // Senza limite un solo account poteva far bloccare l'indirizzo del server dall'istanza pubblica di Photon.
        var client = await factory.CreateUserClientAsync();
        for (var i = 0; i < 60; i++)
            Assert.Equal(HttpStatusCode.OK, (await client.GetAsync("/api/geocoding/search?q=colosseo")).StatusCode);

        var refused = await client.GetAsync("/api/geocoding/search?q=colosseo");

        Assert.Equal(HttpStatusCode.TooManyRequests, refused.StatusCode);
        Assert.True(refused.Headers.RetryAfter is not null);
        Assert.Contains("Troppe richieste", await refused.Content.ReadAsStringAsync());
        // Gli altri utenti non ne risentono.
        var other = await factory.CreateUserClientAsync();
        Assert.Equal(HttpStatusCode.OK, (await other.GetAsync("/api/geocoding/search?q=colosseo")).StatusCode);
    }

    [Fact]
    public async Task Geocoding_ProviderDown_Returns503()
    {
        var client = await factory.CreateUserClientAsync();
        factory.Geocoding.Unavailable = true;
        try
        {
            var response = await client.GetAsync("/api/geocoding/search?q=colosseo");
            Assert.Equal(HttpStatusCode.ServiceUnavailable, response.StatusCode);
        }
        finally
        {
            factory.Geocoding.Unavailable = false;
        }
    }

    [Fact]
    public async Task Nearby_ReturnsPlacesByDistance_WithOpening()
    {
        var client = await factory.CreateUserClientAsync();
        Assert.Equal(HttpStatusCode.Unauthorized,
            (await factory.CreateClient().GetAsync("/api/geocoding/nearby?lat=41.8902&lon=12.4922&category=cafes")).StatusCode);

        // Il 10 aprile 2027 alle 21: il caffè (08-20) è chiuso; il bar a 2 km è fuori dal raggio predefinito.
        var places = await client.GetFromJsonAsync<List<NearbyPlaceBody>>(
            "/api/geocoding/nearby?lat=41.8902&lon=12.4922&category=Cafes&date=2027-04-10&minute=1260", ApiJson.Options);
        var cafe = Assert.Single(places!);
        Assert.Equal("Caffè del Colosseo", cafe.Name);
        Assert.InRange(cafe.DistanceMeters, 50, 150);
        Assert.Equal("afterClosing", cafe.Opening!.Status);
        Assert.Equal(800, factory.Geocoding.LastNearby!.Value.Radius);
        Assert.Contains("amenity:cafe", factory.Geocoding.LastNearby.Value.Tags);

        // Categoria sconosciuta e raggio fuori misura, con i messaggi nella lingua della richiesta.
        using var spanish = new HttpRequestMessage(HttpMethod.Get, "/api/geocoding/nearby?lat=41.89&lon=12.49&category=casinos");
        spanish.Headers.AcceptLanguage.ParseAdd("es");
        var unknown = await client.SendAsync(spanish);
        Assert.Equal(HttpStatusCode.BadRequest, unknown.StatusCode);
        Assert.Contains("Categoría no prevista.", await unknown.Content.ReadAsStringAsync());
        Assert.Equal(HttpStatusCode.BadRequest, (await client.GetAsync("/api/geocoding/nearby?lat=41.89&lon=12.49&category=bars&radius=9000")).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await client.GetAsync("/api/geocoding/nearby?lat=41.89&lon=12.49&category=cafes&radius=9000")).StatusCode);

        factory.Geocoding.Unavailable = true;
        try
        {
            // Zona diversa da quella già in cache.
            Assert.Equal(HttpStatusCode.ServiceUnavailable,
                (await client.GetAsync("/api/geocoding/nearby?lat=45.07&lon=7.69&category=pharmacies")).StatusCode);
        }
        finally
        {
            factory.Geocoding.Unavailable = false;
        }
    }

    private record NearbyPlaceBody(string? Name, double Latitude, double Longitude, int DistanceMeters, int WalkMinutes, OpeningBody? Opening);

    private record OpeningBody(string Status);

    private record ValidationProblem(Dictionary<string, string[]> Errors);

    private record GeocodingResultBody(string Name, double Latitude, double Longitude, string? Address, string Category, string? OsmRef);
}
