using System.Globalization;
using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;
using Microsoft.Extensions.Options;
using TravelPlanner.Application.Photos;

namespace TravelPlanner.Infrastructure.Photos;

/// <summary>
/// Album e foto su Immich (https://immich.app) con la chiave API dell'utente di servizio. Servono i permessi su album,
/// foto, tag, l'elenco degli utenti (per condividere con i partecipanti) e "job.create" (per rileggere i metadati e
/// spostare i file dopo una rinomina): basta una chiave con tutti i permessi, l'utente non deve essere amministratore.
/// </summary>
public class ImmichPhotoLibrary(HttpClient http, IOptions<PhotosOptions> options) : IPhotoLibrary
{
    private static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web);

    /// <summary>
    /// Velocità minima per inviare un file a Immich (1 MB/s, Immich anche su un altro computer della rete di casa): il
    /// caricamento ha <see cref="PhotosOptions.Timeout"/> più il tempo del file a questa velocità, così un video di
    /// 300 MB ha 5 minuti in più invece dei 30 secondi delle altre chiamate.
    /// </summary>
    internal const long MinUploadBytesPerSecond = 1024 * 1024;

    internal static TimeSpan UploadTimeout(TimeSpan timeout, long bytes) =>
        timeout + TimeSpan.FromSeconds((double)bytes / MinUploadBytesPerSecond);

    private const int PageSize = 500;

    /// <summary>Chiave dei metadati di Travel Planner nella foto (id del viaggio, della tappa, di chi l'ha caricata).</summary>
    public const string MetadataKey = "travel-planner";

    public async Task<string> CreateAlbumAsync(string name, string description, CancellationToken ct = default)
    {
        var album = await SendAsync<Album>(HttpMethod.Post, "albums", new { albumName = name, description }, ct);
        return album.Id;
    }

    public Task RenameAlbumAsync(string albumId, string name, CancellationToken ct = default) =>
        SendAsync<JsonElement>(HttpMethod.Patch, $"albums/{albumId}", new { albumName = name }, ct);

    public async Task ShareAlbumAsync(string albumId, IReadOnlyCollection<string> emails, CancellationToken ct = default)
    {
        var wanted = emails.Select(e => e.Trim().ToLowerInvariant()).ToHashSet();
        var users = await SendAsync<List<User>>(HttpMethod.Get, "users", null, ct);
        var album = await SendAsync<Album>(HttpMethod.Get, $"albums/{albumId}?withoutAssets=true", null, ct);
        // Immich 3.x mette il proprietario (l'utente di servizio) tra gli utenti dell'album con il ruolo "owner" e non
        // ha più ownerId: non si toglie mai (Immich risponderebbe 400 e nessuna foto si caricherebbe più).
        bool Owner(AlbumUser u) => u.Role == "owner" || u.User.Id == album.OwnerId;
        var present = album.AlbumUsers.Select(u => u.User.Id).ToHashSet();
        if (album.OwnerId is not null)
            present.Add(album.OwnerId);
        var missing = users.Where(u => wanted.Contains(u.Email.ToLowerInvariant()) && !present.Contains(u.Id)).ToList();
        if (missing.Count > 0)
            await SendAsync<JsonElement>(HttpMethod.Put, $"albums/{albumId}/users",
                new { albumUsers = missing.Select(u => new { userId = u.Id, role = "editor" }) }, ct);
        // Chi non partecipa più al viaggio (uscito, tolto, account eliminato) non vede più l'album.
        foreach (var gone in album.AlbumUsers.Where(u => !Owner(u) && !wanted.Contains(u.User.Email.ToLowerInvariant())))
            await SendAsync<JsonElement>(HttpMethod.Delete, $"albums/{albumId}/user/{gone.User.Id}", null, ct);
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
                a.OriginalFileName,
                a.OwnerId,
                a.ExifInfo?.Description)));
            if (string.IsNullOrEmpty(result.Assets.NextPage) || result.Assets.Items.Count == 0)
                return photos;
        }
    }

    public async Task<LibraryUpload> UploadAsync(string albumId, Stream content, string fileName, DateTimeOffset modifiedAt, string? sidecarXmp,
        IReadOnlyDictionary<string, object?>? metadata, CancellationToken ct = default)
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
        if (sidecarXmp is not null)
        {
            // Immich lo accetta solo con l'estensione .xmp e lo salva accanto al file.
            var sidecar = new StringContent(sidecarXmp, Encoding.UTF8);
            sidecar.Headers.ContentType = new MediaTypeHeaderValue("application/rdf+xml");
            form.Add(sidecar, "sidecarData", Path.ChangeExtension(fileName, ".xmp"));
        }
        if (metadata is not null)
            form.Add(new StringContent(JsonSerializer.Serialize(new[] { new { key = MetadataKey, value = metadata } }, Json)), "metadata");

        // Un flusso che non dice la sua lunghezza conta come il file più grande ammesso.
        var bytes = content.CanSeek ? content.Length - content.Position : options.Value.MaxUploadBytes;
        var asset = await SendAsync<Upload>(HttpMethod.Post, "assets", form, ct, UploadTimeout(options.Value.Timeout, bytes));
        await SendAsync<JsonElement>(HttpMethod.Put, $"albums/{albumId}/assets", new { ids = new[] { asset.Id } }, ct);
        return new LibraryUpload(asset.Id, asset.Status == "duplicate");
    }

    public Task SetDescriptionAsync(string photoId, string description, CancellationToken ct = default) =>
        SendAsync<JsonElement>(HttpMethod.Put, $"assets/{Uri.EscapeDataString(photoId)}", new { description }, ct);

    public Task SetLocationAsync(string photoId, double latitude, double longitude, CancellationToken ct = default) =>
        SendAsync<JsonElement>(HttpMethod.Put, $"assets/{Uri.EscapeDataString(photoId)}", new { latitude, longitude }, ct);

    public async Task TagAsync(string photoId, IReadOnlyCollection<string> tags, CancellationToken ct = default)
    {
        var ids = await UpsertTagsAsync(tags, ct);
        await SendAsync<JsonElement>(HttpMethod.Put, "tags/assets", new { tagIds = ids, assetIds = new[] { photoId } }, ct);
    }

    public async Task UntagAsync(string photoId, IReadOnlyCollection<string> tags, CancellationToken ct = default)
    {
        // Solo i tag che esistono: crearli per toglierli lascerebbe tag vuoti.
        foreach (var tag in await ExistingTagsAsync(tags, ct))
            await SendAsync<JsonElement>(HttpMethod.Delete, $"tags/{tag.Id}/assets", new { ids = new[] { photoId } }, ct);
    }

    public async Task<IReadOnlySet<string>> TaggedAsync(string albumId, string tag, CancellationToken ct = default)
    {
        var ids = new HashSet<string>();
        if ((await ExistingTagsAsync([tag], ct)).FirstOrDefault() is not { } existing)
            return ids;
        // La ricerca per tag trova anche le foto con un tag sotto di lui.
        for (var page = 1; ; page++)
        {
            var result = await SendAsync<SearchResult>(HttpMethod.Post, "search/metadata",
                new { albumIds = new[] { albumId }, tagIds = new[] { existing.Id }, size = PageSize, page }, ct);
            ids.UnionWith(result.Assets.Items.Select(a => a.Id));
            if (string.IsNullOrEmpty(result.Assets.NextPage) || result.Assets.Items.Count == 0)
                return ids;
        }
    }

    public async Task DeleteTagsAsync(IReadOnlyCollection<string> tags, CancellationToken ct = default)
    {
        foreach (var tag in await ExistingTagsAsync(tags, ct))
            await SendAsync<JsonElement>(HttpMethod.Delete, $"tags/{tag.Id}", null, ct);
    }

    private async Task<List<Tag>> ExistingTagsAsync(IReadOnlyCollection<string> tags, CancellationToken ct)
    {
        var wanted = tags.ToHashSet(StringComparer.Ordinal);
        return [.. (await SendAsync<List<Tag>>(HttpMethod.Get, "tags", null, ct)).Where(t => wanted.Contains(t.Value))];
    }

    public Task RefreshAsync(IReadOnlyCollection<string> photoIds, CancellationToken ct = default) =>
        SendAsync<JsonElement>(HttpMethod.Post, "assets/jobs", new { assetIds = photoIds, name = "refresh-metadata" }, ct);

    public Task DeleteAsync(IReadOnlyCollection<string> photoIds, CancellationToken ct = default) =>
        SendAsync<JsonElement>(HttpMethod.Delete, "assets", new { ids = photoIds, force = false }, ct);

    public Task RemoveFromAlbumAsync(string albumId, IReadOnlyCollection<string> photoIds, CancellationToken ct = default) =>
        SendAsync<JsonElement>(HttpMethod.Delete, $"albums/{albumId}/assets", new { ids = photoIds }, ct);

    public async Task<IReadOnlyDictionary<string, string>> UsersAsync(CancellationToken ct = default) =>
        (await SendAsync<List<User>>(HttpMethod.Get, "users", null, ct)).ToDictionary(u => u.Id, u => u.Email);

    public async Task<PhotoServerStatus> ServerStatusAsync(CancellationToken ct = default)
    {
        var version = await SendAsync<ServerVersion>(HttpMethod.Get, "server/version", null, ct);
        var me = await SendAsync<Me>(HttpMethod.Get, "users/me", null, ct);
        return new PhotoServerStatus($"{version.Major}.{version.Minor}.{version.Patch}", me.Email, me.Name ?? "", me.IsAdmin);
    }

    /// <summary>Crea i tag che mancano (con i livelli sopra) e restituisce gli id.</summary>
    private async Task<List<string>> UpsertTagsAsync(IReadOnlyCollection<string> tags, CancellationToken ct) =>
        [.. (await SendAsync<List<Tag>>(HttpMethod.Put, "tags", new { tags }, ct)).Select(t => t.Id)];

    public async Task<LibraryFile?> OpenAsync(string photoId, PhotoSize size, CancellationToken ct = default)
    {
        var path = size switch
        {
            PhotoSize.Original => $"assets/{Uri.EscapeDataString(photoId)}/original",
            PhotoSize.Preview => $"assets/{Uri.EscapeDataString(photoId)}/thumbnail?size=preview",
            _ => $"assets/{Uri.EscapeDataString(photoId)}/thumbnail?size=thumbnail",
        };
        HttpResponseMessage response;
        // Il limite vale fino alle intestazioni: il file poi arriva con i suoi tempi (un video grande, un telefono lento).
        using var limit = CancellationTokenSource.CreateLinkedTokenSource(ct);
        limit.CancelAfter(options.Value.Timeout);
        try
        {
            response = await http.GetAsync(path, HttpCompletionOption.ResponseHeadersRead, limit.Token);
        }
        catch (Exception e) when (e is HttpRequestException || (e is OperationCanceledException && !ct.IsCancellationRequested))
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

    /// <summary>
    /// Chiamata a Immich entro <paramref name="timeout"/> (predefinito <see cref="PhotosOptions.Timeout"/>): il limite
    /// è per chiamata e non dell'HttpClient, perché i caricamenti ne hanno uno più lungo.
    /// </summary>
    private async Task<T> SendAsync<T>(HttpMethod method, string path, object? body, CancellationToken ct, TimeSpan? timeout = null)
    {
        using var limit = CancellationTokenSource.CreateLinkedTokenSource(ct);
        limit.CancelAfter(timeout ?? options.Value.Timeout);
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
            using var response = await http.SendAsync(request, limit.Token);
            if (!response.IsSuccessStatusCode)
                throw new PhotoLibraryUnavailableException($"Immich ha risposto {(int)response.StatusCode} a {method} {path.Split('?')[0]}");
            // Le modifiche rispondono 204 senza contenuto.
            if (response.StatusCode == HttpStatusCode.NoContent || response.Content.Headers.ContentLength == 0)
                return default!;
            return (await response.Content.ReadFromJsonAsync<T>(Json, limit.Token))!;
        }
        catch (Exception e) when (e is HttpRequestException or JsonException || (e is OperationCanceledException && !ct.IsCancellationRequested))
        {
            throw new PhotoLibraryUnavailableException("Immich non raggiungibile", e);
        }
    }

    private sealed record User(string Id, string Email);

    private sealed record Me(string Id, string Email, string? Name, bool IsAdmin);

    private sealed record ServerVersion(int Major, int Minor, int Patch);

    private sealed record AlbumUser(User User, string? Role);

    private sealed record Album(string Id, string? OwnerId, List<AlbumUser> AlbumUsers);

    private sealed record Upload(string Id, string? Status);

    private sealed record Tag(string Id, string Value);

    private sealed record Exif(double? Latitude, double? Longitude, int? ExifImageWidth, int? ExifImageHeight, string? Description);

    private sealed record Asset(string Id, string Type, DateTimeOffset? LocalDateTime, Exif? ExifInfo, string? OriginalFileName, string? OwnerId);

    private sealed record AssetPage(List<Asset> Items, string? NextPage);

    private sealed record SearchResult([property: JsonPropertyName("assets")] AssetPage Assets);
}
