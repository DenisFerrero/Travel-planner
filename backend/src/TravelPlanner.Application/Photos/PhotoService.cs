using System.Security.Cryptography;
using System.Text;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Places;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Photos;

public class PhotosOptions
{
    public const string SectionName = "Photos";

    /// <summary>Spento finché non si indica un'istanza Immich.</summary>
    public bool Enabled { get; set; }

    /// <summary>Indirizzo di Immich raggiungibile dall'API (es. http://immich-server:2283).</summary>
    public string BaseUrl { get; set; } = "";

    /// <summary>Indirizzo pubblico di Immich, per aprire l'album dal browser o dall'app Immich (predefinito: <see cref="BaseUrl"/>).</summary>
    public string? PublicUrl { get; set; }

    /// <summary>Chiave API dell'utente Immich di servizio che possiede gli album dei viaggi.</summary>
    public string ApiKey { get; set; } = "";

    public TimeSpan Timeout { get; set; } = TimeSpan.FromSeconds(30);

    public long MaxBytes { get; set; } = 25 * 1024 * 1024;

    /// <summary>Validità dei link alle miniature: lunga, così il telefono le tiene in cache.</summary>
    public TimeSpan LinkLifetime { get; set; } = TimeSpan.FromHours(12);

    /// <summary>Ogni quanto si ricontrolla con chi è condiviso l'album (partecipanti aggiunti nel frattempo).</summary>
    public TimeSpan ShareRefresh { get; set; } = TimeSpan.FromMinutes(10);
}

public enum PhotoSize
{
    Thumbnail,
    Preview,
    Original,
}

/// <summary>Foto o video dell'album. <see cref="LocalTakenAt"/>: ora locale dello scatto, come la legge Immich dai metadati.</summary>
public record LibraryPhoto(string Id, bool IsVideo, DateTime? LocalTakenAt, double? Latitude, double? Longitude, int? Width, int? Height, string? FileName);

public record LibraryFile(Stream Content, string ContentType);

/// <summary>Libreria di foto esterna (Immich nell'infrastruttura). Gli errori di rete arrivano come <see cref="PhotoLibraryUnavailableException"/>.</summary>
public interface IPhotoLibrary
{
    Task<string> CreateAlbumAsync(string name, string description, CancellationToken ct = default);

    /// <summary>Condivide l'album, in modifica, con gli utenti Immich che hanno queste email (gli altri si ignorano).</summary>
    Task ShareAlbumAsync(string albumId, IReadOnlyCollection<string> emails, CancellationToken ct = default);

    Task<IReadOnlyList<LibraryPhoto>> ListAsync(string albumId, CancellationToken ct = default);

    /// <summary>Carica il file e lo aggiunge all'album; restituisce l'id della foto (quella già presente se è un doppione).</summary>
    Task<string> UploadAsync(string albumId, Stream content, string fileName, DateTimeOffset modifiedAt, CancellationToken ct = default);

    Task<LibraryFile?> OpenAsync(string photoId, PhotoSize size, CancellationToken ct = default);
}

public class PhotoLibraryUnavailableException(string message, Exception? inner = null) : Exception(message, inner);

/// <summary>Foto dell'album con la giornata e la tappa in cui è stata scattata (dalla data e dalla posizione).</summary>
public record PhotoDto(
    string Id,
    bool IsVideo,
    DateTime? TakenAt,
    double? Latitude,
    double? Longitude,
    int? Width,
    int? Height,
    Guid? DayId,
    Guid? StopId,
    string ThumbnailUrl,
    string PreviewUrl,
    string OriginalUrl);

/// <summary><see cref="AlbumUrl"/>: l'album in Immich, nullo finché nessuno carica una foto.</summary>
public record TripPhotosDto(bool Available, string? AlbumUrl, long MaxBytes, List<PhotoDto> Photos);

/// <summary>
/// Foto del viaggio in un album Immich condiviso. L'album è dell'utente di servizio e viene condiviso con gli account
/// Immich dei partecipanti (stessa email), così le foto si vedono anche nelle app di Immich. L'app passa dall'API:
/// caricamenti con il token del viaggio, miniature con link firmati.
/// </summary>
public class PhotoService(
    IAppDbContext db,
    TripMutator mutator,
    IPhotoLibrary library,
    ISecretHasher signer,
    IMemoryCache cache,
    IOptions<PhotosOptions> options,
    TimeProvider clock,
    ILogger<PhotoService> logger)
{
    /// <summary>Distanza massima dalla tappa per attribuirle una foto.</summary>
    public const double StopRadiusMeters = 300;

    private const string Unreachable = "Il servizio delle foto non risponde. Riprova tra poco.";

    private static readonly HashSet<string> Extensions =
        [".jpg", ".jpeg", ".png", ".heic", ".heif", ".webp", ".gif", ".avif", ".dng", ".mp4", ".mov", ".m4v", ".3gp", ".webm"];

    public async Task<ServiceResult<TripPhotosDto>> ListAsync(Guid userId, Guid tripId, CancellationToken ct = default)
    {
        if (await mutator.GetRoleAsync(tripId, userId, ct) is null)
            return ServiceResult<TripPhotosDto>.NotFound();
        if (!options.Value.Enabled)
            return ServiceResult<TripPhotosDto>.Ok(new TripPhotosDto(false, null, 0, []));

        var trip = await db.Trips.AsNoTracking().Include(t => t.Days).ThenInclude(d => d.Stops).FirstAsync(t => t.Id == tripId, ct);
        if (trip.PhotoAlbumId is not { } albumId)
            return ServiceResult<TripPhotosDto>.Ok(new TripPhotosDto(true, null, options.Value.MaxBytes, []));
        try
        {
            await ShareIfDueAsync(trip.Id, albumId, ct);
            var photos = await library.ListAsync(albumId, ct);
            return ServiceResult<TripPhotosDto>.Ok(new TripPhotosDto(true, AlbumUrl(albumId), options.Value.MaxBytes, [.. Place(trip, photos)]));
        }
        catch (PhotoLibraryUnavailableException e)
        {
            logger.LogWarning(e, "Immich non disponibile per il viaggio {TripId}", tripId);
            return ServiceResult<TripPhotosDto>.Unavailable(Unreachable);
        }
    }

    /// <summary>Foto attive su questo server.</summary>
    public bool Enabled => options.Value.Enabled;

    /// <summary>
    /// Foto del viaggio per la pagina ricordo, senza controllo dell'utente (lo fa chi chiama). Null se le foto sono
    /// spente, se l'album non c'è ancora o se Immich non risponde: la pagina si mostra comunque, senza foto.
    /// </summary>
    public async Task<IReadOnlyList<PhotoDto>?> ListForMemoryAsync(Guid tripId, CancellationToken ct = default)
    {
        if (!options.Value.Enabled)
            return null;
        var trip = await db.Trips.AsNoTracking().Include(t => t.Days).ThenInclude(d => d.Stops).FirstOrDefaultAsync(t => t.Id == tripId, ct);
        if (trip?.PhotoAlbumId is not { } albumId)
            return null;
        try
        {
            return [.. Place(trip, await library.ListAsync(albumId, ct))];
        }
        catch (PhotoLibraryUnavailableException e)
        {
            logger.LogWarning(e, "Immich non disponibile per la pagina ricordo del viaggio {TripId}", tripId);
            return null;
        }
    }

    /// <summary>Tutti i partecipanti, anche in sola lettura, possono aggiungere foto: sono ricordi, non il programma.</summary>
    public async Task<ServiceResult<TripPhotosDto>> UploadAsync(Guid userId, Guid tripId, Stream content, string fileName, long length, DateTimeOffset? modifiedAt, CancellationToken ct = default)
    {
        if (await mutator.GetRoleAsync(tripId, userId, ct) is null)
            return ServiceResult<TripPhotosDto>.NotFound();
        if (!options.Value.Enabled)
            return ServiceResult<TripPhotosDto>.Conflict("Le foto non sono attive su questo server.");

        var errors = new ValidationErrors();
        errors.Require(length > 0 && length <= options.Value.MaxBytes, "file", $"La foto può pesare al massimo {options.Value.MaxBytes / 1024 / 1024} MB.");
        errors.Require(Extensions.Contains(Path.GetExtension(fileName).ToLowerInvariant()), "file", "Si possono caricare solo foto e video.");
        if (errors.Any)
            return ServiceResult<TripPhotosDto>.Invalid(errors.ToDictionary());

        try
        {
            var albumId = await AlbumAsync(tripId, ct);
            await library.UploadAsync(albumId, content, Path.GetFileName(fileName), modifiedAt ?? clock.GetUtcNow(), ct);
        }
        catch (PhotoLibraryUnavailableException e)
        {
            logger.LogWarning(e, "Caricamento su Immich non riuscito per il viaggio {TripId}", tripId);
            return ServiceResult<TripPhotosDto>.Unavailable(Unreachable);
        }
        return await ListAsync(userId, tripId, ct);
    }

    /// <summary>Miniatura, anteprima o originale con un link firmato (senza token: lo usano le immagini dell'app).</summary>
    public async Task<ServiceResult<LibraryFile>> OpenSignedAsync(Guid tripId, string photoId, PhotoSize size, long expires, string? signature, CancellationToken ct = default)
    {
        if (expires < clock.GetUtcNow().ToUnixTimeSeconds() || signature is null
            || !CryptographicOperations.FixedTimeEquals(Encoding.UTF8.GetBytes(Sign(tripId, photoId, size, expires)), Encoding.UTF8.GetBytes(signature)))
            return ServiceResult<LibraryFile>.NotFound();
        try
        {
            return await library.OpenAsync(photoId, size, ct) is { } file ? ServiceResult<LibraryFile>.Ok(file) : ServiceResult<LibraryFile>.NotFound();
        }
        catch (PhotoLibraryUnavailableException)
        {
            return ServiceResult<LibraryFile>.Unavailable(Unreachable);
        }
    }

    private async Task<string> AlbumAsync(Guid tripId, CancellationToken ct)
    {
        var trip = await db.Trips.AsNoTracking().Include(t => t.Members).ThenInclude(m => m.User).FirstAsync(t => t.Id == tripId, ct);
        if (trip.PhotoAlbumId is { } existing)
            return existing;

        var created = await library.CreateAlbumAsync(trip.Name, $"{trip.StartDate:yyyy-MM-dd} – {trip.EndDate:yyyy-MM-dd}", ct);
        // Due caricamenti insieme: vince il primo album salvato (l'altro resta vuoto in Immich).
        var saved = await db.Trips.Where(t => t.Id == tripId && t.PhotoAlbumId == null).ExecuteUpdateAsync(s => s.SetProperty(t => t.PhotoAlbumId, created), ct);
        var albumId = saved == 1 ? created : (await db.Trips.AsNoTracking().Where(t => t.Id == tripId).Select(t => t.PhotoAlbumId).FirstAsync(ct))!;
        var emails = trip.Members.Select(m => m.User.Email).ToList();
        await library.ShareAlbumAsync(albumId, emails, ct);
        cache.Set(ShareKey(tripId), SharedWith(emails), options.Value.ShareRefresh);
        return albumId;
    }

    /// <summary>
    /// I partecipanti aggiunti dopo la creazione dell'album lo ricevono alla prima lettura successiva. Con gli stessi
    /// partecipanti si ricondivide solo ogni <see cref="PhotosOptions.ShareRefresh"/>, per chi crea l'account Immich dopo.
    /// </summary>
    private async Task ShareIfDueAsync(Guid tripId, string albumId, CancellationToken ct)
    {
        var emails = await db.TripMembers.AsNoTracking().Where(m => m.TripId == tripId).Select(m => m.User.Email).ToListAsync(ct);
        if (cache.TryGetValue(ShareKey(tripId), out string? shared) && shared == SharedWith(emails))
            return;
        await library.ShareAlbumAsync(albumId, emails, ct);
        cache.Set(ShareKey(tripId), SharedWith(emails), options.Value.ShareRefresh);
    }

    private static string SharedWith(IEnumerable<string> emails) =>
        string.Join(',', emails.Select(e => e.ToLowerInvariant()).Order(StringComparer.Ordinal));

    private IEnumerable<PhotoDto> Place(Trip trip, IReadOnlyList<LibraryPhoto> photos)
    {
        var days = trip.Days.ToDictionary(d => d.Date);
        // Scadenza arrotondata: lo stesso link vale per ore e le immagini restano in cache.
        var lifetime = (long)options.Value.LinkLifetime.TotalSeconds;
        var expires = (clock.GetUtcNow().ToUnixTimeSeconds() / lifetime + 2) * lifetime;
        foreach (var p in photos.OrderBy(p => p.LocalTakenAt ?? DateTime.MaxValue).ThenBy(p => p.Id, StringComparer.Ordinal))
        {
            var day = p.LocalTakenAt is { } at && days.TryGetValue(DateOnly.FromDateTime(at), out var d) ? d : null;
            var stop = day is not null && p is { Latitude: { } lat, Longitude: { } lon }
                ? day.Stops
                    .Select(s => (Stop: s, Meters: GeoMath.DistanceMeters(lat, lon, s.Location.Y, s.Location.X)))
                    .Where(x => x.Meters <= StopRadiusMeters)
                    .OrderBy(x => x.Meters)
                    .Select(x => x.Stop)
                    .FirstOrDefault()
                : null;
            yield return new PhotoDto(p.Id, p.IsVideo, p.LocalTakenAt, p.Latitude, p.Longitude, p.Width, p.Height, day?.Id, stop?.Id,
                Url(trip.Id, p.Id, PhotoSize.Thumbnail, expires), Url(trip.Id, p.Id, PhotoSize.Preview, expires), Url(trip.Id, p.Id, PhotoSize.Original, expires));
        }
    }

    private string Url(Guid tripId, string photoId, PhotoSize size, long expires) =>
        $"/api/photos/{tripId}/{Uri.EscapeDataString(photoId)}/{size.ToString().ToLowerInvariant()}?expires={expires}&signature={Uri.EscapeDataString(Sign(tripId, photoId, size, expires))}";

    private string Sign(Guid tripId, string photoId, PhotoSize size, long expires) => signer.Hash($"photo:{tripId:N}:{photoId}:{size}:{expires}");

    private string AlbumUrl(string albumId) => $"{(options.Value.PublicUrl is { Length: > 0 } p ? p : options.Value.BaseUrl).TrimEnd('/')}/albums/{albumId}";

    private static string ShareKey(Guid tripId) => $"photos:shared:{tripId:N}";
}
