using System.IO.Compression;
using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Exports;
using TravelPlanner.Application.Photos;
using TravelPlanner.Application.Trips;
using TravelPlanner.Application.Users;
using TravelPlanner.Domain.Trips;
using TravelPlanner.Domain.Users;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Auth;

/// <summary>Esporta i miei dati ed elimina l'account (M42).</summary>
public class AccountTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static async Task<T> Read<T>(HttpResponseMessage response)
    {
        Assert.True(response.IsSuccessStatusCode, $"{(int)response.StatusCode}: {await response.Content.ReadAsStringAsync()}");
        return (await response.Content.ReadFromJsonAsync<T>(ApiJson.Options))!;
    }

    private static readonly byte[] Pdf = Encoding.ASCII.GetBytes("%PDF-1.4\n% biglietto di prova\n");

    private static MultipartFormDataContent Upload(string fileName, byte[] content)
    {
        var form = new MultipartFormDataContent();
        var file = new ByteArrayContent(content);
        file.Headers.ContentType = new MediaTypeHeaderValue("application/octet-stream");
        form.Add(file, "file", fileName);
        return form;
    }

    /// <summary>Persona entrata con Authelia (anche in Immich, con la stessa email).</summary>
    private async Task<(HttpClient Client, Guid Id, OidcUser Identity)> PersonAsync(string name)
    {
        var id = Guid.NewGuid().ToString("N");
        var identity = new OidcUser(id, $"{name.ToLowerInvariant()}-{id}@example.com", name, "travel-planner");
        var session = await factory.OidcSignInAsync(identity);
        lock (factory.Photos.Users)
            factory.Photos.Users.Add(identity.Email!);
        return (factory.CreateAuthenticatedClient(session.AccessToken), session.User.Id, identity);
    }

    private static async Task<TripDto> TripAsync(HttpClient owner, string name) =>
        await Read<TripDto>(await owner.PostAsJsonAsync("/api/trips", new { name, startDate = "2027-05-01", endDate = "2027-05-02" }));

    private static async Task<TripDto> AddAsync(HttpClient owner, TripDto trip, string email, string role) =>
        await Read<TripDto>(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email, role }));

    private async Task<string> EmailAsync(Guid userId)
    {
        using var scope = factory.Services.CreateScope();
        return await scope.ServiceProvider.GetRequiredService<IAppDbContext>().Users.Where(u => u.Id == userId).Select(u => u.Email).SingleAsync();
    }

    [Fact]
    public async Task Export_IsAZipWithReadableJsonAndOwnFiles_WithoutPhotos()
    {
        var (anna, annaId, _) = await PersonAsync("Anna");
        var (bea, beaId, _) = await PersonAsync("Bea");
        await Read<JsonElement>(await anna.PostAsJsonAsync("/api/places", new { name = "Caffè Al Bicerin", latitude = 45.0767, longitude = 7.6825 }));
        await Read<JsonElement>(await anna.PostAsJsonAsync("/api/checklist-templates", new { name = "Weekend", items = new[] { new { kind = "Packing", text = "Ombrello" } } }));
        var trip = await TripAsync(anna, "Torino d'inverno");
        trip = await AddAsync(anna, trip, await EmailAsync(beaId), "Editor");
        await Read<TripDto>(await anna.PostAsync($"/api/trips/{trip.Id}/attachments", Upload("Biglietto Mole.pdf", Pdf)));
        // Il documento di Bea non è un file di Anna.
        await Read<TripDto>(await bea.PostAsync($"/api/trips/{trip.Id}/attachments", Upload("Prenotazione Bea.pdf", Pdf)));
        var photo = $"IMG_{Guid.NewGuid():N}.jpg";
        await Read<TripPhotosDto>(await anna.PostAsync($"/api/trips/{trip.Id}/photos", Upload(photo, Encoding.UTF8.GetBytes("foto"))));

        var link = await Read<ExportLinkDto>(await anna.PostAsync("/api/me/export/link", null));
        var response = await factory.CreateClient().GetAsync(link.Url);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Equal("application/zip", response.Content.Headers.ContentType!.MediaType);
        Assert.Matches(@"^travel-planner-anna-\d{4}-\d{2}-\d{2}\.zip$", response.Content.Headers.ContentDisposition!.FileNameStar);

        using var zip = new ZipArchive(new MemoryStream(await response.Content.ReadAsByteArrayAsync()));
        var names = zip.Entries.Select(e => e.FullName).ToList();
        string Text(string name) => new StreamReader(zip.GetEntry(name)!.Open()).ReadToEnd();
        var folder = TripFolders.FolderName(await NumberAsync(trip.Id), trip.Name);

        Assert.Contains("LEGGIMI.txt", names);
        Assert.Contains("\"displayName\": \"Anna\"", Text("account.json"));
        Assert.Contains("Caffè Al Bicerin", Text("places.json"));
        Assert.Contains("Ombrello", Text("checklist-templates.json"));
        Assert.Contains("notifications.json", names);
        Assert.Contains("Torino d'inverno", Text($"{folder}/trip.json"));
        Assert.Single(names, n => n.StartsWith($"{folder}/Documents/Biglietto Mole (", StringComparison.Ordinal));
        Assert.DoesNotContain(names, n => n.Contains("Prenotazione Bea", StringComparison.Ordinal));
        // Le foto restano in Immich.
        Assert.DoesNotContain(names, n => n.Contains(photo, StringComparison.Ordinal));
        Assert.Contains("restano negli album di Immich", Text("LEGGIMI.txt"));
    }

    [Fact]
    public async Task ExportLink_CannotBeAltered_AndExpiresSoon()
    {
        var (anna, annaId, _) = await PersonAsync("Anna");
        var link = await Read<ExportLinkDto>(await anna.PostAsync("/api/me/export/link", null));
        var anonymous = factory.CreateClient();

        Assert.Equal(HttpStatusCode.NotFound, (await anonymous.GetAsync(link.Url.Replace(annaId.ToString(), Guid.NewGuid().ToString()))).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await anonymous.GetAsync(link.Url + "x")).StatusCode);
        // Scadenza allungata a mano: la firma non corrisponde più (l'orologio finto non si sposta: è di tutta la classe).
        var later = link.ExpiresAt.AddDays(1).ToUnixTimeSeconds();
        Assert.Equal(HttpStatusCode.NotFound, (await anonymous.GetAsync(Regex.Replace(link.Url, @"expires=\d+", $"expires={later}"))).StatusCode);
        Assert.InRange(link.ExpiresAt - factory.Clock.GetUtcNow(), TimeSpan.FromMinutes(29), AccountExportService.LinkLifetime);
    }

    [Fact]
    public async Task Preview_ListsTripsToDeleteHandOverAndLeave_WithOpenBalances()
    {
        var (anna, annaId, _) = await PersonAsync("Anna");
        var (bea, beaId, _) = await PersonAsync("Bea");
        var (carlo, carloId, _) = await PersonAsync("Carlo");
        var alone = await TripAsync(anna, "Da sola");
        var shared = await TripAsync(anna, "Lisbona");
        await AddAsync(anna, shared, await EmailAsync(carloId), "Viewer");
        shared = await AddAsync(anna, shared, await EmailAsync(beaId), "Editor");
        var beas = await TripAsync(bea, "Il viaggio di Bea");
        await AddAsync(bea, beas, await EmailAsync(annaId), "Viewer");
        await Read<TripDto>(await anna.PostAsJsonAsync($"/api/trips/{shared.Id}/expenses",
            new { description = "Cena", category = "Food", amount = 30m, paidByUserId = annaId, splitBetween = new[] { annaId, beaId } }));

        var preview = await Read<AccountDeletionPreviewDto>(await anna.GetAsync("/api/me/deletion"));

        Assert.Equal("Anna", preview.DisplayName);
        Assert.Equal([alone.Id], preview.TripsToDelete.Select(t => t.Id));
        var handOver = Assert.Single(preview.TripsToHandOver);
        Assert.Equal(shared.Id, handOver.Id);
        // Prima chi modifica, poi chi guarda.
        Assert.Equal(beaId, handOver.SuggestedOwnerId);
        Assert.Equal([beaId, carloId], handOver.Candidates.Select(c => c.UserId));
        Assert.Equal([beas.Id], preview.TripsToLeave.Select(t => t.Id));
        var balance = Assert.Single(preview.OpenBalances);
        Assert.Equal((shared.Id, 15m, "EUR"), (balance.TripId, balance.Balance, balance.Currency));
        Assert.Equal("https://utenti.test", preview.ManageUrl);
    }

    [Fact]
    public async Task Delete_KeepsSharedDataAnonymous_AndANewLoginStartsEmpty()
    {
        var (anna, annaId, annaIdentity) = await PersonAsync("Anna");
        var (bea, beaId, _) = await PersonAsync("Bea");
        var alone = await TripAsync(anna, "Da sola");
        var shared = await TripAsync(anna, "Lisbona");
        shared = await AddAsync(anna, shared, await EmailAsync(beaId), "Editor");
        await Read<JsonElement>(await anna.PostAsJsonAsync("/api/places", new { name = "Pastéis de Belém", latitude = 38.6975, longitude = -9.2032 }));
        await Read<TripDto>(await anna.PostAsJsonAsync($"/api/trips/{shared.Id}/expenses",
            new { description = "Tram 28", category = "Transport", amount = 12m, paidByUserId = annaId, splitBetween = new[] { annaId, beaId } }));
        await Read<TripDto>(await anna.PostAsJsonAsync($"/api/trips/{shared.Id}/diary", new { dayId = shared.Days[0].Id, text = "Il mio diario" }));
        var photo = $"IMG_{Guid.NewGuid():N}.jpg";
        await Read<TripPhotosDto>(await anna.PostAsync($"/api/trips/{shared.Id}/photos", Upload(photo, Encoding.UTF8.GetBytes("foto"))));
        await Read<JsonElement>(await anna.PutAsJsonAsync("/api/me/home", new { name = "Casa di Anna", latitude = 38.71, longitude = -9.14 }));
        await Read<JsonElement>(await anna.PutAsJsonAsync("/api/me/documents", new object[] { new { kind = "Passport", country = "IT", expiresOn = "2031-01-01" } }));
        var withJourney = await Read<TripDto>(await anna.PostAsJsonAsync($"/api/trips/{shared.Id}/journeys", new
        {
            id = Guid.NewGuid(), date = shared.StartDate,
            legs = new[] { new { kind = "Taxi", from = new { name = "Alfama", latitude = 38.711, longitude = -9.130 }, to = new { name = "Belém", latitude = 38.697, longitude = -9.206 } } },
        }));
        var taxi = withJourney.Journeys.Single();
        await Read<TripDto>(await anna.PutAsJsonAsync($"/api/trips/{shared.Id}/journeys/{taxi.Id}/legs/{taxi.Legs.Single().Id}/progress", new { done = true }));

        var wrong = await anna.PostAsJsonAsync("/api/me/delete", new { confirmation = "Bea" });
        Assert.Equal(HttpStatusCode.BadRequest, wrong.StatusCode);
        Assert.Contains("Scrivi il nome dell'account", await wrong.Content.ReadAsStringAsync());

        var deleted = await anna.PostAsJsonAsync("/api/me/delete", new { confirmation = " anna " });
        Assert.Equal(HttpStatusCode.NoContent, deleted.StatusCode);

        // Il viaggio solo suo non c'è più; quello condiviso passa a Bea, con la spesa firmata "Account eliminato".
        Assert.Equal(HttpStatusCode.NotFound, (await bea.GetAsync($"/api/trips/{alone.Id}")).StatusCode);
        shared = await Read<TripDto>(await bea.GetAsync($"/api/trips/{shared.Id}"));
        Assert.Equal((beaId, TripRole.Owner), (shared.Members.Single().UserId, shared.Members.Single().Role));
        var payer = shared.Expenses.Single().PaidBy;
        Assert.Equal((annaId, "Account eliminato", false, true), (payer.UserId, payer.DisplayName, payer.IsMember, payer.Deleted));
        Assert.Empty(shared.Diary);

        // La foto resta nell'album, senza chi l'ha caricata.
        var photos = await Read<TripPhotosDto>(await bea.GetAsync($"/api/trips/{shared.Id}/photos"));
        Assert.Null(Assert.Single(photos.Photos).UploadedByUserId);

        // L'access token non vale più, e nemmeno le sessioni.
        Assert.Equal(HttpStatusCode.Unauthorized, (await anna.GetAsync("/api/me")).StatusCode);
        using (var scope = factory.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<IAppDbContext>();
            var tombstone = await db.Users.AsNoTracking().SingleAsync(u => u.Id == annaId);
            Assert.Equal((User.DeletedName, false, null), (tombstone.DisplayName, tombstone.IsActive, tombstone.ExternalSubject));
            Assert.DoesNotContain("anna", tombstone.Email, StringComparison.OrdinalIgnoreCase);
            Assert.NotNull(tombstone.DeletedAt);
            // Anche la Casa se ne va.
            Assert.Null(tombstone.Home);
            Assert.False(await db.Places.AnyAsync(p => p.OwnerId == annaId));
            Assert.False(await db.RefreshTokens.AnyAsync(t => t.UserId == annaId));
            // Documenti per viaggiare e passi fatti in Oggi.
            Assert.False(await db.TravelDocuments.AnyAsync(d => d.UserId == annaId));
            Assert.False(await db.JourneyLegProgress.AnyAsync(p => p.UserId == annaId));
        }

        // Ancora nel gruppo di lldap: un nuovo accesso crea un account nuovo e vuoto.
        var again = await factory.OidcSignInAsync(annaIdentity);
        Assert.NotEqual(annaId, again.User.Id);
        Assert.Equal("Anna", again.User.DisplayName);
        var fresh = factory.CreateAuthenticatedClient(again.AccessToken);
        Assert.Empty((await fresh.GetFromJsonAsync<List<JsonElement>>("/api/trips"))!);
    }

    [Fact]
    public async Task Delete_WithPhotos_NeedsImmich_AndMovesThemToTheTrash()
    {
        var (anna, annaId, _) = await PersonAsync("Anna");
        var (bea, beaId, _) = await PersonAsync("Bea");
        var shared = await TripAsync(bea, "Porto");
        shared = await AddAsync(bea, shared, await EmailAsync(annaId), "Editor");
        var photo = $"IMG_{Guid.NewGuid():N}.jpg";
        await Read<TripPhotosDto>(await anna.PostAsync($"/api/trips/{shared.Id}/photos", Upload(photo, Encoding.UTF8.GetBytes("foto"))));
        var assetId = (await Read<TripPhotosDto>(await bea.GetAsync($"/api/trips/{shared.Id}/photos"))).Photos.Single().Id;

        Assert.Equal(1, (await Read<AccountDeletionPreviewDto>(await anna.GetAsync("/api/me/deletion"))).SharedPhotos);
        factory.Photos.Fail = true;
        try
        {
            var unavailable = await anna.PostAsJsonAsync("/api/me/delete", new { confirmation = "Anna", deletePhotos = true });
            Assert.Equal(HttpStatusCode.ServiceUnavailable, unavailable.StatusCode);
        }
        finally
        {
            factory.Photos.Fail = false;
        }
        // Non è cambiato niente.
        Assert.Equal(2, (await Read<TripDto>(await bea.GetAsync($"/api/trips/{shared.Id}"))).Members.Count);

        Assert.Equal(HttpStatusCode.NoContent, (await anna.PostAsJsonAsync("/api/me/delete", new { confirmation = "Anna", deletePhotos = true })).StatusCode);
        Assert.Contains(assetId, factory.Photos.Trashed);
        Assert.Empty((await Read<TripPhotosDto>(await bea.GetAsync($"/api/trips/{shared.Id}/photos"))).Photos);
    }

    [Fact]
    public async Task Admin_DeletesOthers_WithTheChosenNewOwner_ButNotThemselves()
    {
        var admin = await factory.LoginAsync(factory.CreateClient(), await factory.RegisterUserAsync(role: UserRole.Admin));
        var adminClient = factory.CreateAuthenticatedClient(admin.AccessToken);
        var (anna, annaId, _) = await PersonAsync("Anna");
        var (bea, beaId, _) = await PersonAsync("Bea");
        var (carlo, carloId, _) = await PersonAsync("Carlo");
        var shared = await TripAsync(anna, "Madrid");
        await AddAsync(anna, shared, await EmailAsync(beaId), "Editor");
        await AddAsync(anna, shared, await EmailAsync(carloId), "Viewer");

        Assert.Equal(HttpStatusCode.Forbidden, (await bea.PostAsJsonAsync($"/api/admin/users/{annaId}/delete", new { confirmation = "Anna" })).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict,
            (await adminClient.PostAsJsonAsync($"/api/admin/users/{admin.User.Id}/delete", new { confirmation = admin.User.DisplayName })).StatusCode);
        var preview = await Read<AccountDeletionPreviewDto>(await adminClient.GetAsync($"/api/admin/users/{annaId}/deletion"));
        Assert.Equal(beaId, Assert.Single(preview.TripsToHandOver).SuggestedOwnerId);

        // Un nuovo proprietario che non partecipa non va bene.
        Assert.Equal(HttpStatusCode.BadRequest, (await adminClient.PostAsJsonAsync($"/api/admin/users/{annaId}/delete",
            new { confirmation = "Anna", newOwners = new Dictionary<Guid, Guid> { [shared.Id] = admin.User.Id } })).StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, (await adminClient.PostAsJsonAsync($"/api/admin/users/{annaId}/delete",
            new { confirmation = "Anna", newOwners = new Dictionary<Guid, Guid> { [shared.Id] = carloId } })).StatusCode);

        var trip = await Read<TripDto>(await carlo.GetAsync($"/api/trips/{shared.Id}"));
        Assert.Equal(TripRole.Owner, trip.Members.Single(m => m.UserId == carloId).Role);
        Assert.Equal(TripRole.Editor, trip.Members.Single(m => m.UserId == beaId).Role);
        var list = await adminClient.GetFromJsonAsync<AdminUserListDto>("/api/admin/users");
        Assert.DoesNotContain(list!.Users, u => u.Id == annaId);
    }

    [Fact]
    public async Task DeletingABlockedAccount_KeepsTheBlock()
    {
        var admin = await factory.LoginAsync(factory.CreateClient(), await factory.RegisterUserAsync(role: UserRole.Admin));
        var adminClient = factory.CreateAuthenticatedClient(admin.AccessToken);
        var (_, annaId, annaIdentity) = await PersonAsync("Anna");

        Assert.False((await Read<AccountDeletionPreviewDto>(await adminClient.GetAsync($"/api/admin/users/{annaId}/deletion"))).Blocked);
        (await adminClient.PatchAsJsonAsync($"/api/admin/users/{annaId}", new { isActive = false })).EnsureSuccessStatusCode();
        Assert.True((await Read<AccountDeletionPreviewDto>(await adminClient.GetAsync($"/api/admin/users/{annaId}/deletion"))).Blocked);
        Assert.Equal(HttpStatusCode.NoContent,
            (await adminClient.PostAsJsonAsync($"/api/admin/users/{annaId}/delete", new { confirmation = "Anna" })).StatusCode);

        // Ancora nel gruppo di lldap, ma bloccata: niente account nuovo, e quello eliminato resta anonimo.
        Assert.Equal("disabled", ApiFactory.QueryValue(await factory.OidcLoginAsync(annaIdentity), "login_error"));
        using var scope = factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<IAppDbContext>();
        Assert.False(await db.Users.AnyAsync(u => u.Email == annaIdentity.Email));
        var tombstone = await db.Users.AsNoTracking().SingleAsync(u => u.Id == annaId);
        Assert.Equal((User.DeletedName, false), (tombstone.DisplayName, tombstone.IsActive));
    }

    private async Task<int> NumberAsync(Guid tripId)
    {
        using var scope = factory.Services.CreateScope();
        return await scope.ServiceProvider.GetRequiredService<IAppDbContext>().Trips.Where(t => t.Id == tripId).Select(t => t.Number).SingleAsync();
    }
}
