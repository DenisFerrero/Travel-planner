using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging.Abstractions;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Auth;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Exports;
using TravelPlanner.Application.Photos;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Users;
using TravelPlanner.Infrastructure.Photos;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Trips;

/// <summary>Documenti, esportazioni e foto: chi li apre, che cosa sovrascrivono e che cosa eliminano.</summary>
public class FileSafetyTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static async Task<T> Read<T>(HttpResponseMessage response)
    {
        Assert.True(response.IsSuccessStatusCode, $"{(int)response.StatusCode} {await response.Content.ReadAsStringAsync()}");
        return (await response.Content.ReadFromJsonAsync<T>(ApiJson.Options))!;
    }

    private static MultipartFormDataContent Upload(string fileName, string content = "%PDF-1.4", Guid? id = null, Guid? expense = null)
    {
        var file = new ByteArrayContent(Encoding.UTF8.GetBytes(content));
        file.Headers.ContentType = new MediaTypeHeaderValue("application/octet-stream");
        var form = new MultipartFormDataContent { { file, "file", fileName } };
        if (id is { } value)
            form.Add(new StringContent(value.ToString()), "attachmentId");
        if (expense is { } e)
            form.Add(new StringContent(e.ToString()), "expenseId");
        return form;
    }

    private static async Task<TripDto> TripAsync(HttpClient client, string name = "Torino") =>
        await Read<TripDto>(await client.PostAsJsonAsync("/api/trips", new { name, startDate = "2027-03-05", endDate = "2027-03-06" }));

    private async Task BlockAsync(Guid userId, bool active)
    {
        var admin = await factory.LoginAsync(factory.CreateClient(), await factory.RegisterUserAsync(role: UserRole.Admin));
        var response = await factory.CreateAuthenticatedClient(admin.AccessToken).PatchAsJsonAsync($"/api/admin/users/{userId}", new { isActive = active });
        Assert.True(response.IsSuccessStatusCode);
    }

    private async Task SyncAsync(Guid tripId)
    {
        using var scope = factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<IAppDbContext>();
        await db.TripPhotos.Where(p => p.TripId == tripId).ExecuteUpdateAsync(s => s.SetProperty(p => p.WrittenAt, (DateTimeOffset?)null));
        await scope.ServiceProvider.GetRequiredService<PhotoService>().SyncAsync(tripId);
    }

    [Theory]
    [InlineData("resta")]
    [InlineData("esce")]
    [InlineData("bloccato")]
    public async Task SignedLinks_StopWorking_AsSoonAsTheAccessEnds(string how)
    {
        // R1-01: i link di documenti ed esportazioni restavano validi 10 minuti, quelli delle foto uno.
        var (owner, _) = await factory.CreateUserAsync();
        var (friend, friendUser) = await factory.CreateUserAsync();
        var trip = await TripAsync(owner);
        await Read<TripDto>(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = friendUser.Email, role = "Viewer" }));
        trip = await Read<TripDto>(await owner.PostAsync($"/api/trips/{trip.Id}/attachments", Upload("biglietto.pdf")));
        await Read<TripPhotosDto>(await owner.PostAsync($"/api/trips/{trip.Id}/photos", Upload($"{Guid.NewGuid():N}.jpg")));
        string[] urls =
        [
            (await Read<AttachmentLinkDto>(await friend.PostAsync($"/api/trips/{trip.Id}/attachments/{trip.Attachments[0].Id}/link", null))).Url,
            (await Read<ExportLinkDto>(await friend.PostAsync($"/api/trips/{trip.Id}/export/ics/link", null))).Url,
            (await Read<TripPhotosDto>(await friend.GetAsync($"/api/trips/{trip.Id}/photos"))).Photos.Single().ThumbnailUrl,
        ];
        var anonymous = factory.CreateClient();
        foreach (var url in urls)
        {
            Assert.Equal(HttpStatusCode.OK, (await anonymous.GetAsync(url)).StatusCode);
            // L'utente fa parte della firma.
            Assert.NotEqual(HttpStatusCode.OK, (await anonymous.GetAsync(url.Replace($"{friendUser.Id:N}", $"{Guid.NewGuid():N}"))).StatusCode);
        }

        if (how == "esce")
            Assert.True((await friend.DeleteAsync($"/api/trips/{trip.Id}/members/{friendUser.Id}")).IsSuccessStatusCode);
        else if (how == "bloccato")
            await BlockAsync(friendUser.Id, active: false);
        foreach (var url in urls)
            Assert.Equal(how == "resta", (await anonymous.GetAsync(url)).IsSuccessStatusCode);
    }

    [Fact]
    public async Task BlockedPerson_LeavesTheSharedAlbum_AndComesBackWhenUnblocked()
    {
        // R1-13
        var (owner, ownerUser) = await factory.CreateUserAsync();
        var (friend, friendUser) = await factory.CreateUserAsync();
        lock (factory.Photos.Users)
            factory.Photos.Users.UnionWith([ownerUser.Email, friendUser.Email]);
        var trip = await TripAsync(owner);
        await Read<TripDto>(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = friendUser.Email, role = "Viewer" }));
        var photos = await Read<TripPhotosDto>(await owner.PostAsync($"/api/trips/{trip.Id}/photos", Upload($"{Guid.NewGuid():N}.jpg")));
        var album = factory.Photos.Albums[photos.AlbumUrl!.Split('/')[^1]];
        Assert.Contains(friendUser.Email, album.SharedWith);

        await BlockAsync(friendUser.Id, active: false);
        await SyncAsync(trip.Id);
        Assert.DoesNotContain(friendUser.Email, album.SharedWith);
        await BlockAsync(friendUser.Id, active: true);
        await SyncAsync(trip.Id);
        Assert.Contains(friendUser.Email, album.SharedWith);
    }

    [Fact]
    public async Task SamePhotoInTwoTrips_KeepsTheFirstMetadata_AndSurvivesTheSecondUploader()
    {
        // R4-05: ricaricare una foto di altri ne cambiava descrizione e tag nel loro album. R4-14: eliminando l'account
        // con le foto, finiva nel cestino anche quella di altri.
        var (anna, _) = await factory.CreateUserAsync();
        var (bruno, brunoUser) = await factory.CreateUserAsync();
        var (carla, carlaUser) = await factory.CreateUserAsync();
        var first = await TripAsync(anna, "Viaggio di Anna");
        var second = await TripAsync(bruno, "Viaggio di Bruno");
        await Read<TripDto>(await bruno.PostAsJsonAsync($"/api/trips/{second.Id}/members", new { email = carlaUser.Email, role = "Owner" }));
        var id = (await Read<TripPhotosDto>(await anna.PostAsync($"/api/trips/{first.Id}/photos", Upload($"{Guid.NewGuid():N}.jpg")))).Photos.Single().Id;
        var asset = factory.Photos.Assets[id];
        var (description, tags) = (asset.Description, asset.Tags.ToList());

        factory.Photos.DuplicateOf = id;
        await Read<TripPhotosDto>(await bruno.PostAsync($"/api/trips/{second.Id}/photos", Upload($"{Guid.NewGuid():N}.jpg")));
        for (var i = 0; i < 3; i++)
            await SyncAsync(second.Id);
        Assert.Equal((description, string.Join('|', tags)), (asset.Description, string.Join('|', asset.Tags)));

        var deleted = await bruno.PostAsJsonAsync("/api/me/delete", new { confirmation = brunoUser.DisplayName, deletePhotos = true });
        Assert.True(deleted.IsSuccessStatusCode, await deleted.Content.ReadAsStringAsync());
        Assert.DoesNotContain(id, factory.Photos.Trashed);
        Assert.Single((await Read<TripPhotosDto>(await anna.GetAsync($"/api/trips/{first.Id}/photos"))).Photos);
        Assert.Empty((await Read<TripPhotosDto>(await carla.GetAsync($"/api/trips/{second.Id}/photos"))).Photos);
    }

    [Fact]
    public async Task Attachment_NeverTakesThePlaceOfAnother_NorLeavesFilesBehind()
    {
        // R4-07: con un id dalle stesse ultime 8 cifre e lo stesso nome un documento sostituiva l'altro.
        var (owner, _) = await factory.CreateUserAsync();
        var trip = await TripAsync(owner);
        var one = Guid.Parse($"{Guid.NewGuid().ToString("N")[..24]}0000c0de");
        var two = Guid.Parse($"{Guid.NewGuid().ToString("N")[..24]}0000c0de");
        await Read<TripDto>(await owner.PostAsync($"/api/trips/{trip.Id}/attachments", Upload("carta.pdf", "primo", one)));
        await Read<TripDto>(await owner.PostAsync($"/api/trips/{trip.Id}/attachments", Upload("carta.pdf", "secondo", two)));
        Assert.Equal("primo", await owner.GetStringAsync($"/api/trips/{trip.Id}/attachments/{one}/content"));
        Assert.Equal("secondo", await owner.GetStringAsync($"/api/trips/{trip.Id}/attachments/{two}/content"));

        // R4-16 e R4-19: un caricamento che fallisce, anche con l'id di uno riuscito, non lascia né toglie file.
        int Files() => Directory.EnumerateFiles(factory.StorageRoot, "*", SearchOption.AllDirectories).Count(f => f.Contains(trip.Name) || f.Contains(".incoming"));
        var before = Files();
        Assert.Equal(HttpStatusCode.BadRequest, (await owner.PostAsync($"/api/trips/{trip.Id}/attachments", Upload("altro.pdf", "terzo", expense: Guid.NewGuid()))).StatusCode);
        var again = await Task.WhenAll(Enumerable.Range(0, 4).Select(i =>
            owner.PostAsync($"/api/trips/{trip.Id}/attachments", Upload("carta.pdf", "ripetuto", one, expense: i % 2 == 0 ? Guid.NewGuid() : null))));
        Assert.All(again, r => Assert.True((int)r.StatusCode < 500));
        Assert.Equal(before, Files());
        Assert.Equal("primo", await owner.GetStringAsync($"/api/trips/{trip.Id}/attachments/{one}/content"));
    }

    [Fact]
    public async Task InvisibleCharacters_DoNotBreakTheTrip()
    {
        // R4-08: con un carattere di controllo nel nome GPX e foto davano 500. R4-17: con NUL non si salvava.
        var (owner, _) = await factory.CreateUserAsync();
        var trip = await TripAsync(owner, "Torino\u0001 \u0000d'inverno\uFFFE \uD83C\uDFD4");
        Assert.Equal("Torino d'inverno \uD83C\uDFD4", trip.Name);
        trip = await Read<TripDto>(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/stops",
            new { name = "Mole\u000B Antonelliana", latitude = 45.069, longitude = 7.6933, notes = "riga\n\u001Fdue" }));
        Assert.Equal(("Mole Antonelliana", "riga\ndue"), (trip.Days[0].Stops[0].Name, trip.Days[0].Stops[0].Notes));

        // Già nel database (es. da un file importato): si filtra anche scrivendo.
        using (var scope = factory.Services.CreateScope())
            await scope.ServiceProvider.GetRequiredService<IAppDbContext>().Trips.Where(t => t.Id == trip.Id)
                .ExecuteUpdateAsync(s => s.SetProperty(t => t.Name, "Torino\u0002"));
        var link = await Read<ExportLinkDto>(await owner.PostAsync($"/api/trips/{trip.Id}/export/gpx/link", null));
        Assert.Contains("<name>Torino</name>", await factory.CreateClient().GetStringAsync(link.Url));
        await Read<TripPhotosDto>(await owner.PostAsync($"/api/trips/{trip.Id}/photos", Upload($"{Guid.NewGuid():N}.jpg")));

        var broken = new StringContent("{\"name\":\"\\ud800\",\"startDate\":\"2027-03-05\",\"endDate\":\"2027-03-06\"}", Encoding.UTF8, "application/json");
        Assert.Equal(HttpStatusCode.BadRequest, (await owner.PostAsync("/api/trips", broken)).StatusCode);
        Assert.Equal("ab", Text.Clean(" a\uDC00b\uD800 "));
    }

    [Fact]
    public void BrokenMedia_HaveNoMetadata_AndNeverThrow()
    {
        // R4-04: un PNG o un video rovinato fermava l'invio di tutti i file del telefono.
        var reader = new MediaMetadataReader(NullLogger<MediaMetadataReader>.Instance);
        byte[] png = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
        byte[] mp4 = [0, 0, 0, 0x18, .. "ftypisom"u8, 0, 0, 2, 0, .. "isomiso2"u8, 0, 0, 0, 0x20, .. "moov"u8, 0xFF, 0xFF, 0xFF, 0xF0, .. "mvhd"u8];
        var random = new Random(7);
        foreach (var header in new[] { png, [.. png, 0x7F, 0xFF, 0xFF, 0xFF, .. "tEXt"u8], [.. png, 0xFF, 0xFF, 0xFF, 0xF0, .. "eXIf"u8], mp4 })
            for (var i = 0; i < 200; i++)
            {
                var tail = new byte[random.Next(0, 200)];
                random.NextBytes(tail);
                using var stream = new MemoryStream([.. header, .. tail]);
                Assert.Null(reader.Read(stream, "rovinata").Latitude);
                Assert.Equal(0, stream.Position);
            }
    }
}
