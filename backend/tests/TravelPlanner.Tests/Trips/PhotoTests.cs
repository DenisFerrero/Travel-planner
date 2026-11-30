using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text;
using Microsoft.AspNetCore.Hosting;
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
        Assert.Equal("Torino", album.Value.Name);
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

    [Fact]
    public async Task ImmichClient_ReadsAlbumPages_AndSharesOnlyWithMissingUsers()
    {
        var handler = new StubImmich();
        var library = new ImmichPhotoLibrary(new HttpClient(handler) { BaseAddress = new Uri("https://immich.example/api/") });

        var photos = await library.ListAsync("album-1");

        Assert.Equal(
            [
                new LibraryPhoto("a1", false, new DateTime(2027, 3, 5, 11, 20, 0), 45.0692, 7.693, 4000, 3000, "IMG_1.jpg"),
                new LibraryPhoto("a2", true, new DateTime(2027, 3, 5, 18, 0, 0), null, null, null, null, "VID_2.mp4"),
            ],
            photos);
        Assert.Equal(2, handler.Requests.Count(r => r.StartsWith("POST search/metadata")));

        await library.ShareAlbumAsync("album-1", ["Anna@Example.com", "bruno@example.com", "nessuno@example.com"]);

        // Anna c'è già, Bruno no; "nessuno" non ha un account Immich.
        Assert.Equal("""PUT albums/album-1/users {"albumUsers":[{"userId":"u-bruno","role":"editor"}]}""", handler.Requests.Last());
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
                ("GET", "users") => """[{"id":"u-anna","email":"anna@example.com"},{"id":"u-bruno","email":"bruno@example.com"},{"id":"u-servizio","email":"servizio@example.com"}]""",
                ("GET", "albums/album-1") => """{"id":"album-1","ownerId":"u-servizio","albumUsers":[{"user":{"id":"u-anna","email":"anna@example.com"},"role":"editor"}]}""",
                _ => "{}",
            };
            return new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent(json, Encoding.UTF8, "application/json") };
        }
    }
}
