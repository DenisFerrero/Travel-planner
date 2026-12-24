using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text;
using System.Xml.Linq;
using Microsoft.AspNetCore.Hosting;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Options;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Auth;
using TravelPlanner.Application.Photos;
using TravelPlanner.Application.Trips;
using TravelPlanner.Infrastructure.Photos;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Trips;

public class PhotoTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static async Task<T> Read<T>(HttpResponseMessage response)
    {
        Assert.True(response.IsSuccessStatusCode, await response.Content.ReadAsStringAsync());
        return (await response.Content.ReadFromJsonAsync<T>(ApiJson.Options))!;
    }

    private static MultipartFormDataContent Upload(string fileName)
    {
        var form = new MultipartFormDataContent();
        var file = new ByteArrayContent(Encoding.UTF8.GetBytes("foto"));
        file.Headers.ContentType = new MediaTypeHeaderValue("application/octet-stream");
        form.Add(file, "file", fileName);
        return form;
    }

    /// <summary>Due giorni a Torino con la Mole il primo giorno; un'amica partecipa in sola lettura.</summary>
    private async Task<(HttpClient Owner, HttpClient Friend, string FriendEmail, TripDto Trip)> TripAsync()
    {
        var (owner, ownerUser) = await factory.CreateUserAsync();
        var (friend, friendUser) = await factory.CreateUserAsync();
        lock (factory.Photos.Users)
        {
            factory.Photos.Users.Add(ownerUser.Email);
            factory.Photos.Users.Add(friendUser.Email);
        }
        var trip = await Read<TripDto>(await owner.PostAsJsonAsync("/api/trips", new { name = "Torino", startDate = "2027-03-05", endDate = "2027-03-06" }));
        trip = await Read<TripDto>(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/stops", new { name = "Mole Antonelliana", latitude = 45.0690, longitude = 7.6933 }));
        trip = await Read<TripDto>(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = friendUser.Email, role = "Viewer" }));
        return (owner, friend, friendUser.Email, trip);
    }

    private static string Name() => $"IMG_{Guid.NewGuid():N}.jpg";

    [Fact]
    public async Task Upload_CreatesASharedAlbum_AndPlacesPhotosOnDayAndStop()
    {
        var (owner, friend, friendEmail, trip) = await TripAsync();
        var empty = await Read<TripPhotosDto>(await owner.GetAsync($"/api/trips/{trip.Id}/photos"));
        Assert.True(empty.Available);
        Assert.Null(empty.AlbumUrl);

        var atMole = Name();
        var walking = Name();
        var noGps = Name();
        var before = Name();
        factory.Photos.Metadata[atMole] = (new DateTime(2027, 3, 5, 11, 20, 0), 45.0692, 7.6930);
        factory.Photos.Metadata[walking] = (new DateTime(2027, 3, 5, 16, 0, 0), 45.0750, 7.6800);
        factory.Photos.Metadata[noGps] = (new DateTime(2027, 3, 6, 9, 0, 0), null, null);
        factory.Photos.Metadata[before] = (new DateTime(2027, 3, 1, 9, 0, 0), 45.0692, 7.6930);
        await Read<TripPhotosDto>(await owner.PostAsync($"/api/trips/{trip.Id}/photos", Upload(atMole)));
        await Read<TripPhotosDto>(await owner.PostAsync($"/api/trips/{trip.Id}/photos", Upload(walking)));
        // Anche chi è in sola lettura aggiunge foto.
        await Read<TripPhotosDto>(await friend.PostAsync($"/api/trips/{trip.Id}/photos", Upload(noGps)));
        var photos = await Read<TripPhotosDto>(await owner.PostAsync($"/api/trips/{trip.Id}/photos", Upload(before)));

        var album = Assert.Single(factory.Photos.Albums, a => a.Value.Photos.Any(p => p.FileName == atMole));
        Assert.Matches(@"^\d+ - Torino$", album.Value.Name);
        Assert.Contains(friendEmail, album.Value.SharedWith);
        Assert.Equal($"https://foto.example/albums/{album.Key}", photos.AlbumUrl);

        // In ordine di scatto: prima del viaggio, alla Mole, in giro, il secondo giorno.
        Assert.Equal(4, photos.Photos.Count);
        var (b, mole, walk, day2) = (photos.Photos[0], photos.Photos[1], photos.Photos[2], photos.Photos[3]);
        Assert.Equal((null, null), (b.DayId, b.StopId));
        Assert.Equal((trip.Days[0].Id, trip.Days[0].Stops[0].Id), (mole.DayId, mole.StopId));
        Assert.Equal((trip.Days[0].Id, (Guid?)null), (walk.DayId, walk.StopId));
        Assert.Equal((trip.Days[1].Id, (Guid?)null), (day2.DayId, day2.StopId));
    }

    [Fact]
    public async Task NewMember_GetsTheAlbum_AtTheNextListing()
    {
        // C-202: prima si aspettava fino a 10 minuti.
        var (owner, _, _, trip) = await TripAsync();
        await Read<TripPhotosDto>(await owner.PostAsync($"/api/trips/{trip.Id}/photos", Upload(Name())));
        var (_, late) = await factory.CreateUserAsync();
        lock (factory.Photos.Users)
            factory.Photos.Users.Add(late.Email);

        await Read<TripDto>(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = late.Email, role = "Editor" }));
        var photos = await Read<TripPhotosDto>(await owner.GetAsync($"/api/trips/{trip.Id}/photos"));

        Assert.Contains(late.Email, factory.Photos.Albums[photos.AlbumUrl!.Split('/')[^1]].SharedWith);
    }

    [Fact]
    public async Task SignedLinks_OpenThePhoto_OnlyWhenTheSignatureMatches()
    {
        var (owner, _, _, trip) = await TripAsync();
        var photo = (await Read<TripPhotosDto>(await owner.PostAsync($"/api/trips/{trip.Id}/photos", Upload(Name())))).Photos.Single();

        var anonymous = factory.CreateClient();
        var preview = await anonymous.GetAsync(photo.PreviewUrl);
        Assert.Equal(HttpStatusCode.OK, preview.StatusCode);
        Assert.Equal($"Preview:{photo.Id}", await preview.Content.ReadAsStringAsync());
        Assert.Equal("Thumbnail:" + photo.Id, await anonymous.GetStringAsync(photo.ThumbnailUrl));

        Assert.Equal(HttpStatusCode.NotFound, (await anonymous.GetAsync(photo.PreviewUrl.Replace("/preview?", "/original?"))).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await anonymous.GetAsync(photo.PreviewUrl.Replace($"/{trip.Id}/", $"/{Guid.NewGuid()}/"))).StatusCode);
    }

    [Fact]
    public async Task SignedLinks_StopWorking_ForWhoLeavesTheTrip()
    {
        // I link valgono ore (cache delle miniature), ma non per chi non partecipa più: a ogni apertura si ricontrolla.
        var (owner, friend, _, trip) = await TripAsync();
        await Read<TripPhotosDto>(await owner.PostAsync($"/api/trips/{trip.Id}/photos", Upload(Name())));
        var friendPhoto = (await Read<TripPhotosDto>(await friend.GetAsync($"/api/trips/{trip.Id}/photos"))).Photos.Single();
        var ownerPhoto = (await Read<TripPhotosDto>(await owner.GetAsync($"/api/trips/{trip.Id}/photos"))).Photos.Single();
        var friendId = (await friend.GetFromJsonAsync<UserDto>("/api/me", ApiJson.Options))!.Id;
        Assert.Contains($"user={friendId:N}", friendPhoto.ThumbnailUrl);

        // Il link di un altro non si riusa cambiando l'utente: la firma lo comprende.
        var anonymous = factory.CreateClient();
        Assert.Equal(HttpStatusCode.NotFound, (await anonymous.GetAsync(ownerPhoto.OriginalUrl.Replace(ownerPhoto.OriginalUrl.Split("user=")[1][..32], $"{friendId:N}"))).StatusCode);

        Assert.Equal(HttpStatusCode.NoContent, (await owner.DeleteAsync($"/api/trips/{trip.Id}/members/{friendId}")).StatusCode);

        Assert.Equal(HttpStatusCode.NotFound, (await anonymous.GetAsync(friendPhoto.OriginalUrl)).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await anonymous.GetAsync(ownerPhoto.OriginalUrl)).StatusCode);
    }

    [Fact]
    public async Task OnlyMembers_AndOnlyPhotosOrVideos()
    {
        var (owner, _, _, trip) = await TripAsync();
        var (stranger, _) = await factory.CreateUserAsync();

        Assert.Equal(HttpStatusCode.NotFound, (await stranger.GetAsync($"/api/trips/{trip.Id}/photos")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await stranger.PostAsync($"/api/trips/{trip.Id}/photos", Upload(Name()))).StatusCode);
        var pdf = await owner.PostAsync($"/api/trips/{trip.Id}/photos", Upload("biglietto.pdf"));
        Assert.Equal(HttpStatusCode.BadRequest, pdf.StatusCode);
        Assert.Contains("solo foto e video", await pdf.Content.ReadAsStringAsync());
        Assert.Equal(1, (await Read<TripPhotosDto>(await owner.PostAsync($"/api/trips/{trip.Id}/photos", Upload("VID_1.mp4")))).Photos.Count(p => p.IsVideo));
    }

    [Fact]
    public async Task WhenImmichIsDown_SaysSo()
    {
        var (owner, _, _, trip) = await TripAsync();
        await Read<TripPhotosDto>(await owner.PostAsync($"/api/trips/{trip.Id}/photos", Upload(Name())));

        factory.Photos.Fail = true;
        try
        {
            var list = await owner.GetAsync($"/api/trips/{trip.Id}/photos");
            Assert.Equal(HttpStatusCode.ServiceUnavailable, list.StatusCode);
            Assert.Contains("non risponde", await list.Content.ReadAsStringAsync());
            Assert.Equal(HttpStatusCode.ServiceUnavailable, (await owner.PostAsync($"/api/trips/{trip.Id}/photos", Upload(Name()))).StatusCode);
        }
        finally
        {
            factory.Photos.Fail = false;
        }
    }

    [Fact]
    public async Task Videos_HaveTheirOwnLimit()
    {
        using var limited = factory.WithWebHostBuilder(b => b.UseSetting("Photos:MaxBytes", "10").UseSetting("Photos:MaxVideoMegabytes", "1"));
        var token = (await factory.LoginAsync(limited.CreateClient(), await factory.RegisterUserAsync())).AccessToken;
        var client = limited.CreateClient();
        client.DefaultRequestHeaders.Authorization = new("Bearer", token);
        var trip = await Read<TripDto>(await client.PostAsJsonAsync("/api/trips", new { name = "Video", startDate = "2027-03-05", endDate = "2027-03-05" }));
        MultipartFormDataContent Sized(string fileName, int bytes)
        {
            var form = new MultipartFormDataContent();
            form.Add(new ByteArrayContent(new byte[bytes]), "file", fileName);
            return form;
        }
        var url = $"/api/trips/{trip.Id}/photos";

        var photo = await client.PostAsync(url, Sized(Name(), 50));
        Assert.Equal(HttpStatusCode.BadRequest, photo.StatusCode);
        Assert.Contains("La foto può pesare", await photo.Content.ReadAsStringAsync());
        var album = await Read<TripPhotosDto>(await client.PostAsync(url, Sized("VID_2.mp4", 50)));
        Assert.Equal((10L, 1024L * 1024), (album.MaxBytes, album.MaxVideoBytes));
        var video = await client.PostAsync(url, Sized("VID_3.mov", 1024 * 1024 + 1));
        Assert.Equal(HttpStatusCode.BadRequest, video.StatusCode);
        Assert.Contains("Il video può pesare", await video.Content.ReadAsStringAsync());
    }

    [Fact]
    public async Task Disabled_IsNotAvailable()
    {
        using var disabled = factory.WithWebHostBuilder(b => b.UseSetting("Photos:Enabled", "false"));
        var token = (await factory.LoginAsync(disabled.CreateClient(), await factory.RegisterUserAsync())).AccessToken;
        var client = disabled.CreateClient();
        client.DefaultRequestHeaders.Authorization = new("Bearer", token);
        var trip = await Read<TripDto>(await client.PostAsJsonAsync("/api/trips", new { name = "Senza foto", startDate = "2027-03-05", endDate = "2027-03-05" }));

        Assert.False((await Read<TripPhotosDto>(await client.GetAsync($"/api/trips/{trip.Id}/photos"))).Available);
        Assert.Equal(HttpStatusCode.Conflict, (await client.PostAsync($"/api/trips/{trip.Id}/photos", Upload(Name()))).StatusCode);
    }

    /// <summary>
    /// Giro di allineamento quando Immich ha finito con le modifiche di prima (l'orologio non va avanti: i token
    /// emessi dopo non sarebbero ancora validi per l'API, che li controlla con l'ora vera).
    /// </summary>
    private async Task SyncAsync(Guid tripId)
    {
        using (var scope = factory.Services.CreateScope())
            await scope.ServiceProvider.GetRequiredService<IAppDbContext>().TripPhotos.Where(p => p.TripId == tripId)
                .ExecuteUpdateAsync(s => s.SetProperty(p => p.WrittenAt, factory.Clock.GetUtcNow() - Settle));
        await SyncNowAsync(tripId);
    }

    /// <summary>Giro di allineamento subito, con Immich che sta ancora elaborando caricamenti e modifiche recenti.</summary>
    private async Task SyncNowAsync(Guid tripId)
    {
        using var scope = factory.Services.CreateScope();
        await scope.ServiceProvider.GetRequiredService<TripFolderService>().SyncAsync(tripId);
    }

    private TimeSpan Settle => factory.Services.GetRequiredService<Microsoft.Extensions.Options.IOptions<PhotosOptions>>().Value.SettleTime;

    [Fact]
    public async Task JustUploadedPhotos_AreLeftAlone_UntilImmichHasReadThem()
    {
        var (owner, _, _, trip) = await TripAsync();
        var file = Name();
        factory.Photos.Metadata[file] = (new DateTime(2027, 3, 5, 11, 0, 0), 45.0692, 7.6930);
        var photos = await Read<TripPhotosDto>(await owner.PostAsync($"/api/trips/{trip.Id}/photos", Upload(file)));
        var asset = factory.Photos.Assets[photos.Photos.Single().Id];
        var album = factory.Photos.Albums[AlbumIdOf(photos)];
        var name = album.Name;

        // Immich sta ancora leggendo il file XMP: descrizione e tag sembrano mancare. Né il ricontrollo né il giro
        // di una modifica al viaggio (anche una rinomina) toccano la foto: sarebbero due letture insieme.
        asset.Description = "";
        lock (factory.Photos.AllTags)
            asset.Tags.Clear();
        await SyncNowAsync(trip.Id);
        await Read<TripDto>(await owner.PutAsJsonAsync($"/api/trips/{trip.Id}", new { name = "Torino d'inverno", startDate = "2027-03-05", endDate = "2027-03-06" }));
        await SyncNowAsync(trip.Id);
        Assert.Equal((0, 0, name), (asset.Writes, asset.Refreshes, album.Name));

        // Finita la lettura: la rinomina, poi una modifica per giro, ognuna dopo che Immich ha finito la precedente.
        await SyncAsync(trip.Id);
        Assert.NotEqual(name, album.Name);
        Assert.Equal(1, asset.Writes + asset.Refreshes);
        await SyncNowAsync(trip.Id);
        Assert.Equal(1, asset.Writes + asset.Refreshes);
        await SyncAsync(trip.Id);
        Assert.Equal(2, asset.Writes + asset.Refreshes);
    }

    [Fact]
    public async Task WhoLeavesTheTrip_LeavesTheSharedAlbum()
    {
        var (owner, _, friendEmail, trip) = await TripAsync();
        var photos = await Read<TripPhotosDto>(await owner.PostAsync($"/api/trips/{trip.Id}/photos", Upload(Name())));
        var album = factory.Photos.Albums[AlbumIdOf(photos)];
        Assert.Contains(friendEmail, album.SharedWith);

        var friendId = trip.Members.Single(m => m.Email == friendEmail).UserId;
        Assert.Equal(HttpStatusCode.NoContent, (await owner.DeleteAsync($"/api/trips/{trip.Id}/members/{friendId}")).StatusCode);
        // L'allineamento dopo la modifica (lo fa anche il giro di ogni 30 minuti), senza aprire le foto.
        await SyncNowAsync(trip.Id);
        Assert.DoesNotContain(friendEmail, album.SharedWith);
        Assert.Single(album.SharedWith);
    }

    private async Task<int> NumberAsync(Guid tripId)
    {
        using var scope = factory.Services.CreateScope();
        return await scope.ServiceProvider.GetRequiredService<IAppDbContext>().Trips.Where(t => t.Id == tripId).Select(t => t.Number).SingleAsync();
    }

    private static string AlbumIdOf(TripPhotosDto photos) => photos.AlbumUrl!.Split('/')[^1];

    [Fact]
    public async Task Upload_AddsDescriptionTagsAndXmp_AndTakesTheStopLocationForPhotosWithoutGps()
    {
        var (owner, friend, _, trip) = await TripAsync();
        var me = trip.Members.Single(m => m.Role == Domain.Trips.TripRole.Owner);
        var mole = trip.Days[0].Stops[0];
        var visit = new DateTime(2027, 3, 5).AddMinutes(mole.ArrivalMinute + 10);

        var withGps = Name();
        var withoutGps = Name();
        var later = Name();
        factory.Photos.Metadata[withGps] = (visit, 45.0692, 7.6930);
        factory.Photos.Metadata[withoutGps] = (visit, null, null);
        factory.Photos.Metadata[later] = (new DateTime(2027, 3, 5, 23, 30, 0), null, null);
        await Read<TripPhotosDto>(await owner.PostAsync($"/api/trips/{trip.Id}/photos", Upload(withGps)));
        await Read<TripPhotosDto>(await friend.PostAsync($"/api/trips/{trip.Id}/photos", Upload(withoutGps)));
        var photos = await Read<TripPhotosDto>(await owner.PostAsync($"/api/trips/{trip.Id}/photos", Upload(later)));

        var folder = $"{await NumberAsync(trip.Id)} - Torino";
        var first = factory.Photos.Assets[photos.Photos.Single(p => p.Latitude is not null && !p.LocationDerived).Id];
        Assert.Equal("Torino · 5 marzo 2027 · Mole Antonelliana", first.Description);
        Assert.Equal([$"Caricato da/{me.DisplayName}", $"Travel Planner/{folder}/2027-03-05/Mole Antonelliana"], first.Tags.Order());
        Assert.Contains("<travelplanner:TripId>" + trip.Id, first.Sidecar);
        Assert.Contains("<digiKam:TagsList>", first.Sidecar);
        Assert.DoesNotContain("GPSLatitude", first.Sidecar);
        Assert.Equal(trip.Id, first.Metadata!["tripId"]);

        // Senza GPS ma durante la visita: posizione e ora (con il fuso del luogo) nel file XMP.
        var derived = photos.Photos.Single(p => p.LocationDerived);
        var second = factory.Photos.Assets[derived.Id];
        Assert.Equal((trip.Days[0].Id, mole.Id), (derived.DayId, derived.StopId));
        Assert.Contains("<exif:GPSLatitude>45,4.14N</exif:GPSLatitude>", second.Sidecar);
        Assert.Contains($"<exif:DateTimeOriginal>{visit:yyyy-MM-dd'T'HH:mm:ss}+01:00</exif:DateTimeOriginal>", second.Sidecar);
        Assert.Contains("Posizione della tappa", second.Description);
        Assert.Contains($"Caricato da/{trip.Members.Single(m => m.Role == Domain.Trips.TripRole.Viewer).DisplayName}", second.Tags);
        Assert.Equal(trip.Members.Single(m => m.Role == Domain.Trips.TripRole.Viewer).UserId, derived.UploadedByUserId);

        // Di sera, lontano dalla visita: solo la giornata.
        var evening = photos.Photos.Single(p => p.TakenAt == new DateTime(2027, 3, 5, 23, 30, 0));
        Assert.Equal((trip.Days[0].Id, (Guid?)null, false), (evening.DayId, evening.StopId, evening.LocationDerived));
        Assert.Equal([$"Caricato da/{me.DisplayName}", $"Travel Planner/{folder}/2027-03-05"], factory.Photos.Assets[evening.Id].Tags.Order());
    }

    [Fact]
    public async Task Rename_RenamesTheAlbum_RetagsThePhotos_AndMovesTheFiles()
    {
        var (owner, _, _, trip) = await TripAsync();
        var file = Name();
        factory.Photos.Metadata[file] = (new DateTime(2027, 3, 5, 11, 0, 0), 45.0692, 7.6930);
        var photos = await Read<TripPhotosDto>(await owner.PostAsync($"/api/trips/{trip.Id}/photos", Upload(file)));
        var asset = factory.Photos.Assets[photos.Photos.Single().Id];
        var number = await NumberAsync(trip.Id);
        var writes = asset.Writes;

        await Read<TripDto>(await owner.PutAsJsonAsync($"/api/trips/{trip.Id}", new { name = "Torino d'inverno", startDate = "2027-03-05", endDate = "2027-03-06" }));
        await Read<TripDto>(await owner.PutAsJsonAsync($"/api/trips/{trip.Id}/stops/{trip.Days[0].Stops[0].Id}", new { name = "Mole", durationMinutes = 60 }));
        await SyncAsync(trip.Id);

        // L'apostrofo diritto Immich lo scriverebbe come entità HTML nel percorso.
        Assert.Equal($"{number} - Torino d’inverno", factory.Photos.Albums[AlbumIdOf(photos)].Name);
        // Una sola modifica per foto mentre Immich sposta i file (due letture dei metadati insieme li perdono):
        // l'eliminazione dei tag del nome di prima. Niente rilettura in più, descrizione e tag nuovi dopo.
        Assert.DoesNotContain(factory.Photos.AllTags, t => t.StartsWith($"Travel Planner/{number} - Torino/", StringComparison.Ordinal));
        Assert.Equal((writes + 1, 0), (asset.Writes, asset.Refreshes));
        Assert.Equal("Torino · 5 marzo 2027 · Mole Antonelliana", asset.Description);

        // Ai ricontrolli, con il file già al suo posto e sempre una modifica per giro, i tag e poi la descrizione.
        await SyncAsync(trip.Id);
        Assert.Contains($"Travel Planner/{number} - Torino d’inverno/2027-03-05/Mole", asset.Tags);
        Assert.Equal("Torino · 5 marzo 2027 · Mole Antonelliana", asset.Description);
        await SyncAsync(trip.Id);
        Assert.Equal("Torino d'inverno · 5 marzo 2027 · Mole", asset.Description);
        Assert.Equal((writes + 3, 0), (asset.Writes, asset.Refreshes));

        // Niente di nuovo: nessuna chiamata in più.
        await SyncAsync(trip.Id);
        Assert.Equal((writes + 3, 0), (asset.Writes, asset.Refreshes));
    }

    [Fact]
    public async Task Upload_LeavesMetadataToTheXmp_AndSyncPutsBackWhatImmichLost()
    {
        var (owner, _, _, trip) = await TripAsync();
        var file = Name();
        factory.Photos.Metadata[file] = (new DateTime(2027, 3, 5, 11, 0, 0), 45.0692, 7.6930);
        var photos = await Read<TripPhotosDto>(await owner.PostAsync($"/api/trips/{trip.Id}/photos", Upload(file)));
        var asset = factory.Photos.Assets[photos.Photos.Single().Id];
        var folder = $"{await NumberAsync(trip.Id)} - Torino";

        // Descrizione e tag arrivano con il file XMP: nessuna modifica via API insieme alla lettura di Immich.
        Assert.Equal(0, asset.Writes);
        Assert.Contains($"Travel Planner/{folder}/2027-03-05/Mole Antonelliana", asset.Tags);

        // Immich li perde (due letture dei metadati insieme): i giri dopo li rimettono, una modifica alla volta.
        asset.Description = "";
        lock (factory.Photos.AllTags)
            asset.Tags.Clear();
        await SyncAsync(trip.Id);
        Assert.Equal((1, ""), (asset.Writes, asset.Description));
        await SyncAsync(trip.Id);
        Assert.Equal("Torino · 5 marzo 2027 · Mole Antonelliana", asset.Description);
        Assert.Contains($"Travel Planner/{folder}/2027-03-05/Mole Antonelliana", asset.Tags);
        Assert.Equal(2, asset.Writes);

        // Una descrizione scritta a mano in Immich invece resta.
        asset.Description = "La Mole al tramonto";
        await SyncAsync(trip.Id);
        Assert.Equal(("La Mole al tramonto", 2), (asset.Description, asset.Writes));

        // Una foto senza GPS ha la posizione della tappa: se Immich la perde, torna quella della tappa.
        var mole = trip.Days[0].Stops[0];
        var noGps = Name();
        factory.Photos.Metadata[noGps] = (new DateTime(2027, 3, 5).AddMinutes(mole.ArrivalMinute + 10), null, null);
        photos = await Read<TripPhotosDto>(await owner.PostAsync($"/api/trips/{trip.Id}/photos", Upload(noGps)));
        var derived = photos.Photos.Single(p => p.LocationDerived).Id;
        factory.Photos.LoseLocation(derived);
        await SyncAsync(trip.Id);
        var listed = await Read<TripPhotosDto>(await owner.GetAsync($"/api/trips/{trip.Id}/photos"));
        Assert.Equal((mole.Latitude, mole.Longitude, mole.Id), (listed.Photos.Single(p => p.Id == derived).Latitude,
            listed.Photos.Single(p => p.Id == derived).Longitude, listed.Photos.Single(p => p.Id == derived).StopId));
    }

    [Fact]
    public async Task Upload_OfAPhotoAlreadyInImmich_GetsTheTripMetadataThroughTheApi()
    {
        var (owner, _, _, trip) = await TripAsync();
        var file = Name();
        factory.Photos.Metadata[file] = (new DateTime(2027, 3, 5, 11, 0, 0), 45.0692, 7.6930);
        var first = await Read<TripPhotosDto>(await owner.PostAsync($"/api/trips/{trip.Id}/photos", Upload(file)));
        var id = first.Photos.Single().Id;

        // La stessa foto in un altro viaggio: Immich restituisce quella che ha e ignora il file XMP nuovo. Il primo viaggio
        // non c'è più: finché c'è, i metadati restano i suoi (FileSafetyTests).
        Assert.True((await owner.DeleteAsync($"/api/trips/{trip.Id}")).IsSuccessStatusCode);
        var other = await Read<TripDto>(await owner.PostAsJsonAsync("/api/trips", new { name = "Piemonte", startDate = "2027-03-05", endDate = "2027-03-05" }));
        factory.Photos.DuplicateOf = id;
        var photos = await Read<TripPhotosDto>(await owner.PostAsync($"/api/trips/{other.Id}/photos", Upload(file)));

        Assert.Equal(id, photos.Photos.Single().Id);
        var asset = factory.Photos.Assets[id];
        Assert.Contains($"Travel Planner/{await NumberAsync(other.Id)} - Piemonte/2027-03-05", asset.Tags);
        // La descrizione al ricontrollo: una modifica per giro.
        await SyncAsync(other.Id);
        Assert.Equal("Piemonte · 5 marzo 2027", asset.Description);
    }

    [Fact]
    public async Task PhotosAddedFromImmich_BelongToTheirOwner()
    {
        var (owner, friend, friendEmail, trip) = await TripAsync();
        var photos = await Read<TripPhotosDto>(await owner.PostAsync($"/api/trips/{trip.Id}/photos", Upload(Name())));
        // Un partecipante aggiunge una foto all'album direttamente in Immich (utente collegato per email).
        factory.Photos.AddToAlbum(AlbumIdOf(photos), new LibraryPhoto("dall-app", false, new DateTime(2027, 3, 5, 12, 0, 0), null, null, 100, 100, "IMG.jpg", "u-" + friendEmail));

        var listed = await Read<TripPhotosDto>(await friend.GetAsync($"/api/trips/{trip.Id}/photos"));
        Assert.Equal(trip.Members.Single(m => m.Email == friendEmail).UserId, listed.Photos.Single(p => p.Id == "dall-app").UploadedByUserId);
    }

    [Fact]
    public async Task PhotosByPerson_IsATripSetting_ForWhoCanEdit()
    {
        var (owner, friend, _, trip) = await TripAsync();
        Assert.False(trip.PhotosByPerson);

        Assert.Equal(HttpStatusCode.Forbidden, (await friend.PutAsJsonAsync($"/api/trips/{trip.Id}/photo-grouping", new { byPerson = true })).StatusCode);
        trip = await Read<TripDto>(await owner.PutAsJsonAsync($"/api/trips/{trip.Id}/photo-grouping", new { byPerson = true }));
        Assert.True(trip.PhotosByPerson);
        Assert.True((await Read<TripDto>(await friend.GetAsync($"/api/trips/{trip.Id}"))).PhotosByPerson);
    }

    [Fact]
    public void Metadata_XmpIsValid_AndFollowsTheLanguageOfTheTrip()
    {
        var context = new PhotoContext(Guid.NewGuid(), 4, "Lisboa/Porto", Guid.NewGuid(), new DateOnly(2027, 6, 1), Guid.NewGuid(), "Torre de Belém", Guid.NewGuid(),
            "Ana", new DerivedLocation(38.6916, -9.2160, new DateTime(2027, 6, 1, 10, 0, 0), TimeSpan.FromHours(1)), "en");
        var details = PhotoMetadata.Details(context);

        Assert.Equal(["Travel Planner/4 - Lisboa Porto/2027-06-01/Torre de Belém", "Uploaded by/Ana"], details.Tags);
        Assert.Equal("Lisboa/Porto · 1 June 2027 · Torre de Belém\nLocation of the stop: the photo had no GPS.", details.Description);
        var xmp = System.Xml.Linq.XDocument.Parse(PhotoMetadata.Xmp(context, details));
        XNamespace exif = "http://ns.adobe.com/exif/1.0/";
        Assert.Equal("38,41.496N", xmp.Descendants(exif + "GPSLatitude").Single().Value);
        Assert.Equal("9,12.96W", xmp.Descendants(exif + "GPSLongitude").Single().Value);
        Assert.Equal("2027-06-01T10:00:00+01:00", xmp.Descendants(exif + "DateTimeOriginal").Single().Value);
    }

    [Fact]
    public async Task ImmichClient_ReadsAlbumPages_AndSharesOnlyWithTheMembers()
    {
        var handler = new StubImmich();
        var library = new ImmichPhotoLibrary(new HttpClient(handler) { BaseAddress = new Uri("https://immich.example/api/") }, Options.Create(new PhotosOptions()));

        var photos = await library.ListAsync("album-1");

        Assert.Equal(
            [
                new LibraryPhoto("a1", false, new DateTime(2027, 3, 5, 11, 20, 0), 45.0692, 7.693, 4000, 3000, "IMG_1.jpg"),
                new LibraryPhoto("a2", true, new DateTime(2027, 3, 5, 18, 0, 0), null, null, null, null, "VID_2.mp4"),
            ],
            photos);
        Assert.Equal(2, handler.Requests.Count(r => r.StartsWith("POST search/metadata")));

        await library.ShareAlbumAsync("album-1", ["Anna@Example.com", "bruno@example.com", "nessuno@example.com"]);

        // Anna c'è già, Bruno no; "nessuno" non ha un account Immich; Carla non partecipa più e perde l'album.
        Assert.Equal(["""PUT albums/album-1/users {"albumUsers":[{"userId":"u-bruno","role":"editor"}]}""", "DELETE albums/album-1/user/u-carla"],
            handler.Requests.TakeLast(2));
    }

    [Fact]
    public async Task ImmichClient_UploadsWithXmpAndMetadata_AndTagsThePhoto()
    {
        var handler = new StubImmich();
        var library = new ImmichPhotoLibrary(new HttpClient(handler) { BaseAddress = new Uri("https://immich.example/api/") }, Options.Create(new PhotosOptions()));

        var upload = await library.UploadAsync("album-1", new MemoryStream("foto"u8.ToArray()), "IMG_1.jpg", new DateTimeOffset(2027, 3, 5, 10, 0, 0, TimeSpan.Zero),
            "<x:xmpmeta/>", new Dictionary<string, object?> { ["tripId"] = "t-1" });

        Assert.Equal(new LibraryUpload("n1", true), upload);
        var post = handler.Requests.Single(r => r.StartsWith("POST assets ", StringComparison.Ordinal));
        Assert.Contains("name=sidecarData; filename=IMG_1.xmp", post);
        Assert.Contains("<x:xmpmeta/>", post);
        Assert.Contains("""[{"key":"travel-planner","value":{"tripId":"t-1"}}]""", post);
        Assert.Equal("""PUT albums/album-1/assets {"ids":["n1"]}""", handler.Requests.Last());

        await library.TagAsync("n1", ["Travel Planner/3 - Roma"]);
        Assert.Equal(["""PUT tags {"tags":["Travel Planner/3 - Roma"]}""", """PUT tags/assets {"tagIds":["t1"],"assetIds":["n1"]}"""], handler.Requests.TakeLast(2));
        await library.RenameAlbumAsync("album-1", "3 - Roma");
        Assert.Equal("""PATCH albums/album-1 {"albumName":"3 - Roma"}""", handler.Requests.Last());
        await library.RefreshAsync(["n1"]);
        Assert.Equal("""POST assets/jobs {"assetIds":["n1"],"name":"refresh-metadata"}""", handler.Requests.Last());
    }

    [Fact]
    public void ImmichClient_GivesUploadsTimeForTheirSize()
    {
        Assert.Equal(TimeSpan.FromSeconds(30), ImmichPhotoLibrary.UploadTimeout(TimeSpan.FromSeconds(30), 0));
        // Un video di 300 MB: 5 minuti in più dei 30 secondi delle altre chiamate.
        Assert.Equal(TimeSpan.FromSeconds(330), ImmichPhotoLibrary.UploadTimeout(TimeSpan.FromSeconds(30), 300L * 1024 * 1024));
    }

    [Fact]
    public async Task ImmichClient_StopsASlowCall_AfterTheTimeout()
    {
        var library = new ImmichPhotoLibrary(new HttpClient(new SlowImmich()) { BaseAddress = new Uri("https://immich.example/api/") },
            Options.Create(new PhotosOptions { Timeout = TimeSpan.FromMilliseconds(200) }));

        await Assert.ThrowsAsync<PhotoLibraryUnavailableException>(() => library.ListAsync("album-1"));
    }

    private sealed class SlowImmich : HttpMessageHandler
    {
        protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            await Task.Delay(TimeSpan.FromSeconds(30), cancellationToken);
            return new HttpResponseMessage(HttpStatusCode.OK);
        }
    }

    private sealed class StubImmich : HttpMessageHandler
    {
        public List<string> Requests { get; } = [];

        protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            var path = request.RequestUri!.PathAndQuery["/api/".Length..];
            var body = request.Content is null ? "" : await request.Content.ReadAsStringAsync(cancellationToken);
            Requests.Add($"{request.Method} {path} {body}".TrimEnd());
            var json = (request.Method.Method, path.Split('?')[0]) switch
            {
                ("POST", "search/metadata") when body.Contains("\"page\":1") => """
                    {"assets":{"items":[{"id":"a1","type":"IMAGE","localDateTime":"2027-03-05T11:20:00.000Z","originalFileName":"IMG_1.jpg",
                      "exifInfo":{"latitude":45.0692,"longitude":7.693,"exifImageWidth":4000,"exifImageHeight":3000}}],"nextPage":"2"}}
                    """,
                ("POST", "search/metadata") => """
                    {"assets":{"items":[{"id":"a2","type":"VIDEO","localDateTime":"2027-03-05T18:00:00.000Z","originalFileName":"VID_2.mp4","exifInfo":null}],"nextPage":null}}
                    """,
                ("POST", "assets") => """{"id":"n1","status":"duplicate"}""",
                ("PUT", "tags") => """[{"id":"t1","value":"Travel Planner/3 - Roma"}]""",
                ("GET", "users") => """[{"id":"u-anna","email":"anna@example.com"},{"id":"u-bruno","email":"bruno@example.com"},{"id":"u-servizio","email":"servizio@example.com"}]""",
                // Come Immich 3.4: niente ownerId, il proprietario (utente di servizio) tra gli utenti con il ruolo "owner".
                ("GET", "albums/album-1") => """{"id":"album-1","albumUsers":[{"user":{"id":"u-servizio","email":"viaggi@example.com"},"role":"owner"},{"user":{"id":"u-anna","email":"anna@example.com"},"role":"editor"},{"user":{"id":"u-carla","email":"carla@example.com"},"role":"editor"}]}""",
                _ => "{}",
            };
            return new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent(json, Encoding.UTF8, "application/json") };
        }
    }
}
