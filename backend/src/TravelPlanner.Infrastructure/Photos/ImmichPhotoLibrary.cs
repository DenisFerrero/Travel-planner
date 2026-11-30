using System.Globalization;
using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using System.Text.Json.Serialization;
using TravelPlanner.Application.Photos;

namespace TravelPlanner.Infrastructure.Photos;

/// <summary>
/// Album e foto su Immich (https://immich.app) con la chiave API dell'utente di servizio. Servono i permessi su album,
/// foto e l'elenco degli utenti (per condividere con i partecipanti).
/// </summary>
public class ImmichPhotoLibrary(HttpClient http) : IPhotoLibrary
{
    private static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web);

    private const int PageSize = 500;

    public async Task<string> CreateAlbumAsync(string name, string description, CancellationToken ct = default)
    {
        var album = await SendAsync<Album>(HttpMethod.Post, "albums", new { albumName = name, description }, ct);
        return album.Id;
    }

    public async Task ShareAlbumAsync(string albumId, IReadOnlyCollection<string> emails, CancellationToken ct = default)
    {
        var wanted = emails.Select(e => e.Trim().ToLowerInvariant()).ToHashSet();
        var users = await SendAsync<List<User>>(HttpMethod.Get, "users", null, ct);
        var album = await SendAsync<Album>(HttpMethod.Get, $"albums/{albumId}?withoutAssets=true", null, ct);
        var present = album.AlbumUsers.Select(u => u.User.Id).Append(album.OwnerId).ToHashSet();
        var missing = users.Where(u => wanted.Contains(u.Email.ToLowerInvariant()) && !present.Contains(u.Id)).ToList();
        if (missing.Count > 0)
            await SendAsync<JsonElement>(HttpMethod.Put, $"albums/{albumId}/users",
                new { albumUsers = missing.Select(u => new { userId = u.Id, role = "editor" }) }, ct);
    }

    public async Task<IReadOnlyList<LibraryPhoto>> ListAsync(string albumId, CancellationToken ct = default)
    {
        var photos = new List<LibraryPhoto>();
        for (var page = 1; ; page++)
        {
            var result = await SendAsync<SearchResult>(HttpMethod.Post, "search/metadata",
                new { albumIds = new[] { albumId }, withExif = true, size = PageSize, page }, ct);
            photos.AddRange(result.Assets.Items.Select(a => new LibraryPhoto(
                a.Id,
                a.Type == "VIDEO",
                a.LocalDateTime?.DateTime,
                a.ExifInfo?.Latitude,
                a.ExifInfo?.Longitude,
                a.ExifInfo?.ExifImageWidth,
                a.ExifInfo?.ExifImageHeight,
                a.OriginalFileName)));
            if (string.IsNullOrEmpty(result.Assets.NextPage) || result.Assets.Items.Count == 0)
                return photos;
        }
    }

    public async Task<string> UploadAsync(string albumId, Stream content, string fileName, DateTimeOffset modifiedAt, CancellationToken ct = default)
    {
        var date = modifiedAt.ToString("O", CultureInfo.InvariantCulture);
        using var form = new MultipartFormDataContent
        {
            { new StringContent($"travel-planner-{Guid.NewGuid():N}"), "deviceAssetId" },
            { new StringContent("travel-planner"), "deviceId" },
            // Immich legge comunque data e luogo dello scatto dai metadati del file.
            { new StringContent(date), "fileCreatedAt" },
            { new StringContent(date), "fileModifiedAt" },
        };
        var file = new StreamContent(content);
        file.Headers.ContentType = new MediaTypeHeaderValue("application/octet-stream");
        form.Add(file, "assetData", fileName);

        var asset = await SendAsync<Upload>(HttpMethod.Post, "assets", form, ct);
        await SendAsync<JsonElement>(HttpMethod.Put, $"albums/{albumId}/assets", new { ids = new[] { asset.Id } }, ct);
        return asset.Id;
    }

    public async Task<LibraryFile?> OpenAsync(string photoId, PhotoSize size, CancellationToken ct = default)
    {
        var path = size switch
        {
            PhotoSize.Original => $"assets/{Uri.EscapeDataString(photoId)}/original",
            PhotoSize.Preview => $"assets/{Uri.EscapeDataString(photoId)}/thumbnail?size=preview",
            _ => $"assets/{Uri.EscapeDataString(photoId)}/thumbnail?size=thumbnail",
        };
        HttpResponseMessage response;
        try
        {
            response = await http.GetAsync(path, HttpCompletionOption.ResponseHeadersRead, ct);
        }
        catch (Exception e) when (e is HttpRequestException or TaskCanceledException)
        {
            throw new PhotoLibraryUnavailableException("Immich non raggiungibile", e);
        }
        if (response.StatusCode is HttpStatusCode.NotFound or HttpStatusCode.BadRequest)
        {
            response.Dispose();
            return null;
        }
        if (!response.IsSuccessStatusCode)
        {
            response.Dispose();
            throw new PhotoLibraryUnavailableException($"Immich ha risposto {(int)response.StatusCode}");
        }
        var contentType = response.Content.Headers.ContentType?.MediaType ?? "application/octet-stream";
        return new LibraryFile(await response.Content.ReadAsStreamAsync(ct), contentType);
    }

    private async Task<T> SendAsync<T>(HttpMethod method, string path, object? body, CancellationToken ct)
    {
        using var request = new HttpRequestMessage(method, path)
        {
            Content = body switch
            {
                null => null,
                HttpContent content => content,
                _ => JsonContent.Create(body, options: Json),
            },
        };
        try
        {
            using var response = await http.SendAsync(request, ct);
            if (!response.IsSuccessStatusCode)
                throw new PhotoLibraryUnavailableException($"Immich ha risposto {(int)response.StatusCode} a {method} {path.Split('?')[0]}");
            return (await response.Content.ReadFromJsonAsync<T>(Json, ct))!;
        }
        catch (Exception e) when (e is HttpRequestException or TaskCanceledException or JsonException)
        {
            throw new PhotoLibraryUnavailableException("Immich non raggiungibile", e);
        }
    }

    private sealed record User(string Id, string Email);

    private sealed record AlbumUser(User User, string? Role);

    private sealed record Album(string Id, string OwnerId, List<AlbumUser> AlbumUsers);

    private sealed record Upload(string Id, string? Status);

    private sealed record Exif(double? Latitude, double? Longitude, int? ExifImageWidth, int? ExifImageHeight);

    private sealed record Asset(string Id, string Type, DateTimeOffset? LocalDateTime, Exif? ExifInfo, string? OriginalFileName);

    private sealed record AssetPage(List<Asset> Items, string? NextPage);

    private sealed record SearchResult([property: JsonPropertyName("assets")] AssetPage Assets);
}
