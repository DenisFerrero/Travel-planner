using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text;
using TravelPlanner.Application.Places;
using TravelPlanner.Domain.Places;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Places;

public class PlaceImportTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static MultipartFormDataContent Upload(string fileName, string content)
    {
        var form = new MultipartFormDataContent();
        var file = new ByteArrayContent(Encoding.UTF8.GetBytes(content));
        file.Headers.ContentType = new MediaTypeHeaderValue("application/octet-stream");
        form.Add(file, "file", fileName);
        return form;
    }

    private static async Task<PlaceImportPreview> PreviewAsync(HttpClient client, string fileName, string content)
    {
        var response = await client.PostAsync("/api/places/import/preview", Upload(fileName, content));
        Assert.True(response.IsSuccessStatusCode, await response.Content.ReadAsStringAsync());
        return (await response.Content.ReadFromJsonAsync<PlaceImportPreview>(ApiJson.Options))!;
    }

    // Pantheon già salvato; nel file: il Pantheon (a pochi metri), un luogo nuovo, uno senza posizione, un doppione.
    private const string Csv = "Title,Note,URL\n" +
                               "Pantheon,,\"https://www.google.com/maps/search/41.89865,12.47695\"\n" +
                               "Fontana di Trevi,Monetina,\"https://maps.google.com/?q=41.9009,12.4833\"\n" +
                               "Il Colosseo,,https://www.google.com/maps/place/Colosseo/data=!4m2!3m1!1s0x0:0x1\n" +
                               "Fontana di Trevi,,\"https://maps.google.com/?q=41.9010,12.4834\"\n";

    [Fact]
    public async Task Preview_FindsPositionsAndDuplicates_WithoutSaving()
    {
        var client = await factory.CreateUserClientAsync();
        var pantheon = await client.PostAsJsonAsync("/api/places", new { name = "Pantheon", latitude = 41.8986, longitude = 12.4769, category = "Sight" });
        var saved = (await pantheon.Content.ReadFromJsonAsync<PlaceDto>(ApiJson.Options))!;

        var preview = await PreviewAsync(client, "Roma.csv", Csv);

        Assert.Equal("google-csv", preview.Format);
        Assert.Equal("Roma", preview.SuggestedCollection);
        Assert.False(preview.GeocodingUnavailable);
        Assert.Equal([PlaceImportStatus.Duplicate, PlaceImportStatus.New, PlaceImportStatus.ToCheck, PlaceImportStatus.Duplicate], preview.Places.Select(p => p.Status));
        Assert.Equal(saved.Id, preview.Places[0].ExistingPlaceId);
        Assert.Null(preview.Places[3].ExistingPlaceId);
        Assert.Equal("Monetina", preview.Places[1].Notes);
        // Il nome senza coordinate è stato cercato (ricerca finta: sempre il Colosseo).
        var found = preview.Places[2];
        Assert.Equal((41.8902, 12.4922), (found.Latitude, found.Longitude));
        Assert.Equal("Piazza del Colosseo, 00184 Roma, Italia", found.Address);
        Assert.Equal(PlaceCategory.Sight, found.Category);
        Assert.Equal("Il Colosseo", factory.Geocoding.LastSearch?.Query);

        var places = (await client.GetFromJsonAsync<List<PlaceDto>>("/api/places", ApiJson.Options))!;
        Assert.Single(places);
    }

    [Fact]
    public async Task Preview_WithoutGeocoding_LeavesPlacesWithoutPosition()
    {
        var client = await factory.CreateUserClientAsync();
        factory.Geocoding.Unavailable = true;
        try
        {
            var preview = await PreviewAsync(client, "Roma.csv", Csv);
            Assert.True(preview.GeocodingUnavailable);
            Assert.Equal(PlaceImportStatus.NoLocation, preview.Places[2].Status);
            Assert.Null(preview.Places[2].Latitude);
        }
        finally
        {
            factory.Geocoding.Unavailable = false;
        }
    }

    [Fact]
    public async Task Preview_RejectsUnknownFiles_InTheRequestLanguage()
    {
        var client = await factory.CreateUserClientAsync();
        var italian = await client.PostAsync("/api/places/import/preview", Upload("note.txt", "solo testo"));
        Assert.Equal(HttpStatusCode.BadRequest, italian.StatusCode);
        Assert.Contains("Formato non riconosciuto", await italian.Content.ReadAsStringAsync());

        using var request = new HttpRequestMessage(HttpMethod.Post, "/api/places/import/preview") { Content = Upload("note.txt", "solo testo") };
        request.Headers.AcceptLanguage.ParseAdd("es");
        Assert.Contains("Formato no reconocido", await (await client.SendAsync(request)).Content.ReadAsStringAsync());

        var anonymous = await factory.CreateClient().PostAsync("/api/places/import/preview", Upload("Roma.csv", Csv));
        Assert.Equal(HttpStatusCode.Unauthorized, anonymous.StatusCode);
    }

    [Fact]
    public async Task Import_SavesTheChosenPlaces_WithCollectionTagsAndGroups()
    {
        var client = await factory.CreateUserClientAsync();
        object Entry(string name, double lat, double lon, string? group = null) =>
            new { name, latitude = lat, longitude = lon, notes = "Dal file", group, category = "Restaurant" };

        var response = await client.PostAsJsonAsync("/api/places/import", new
        {
            places = new[] { Entry("Tasca Inventata", 38.7110, -9.1427, "Ristoranti"), Entry("Pastelaria Finta", 38.6975, -9.2063, "Ristoranti") },
            newCollectionName = "Lisbona",
            tags = new[] { "Lisbona 2027" },
        }, ApiJson.Options);
        Assert.True(response.IsSuccessStatusCode, await response.Content.ReadAsStringAsync());
        var result = (await response.Content.ReadFromJsonAsync<PlaceImportResult>(ApiJson.Options))!;
        Assert.Equal(2, result.Imported);

        var places = (await client.GetFromJsonAsync<List<PlaceDto>>($"/api/places?collectionId={result.CollectionId}", ApiJson.Options))!;
        Assert.Equal(["Pastelaria Finta", "Tasca Inventata"], places.Select(p => p.Name));
        Assert.All(places, p =>
        {
            Assert.Equal(["lisbona 2027", "ristoranti"], p.Tags);
            Assert.Equal("Dal file", p.Notes);
            Assert.Equal(PlaceCategory.Restaurant, p.Category);
        });

        // Lo stesso nome di collezione riusa quella che c'è già.
        var again = await client.PostAsJsonAsync("/api/places/import", new { places = new[] { Entry("Miradouro Finto", 38.7139, -9.1334) }, newCollectionName = "lisbona" });
        Assert.Equal(result.CollectionId, (await again.Content.ReadFromJsonAsync<PlaceImportResult>(ApiJson.Options))!.CollectionId);
        var collections = (await client.GetFromJsonAsync<List<CollectionDto>>("/api/collections", ApiJson.Options))!;
        Assert.Equal(3, Assert.Single(collections).PlaceCount);
    }

    [Fact]
    public async Task Import_IsValidated()
    {
        var client = await factory.CreateUserClientAsync();
        var other = await factory.CreateUserClientAsync();
        var collection = await (await other.PostAsJsonAsync("/api/collections", new { name = "Non mia" })).Content.ReadFromJsonAsync<CollectionDto>(ApiJson.Options);
        var place = new { name = "Luogo", latitude = 45.0, longitude = 7.0 };

        async Task<string> Bad(object body)
        {
            var response = await client.PostAsJsonAsync("/api/places/import", body);
            Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
            return await response.Content.ReadAsStringAsync();
        }

        Assert.Contains("Scegli i luoghi da importare", await Bad(new { places = Array.Empty<object>() }));
        Assert.Contains("posizione valida", await Bad(new { places = new[] { new { name = "Senza posizione", latitude = (double?)null, longitude = (double?)null } } }));
        Assert.Contains("non entrambi", await Bad(new { places = new[] { place }, collectionId = collection!.Id, newCollectionName = "Nuova" }));
        Assert.Contains("collezioni non esistono", await Bad(new { places = new[] { place }, collectionId = collection.Id }));
    }
}
