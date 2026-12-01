using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text;
using System.Text.RegularExpressions;
using Microsoft.AspNetCore.Http;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using TravelPlanner.Application.Memories;
using TravelPlanner.Application.Photos;
using TravelPlanner.Application.Trips;
using TravelPlanner.Infrastructure.Persistence;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Trips;

public partial class MemoryTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static async Task<T> Read<T>(HttpResponseMessage response)
    {
        Assert.True(response.IsSuccessStatusCode, await response.Content.ReadAsStringAsync());
        return (await response.Content.ReadFromJsonAsync<T>(ApiJson.Options))!;
    }

    /// <summary>
    /// Torino in due giorni: due tappe (una con note private), un albergo con indirizzo, una spesa e un rimborso,
    /// un'amica in sola lettura e una foto scattata alla Mole.
    /// </summary>
    private async Task<(HttpClient Owner, HttpClient Friend, string OwnerEmail, string FriendEmail, TripDto Trip)> TripAsync()
    {
        var (owner, ownerUser) = await factory.CreateUserAsync();
        var (friend, friendUser) = await factory.CreateUserAsync();
        var trip = await Read<TripDto>(await owner.PostAsJsonAsync("/api/trips",
            new { name = "Torino in due", description = "Il nostro weekend segreto", startDate = "2027-03-05", endDate = "2027-03-06" }));
        var day = trip.Days[0].Id;
        await Read<TripDto>(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/lodgings",
            new { name = "Hotel Porta Nuova", latitude = 45.0625, longitude = 7.6781, address = "Via Nizza 7, Torino", checkIn = "2027-03-05", nights = 1 }));
        await Read<TripDto>(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{day}/stops",
            new { name = "Mole Antonelliana", latitude = 45.0690, longitude = 7.6933, address = "Via Montebello 20", notes = "Prenotazione ABC123" }));
        await Read<TripDto>(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{day}/stops", new { name = "Museo Egizio", latitude = 45.0684, longitude = 7.6844 }));
        trip = await Read<TripDto>(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = friendUser.Email, role = "Viewer" }));
        await Read<TripDto>(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses",
            new { description = "Cena da Tre Galline", category = "Food", amount = 84.5m, paidByUserId = ownerUser.Id }));
        trip = await Read<TripDto>(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses",
            new { description = "Rimborso cena", category = "Settlement", amount = 30m, paidByUserId = friendUser.Id, splitBetween = new[] { ownerUser.Id } }));

        var photo = $"IMG_{Guid.NewGuid():N}.jpg";
        factory.Photos.Metadata[photo] = (new DateTime(2027, 3, 5, 11, 0, 0), 45.0691, 7.6932);
        var form = new MultipartFormDataContent();
        var file = new ByteArrayContent(Encoding.UTF8.GetBytes("foto"));
        file.Headers.ContentType = new MediaTypeHeaderValue("application/octet-stream");
        form.Add(file, "file", photo);
        await Read<TripPhotosDto>(await owner.PostAsync($"/api/trips/{trip.Id}/photos", form));
        return (owner, friend, ownerUser.Email, friendUser.Email, trip);
    }

    private static Task<HttpResponseMessage> SaveAsync(HttpClient client, Guid tripId, object input) =>
        client.PutAsJsonAsync($"/api/trips/{tripId}/memory", input);

    private async Task<(HttpStatusCode Status, string Html, HttpResponseMessage Response)> OpenAsync(string url, string? language = null)
    {
        var request = new HttpRequestMessage(HttpMethod.Get, url);
        if (language is not null)
            request.Headers.AcceptLanguage.ParseAdd(language);
        var response = await factory.CreateClient().SendAsync(request);
        return (response.StatusCode, WebUtility.HtmlDecode(await response.Content.ReadAsStringAsync()), response);
    }

    [Fact]
    public async Task Page_ShowsTheTripWithoutPrivateData()
    {
        var (owner, _, ownerEmail, friendEmail, trip) = await TripAsync();
        var settings = await Read<MemorySettingsDto>(await owner.GetAsync($"/api/trips/{trip.Id}/memory"));
        Assert.Null(settings.Link);
        Assert.True(settings.PhotosAvailable);

        settings = await Read<MemorySettingsDto>(await SaveAsync(owner, trip.Id, new { days = 30, language = "it", includeExpenses = true }));
        var link = settings.Link!;
        Assert.Matches("^/r/[0-9a-f]{32}$", link.Url);
        Assert.Equal(factory.Clock.GetUtcNow().AddDays(30), link.ExpiresAt);
        Assert.True(link.IncludeMap && link.IncludePhotos && link.IncludeParticipants && link.IncludeExpenses);
        Assert.False(link.IncludeNotes);

        var (status, html, response) = await OpenAsync(link.Url);
        Assert.Equal(HttpStatusCode.OK, status);
        Assert.Equal("text/html", response.Content.Headers.ContentType!.MediaType);
        Assert.Contains("noindex", response.Headers.GetValues("X-Robots-Tag").Single());
        Assert.Contains("no-store", response.Headers.CacheControl!.ToString());
        Assert.Contains("<meta name=\"robots\" content=\"noindex, nofollow\">", html);
        Assert.Contains("<html lang=\"it\">", html);
        Assert.Contains("Torino in due", html);
        Assert.Contains("Mole Antonelliana", html);
        Assert.Contains("Museo Egizio", html);
        Assert.Contains("id=\"map\"", html);
        // M34: segue il tema chiaro o scuro del dispositivo.
        Assert.Contains("<meta name=\"color-scheme\" content=\"light dark\">", html);
        Assert.Contains("@media (prefers-color-scheme: dark)", html);
        // Spese: il totale senza il rimborso, mai i conti tra le persone.
        Assert.Contains("84,50 €", html);
        Assert.DoesNotContain("30,00", html);
        Assert.DoesNotContain("Rimborso", html);
        // Niente email, note, descrizione privata né indirizzo dell'albergo.
        Assert.DoesNotContain(ownerEmail, html);
        Assert.DoesNotContain(friendEmail, html);
        Assert.DoesNotContain("ABC123", html);
        Assert.DoesNotContain("weekend segreto", html);
        Assert.DoesNotContain("Via Nizza", html);

        // La foto passa da un link firmato dell'API, che si apre senza token; mai da Immich.
        var thumbnail = PhotoLink().Match(html);
        Assert.True(thumbnail.Success, html);
        Assert.DoesNotContain("foto.example", html);
        var image = await factory.CreateClient().GetAsync(thumbnail.Value);
        Assert.Equal(HttpStatusCode.OK, image.StatusCode);

        // Il link si rilegge uguale.
        Assert.Equal(link.Url, (await Read<MemorySettingsDto>(await owner.GetAsync($"/api/trips/{trip.Id}/memory"))).Link!.Url);
    }

    [Fact]
    public async Task Options_NotesLanguageAndSections()
    {
        var (owner, _, _, _, trip) = await TripAsync();
        var link = (await Read<MemorySettingsDto>(await SaveAsync(owner, trip.Id,
            new { days = 7, language = "es", includeNotes = true, includeMap = false, includePhotos = false, includeParticipants = false }))).Link!;

        var (_, html, _) = await OpenAsync(link.Url);
        Assert.Contains("<html lang=\"es\">", html);
        Assert.Contains("Itinerario", html);
        Assert.Contains("ABC123", html);
        Assert.Contains("weekend segreto", html);
        Assert.DoesNotContain("id=\"map\"", html);
        Assert.DoesNotContain("/api/photos/", html);
        Assert.DoesNotContain("Gasto total", html);

        // Chi guarda può cambiare lingua.
        (_, html, _) = await OpenAsync(link.Url + "?lang=en");
        Assert.Contains("<html lang=\"en\">", html);
        Assert.Contains("Itinerary", html);

        // Modificare le opzioni non cambia il link.
        var again = (await Read<MemorySettingsDto>(await SaveAsync(owner, trip.Id, new { includeNotes = false }))).Link!;
        Assert.Equal(link.Url, again.Url);
        Assert.Equal("es", again.Language);
        (_, html, _) = await OpenAsync(link.Url);
        Assert.DoesNotContain("ABC123", html);
    }

    [Fact]
    public async Task Regenerate_Revoke_AndExpire()
    {
        var (owner, _, _, _, trip) = await TripAsync();
        var first = (await Read<MemorySettingsDto>(await SaveAsync(owner, trip.Id, new { days = 30 }))).Link!;
        var second = (await Read<MemorySettingsDto>(await SaveAsync(owner, trip.Id, new { regenerate = true }))).Link!;
        Assert.NotEqual(first.Url, second.Url);
        Assert.Equal(HttpStatusCode.NotFound, (await OpenAsync(first.Url)).Status);
        Assert.Equal(HttpStatusCode.OK, (await OpenAsync(second.Url)).Status);

        // Scaduto: pagina di cortesia con 410.
        using (var scope = factory.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
            await db.TripMemories.Where(m => m.TripId == trip.Id).ExecuteUpdateAsync(s => s.SetProperty(m => m.ExpiresAt, DateTimeOffset.UtcNow.AddDays(-400)));
        }
        var (status, html, _) = await OpenAsync(second.Url);
        Assert.Equal(HttpStatusCode.Gone, status);
        Assert.Contains("Il link è scaduto", html);
        Assert.DoesNotContain("Mole Antonelliana", html);

        // Ritirato: non esiste più.
        var removed = await Read<MemorySettingsDto>(await owner.DeleteAsync($"/api/trips/{trip.Id}/memory"));
        Assert.Null(removed.Link);
        (status, html, _) = await OpenAsync(second.Url, "en");
        Assert.Equal(HttpStatusCode.NotFound, status);
        Assert.Contains("Page not found", html);
    }

    [Fact]
    public async Task OnlyEditors_ManageTheLink()
    {
        var (owner, friend, _, _, trip) = await TripAsync();
        Assert.Equal(HttpStatusCode.Forbidden, (await friend.GetAsync($"/api/trips/{trip.Id}/memory")).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await SaveAsync(friend, trip.Id, new { days = 7 })).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await friend.DeleteAsync($"/api/trips/{trip.Id}/memory")).StatusCode);
        var stranger = await factory.CreateUserClientAsync();
        Assert.Equal(HttpStatusCode.NotFound, (await stranger.GetAsync($"/api/trips/{trip.Id}/memory")).StatusCode);

        owner.DefaultRequestHeaders.AcceptLanguage.ParseAdd("es");
        var invalid = await SaveAsync(owner, trip.Id, new { days = 10, language = "fr" });
        Assert.Equal(HttpStatusCode.BadRequest, invalid.StatusCode);
        var problem = await invalid.Content.ReadFromJsonAsync<HttpValidationProblemDetails>();
        Assert.Equal(["Elige cuántos días vale el enlace: 7, 30, 365."], problem!.Errors["days"]);
        Assert.Contains("language", problem.Errors.Keys);

        // Token malformati o inventati: stessa pagina di cortesia.
        Assert.Equal(HttpStatusCode.NotFound, (await OpenAsync("/r/non-esiste")).Status);
        Assert.Equal(HttpStatusCode.NotFound, (await OpenAsync($"/r/{new string('a', 32)}")).Status);
    }

    [GeneratedRegex("/api/photos/[^\"]+/thumbnail\\?[^\"]+")]
    private static partial Regex PhotoLink();
}
