using System.Security.Cryptography;
using System.Text;
using GeoTimeZone;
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

/// <summary>
/// Foto o video dell'album. <see cref="LocalTakenAt"/>: ora locale dello scatto, come la legge Immich dai metadati;
/// <see cref="OwnerId"/>: l'utente Immich proprietario (quello di servizio per le foto caricate da Travel Planner);
/// <see cref="Description"/>: la descrizione che ha ora in Immich.
/// </summary>
public record LibraryPhoto(string Id, bool IsVideo, DateTime? LocalTakenAt, double? Latitude, double? Longitude, int? Width, int? Height, string? FileName,
    string? OwnerId = null, string? Description = null);

public record LibraryFile(Stream Content, string ContentType);

/// <summary>Foto caricata: <see cref="Duplicate"/> se Immich l'aveva già (stesso contenuto) e restituisce quella.</summary>
public record LibraryUpload(string Id, bool Duplicate);

/// <summary>Libreria di foto esterna (Immich nell'infrastruttura). Gli errori di rete arrivano come <see cref="PhotoLibraryUnavailableException"/>.</summary>
public interface IPhotoLibrary
{
    Task<string> CreateAlbumAsync(string name, string description, CancellationToken ct = default);

    Task RenameAlbumAsync(string albumId, string name, CancellationToken ct = default);

    /// <summary>Condivide l'album, in modifica, con gli utenti Immich che hanno queste email (gli altri si ignorano).</summary>
    Task ShareAlbumAsync(string albumId, IReadOnlyCollection<string> emails, CancellationToken ct = default);

    Task<IReadOnlyList<LibraryPhoto>> ListAsync(string albumId, CancellationToken ct = default);

    /// <summary>
    /// Carica il file con il file XMP accanto (<paramref name="sidecarXmp"/>) e i metadati di Travel Planner, poi lo
    /// aggiunge all'album.
    /// </summary>
    Task<LibraryUpload> UploadAsync(string albumId, Stream content, string fileName, DateTimeOffset modifiedAt, string? sidecarXmp,
        IReadOnlyDictionary<string, object?>? metadata, CancellationToken ct = default);

    Task SetDescriptionAsync(string photoId, string description, CancellationToken ct = default);

    /// <summary>Posizione della foto (quella della tappa, per una foto senza GPS che Immich ha perso).</summary>
    Task SetLocationAsync(string photoId, double latitude, double longitude, CancellationToken ct = default);

    /// <summary>Aggiunge i tag (gerarchici con "/", creati se mancano).</summary>
    Task TagAsync(string photoId, IReadOnlyCollection<string> tags, CancellationToken ct = default);

    /// <summary>Toglie i tag dalla foto (i tag restano).</summary>
    Task UntagAsync(string photoId, IReadOnlyCollection<string> tags, CancellationToken ct = default);

    /// <summary>Foto dell'album che hanno il tag o uno sotto di lui.</summary>
    Task<IReadOnlySet<string>> TaggedAsync(string albumId, string tag, CancellationToken ct = default);

    /// <summary>Elimina i tag, con quelli sotto di loro, da tutte le foto.</summary>
    Task DeleteTagsAsync(IReadOnlyCollection<string> tags, CancellationToken ct = default);

    /// <summary>
    /// Rilegge i metadati: Immich riapplica il modello di archiviazione e sposta i file (es. album rinominato). Dopo
    /// una modifica di descrizione o tag lo fa già da sé.
    /// </summary>
    Task RefreshAsync(IReadOnlyCollection<string> photoIds, CancellationToken ct = default);

    /// <summary>Sposta le foto nel cestino dell'utente di servizio (Immich lo svuota da sé dopo qualche giorno).</summary>
    Task DeleteAsync(IReadOnlyCollection<string> photoIds, CancellationToken ct = default);

    /// <summary>Utenti Immich: id → email.</summary>
    Task<IReadOnlyDictionary<string, string>> UsersAsync(CancellationToken ct = default);

    /// <summary>Id dell'utente di servizio.</summary>
    Task<string> OwnUserIdAsync(CancellationToken ct = default);

    /// <summary>Versione di Immich e utente di servizio, per la pagina Stato del sistema.</summary>
    Task<PhotoServerStatus> ServerStatusAsync(CancellationToken ct = default);

    Task<LibraryFile?> OpenAsync(string photoId, PhotoSize size, CancellationToken ct = default);
}

/// <summary>Versione di Immich (es. "3.4.2") e utente di servizio a cui appartengono gli album dei viaggi.</summary>
public record PhotoServerStatus(string Version, string UserEmail, string UserName, bool UserIsAdmin);

public class PhotoLibraryUnavailableException(string message, Exception? inner = null) : Exception(message, inner);

/// <summary>
/// Foto dell'album con la giornata e la tappa in cui è stata scattata (dalla data e dalla posizione), chi l'ha
/// caricata (null se non si sa) e se la posizione è quella della tappa.
/// </summary>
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
    string OriginalUrl,
    Guid? UploadedByUserId = null,
    bool LocationDerived = false);

/// <summary><see cref="AlbumUrl"/>: l'album in Immich, nullo finché nessuno carica una foto.</summary>
/// <summary>Foto da mettere nell'archivio dei dati personali, con il suo file XMP.</summary>
public record ExportedPhoto(Guid TripId, string AssetId, string FileName, string Xmp);

public record TripPhotosDto(bool Available, string? AlbumUrl, long MaxBytes, List<PhotoDto> Photos);

/// <summary>
/// Foto del viaggio in un album Immich condiviso. L'album è dell'utente di servizio e viene condiviso con gli account
/// Immich dei partecipanti (stessa email), così le foto si vedono anche nelle app di Immich. L'app passa dall'API:
/// caricamenti con il token del viaggio, miniature con link firmati. L'album si chiama come la cartella del viaggio
/// (<see cref="TripFolders"/>); ogni foto caricata ha descrizione, tag e file XMP (<see cref="PhotoMetadata"/>).
/// </summary>
public class PhotoService(
    IAppDbContext db,
    TripMutator mutator,
    TripDtoBuilder dtos,
    IPhotoLibrary library,
    IMediaMetadataReader reader,
    TripFolderQueue folders,
    ISecretHasher signer,
    IMemoryCache cache,
    IOptions<PhotosOptions> options,
    TimeProvider clock,
    ILogger<PhotoService> logger)
{
    /// <summary>Distanza massima dalla tappa per attribuirle una foto.</summary>
    public const double StopRadiusMeters = 300;

    /// <summary>Una foto senza GPS va sulla tappa se è stata scattata durante la visita, con questo margine.</summary>
    public static readonly TimeSpan VisitMargin = TimeSpan.FromMinutes(15);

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
            var uploaders = await UploadersAsync(trip.Id, photos, ct);
            return ServiceResult<TripPhotosDto>.Ok(new TripPhotosDto(true, AlbumUrl(albumId), options.Value.MaxBytes, [.. Place(trip, photos, uploaders)]));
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
            return [.. Place(trip, await library.ListAsync(albumId, ct), Uploaders.None)];
        }
        catch (PhotoLibraryUnavailableException e)
        {
            logger.LogWarning(e, "Immich non disponibile per la pagina ricordo del viaggio {TripId}", tripId);
            return null;
        }
    }

    /// <summary>
    /// Tutti i partecipanti, anche in sola lettura, possono aggiungere foto: sono ricordi, non il programma. Prima del
    /// caricamento si leggono data e posizione dello scatto, per dare alla foto giornata, tappa e metadati.
    /// </summary>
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

        if (!content.CanSeek)
        {
            var buffer = new MemoryStream();
            await content.CopyToAsync(buffer, ct);
            buffer.Position = 0;
            content = buffer;
        }
        var media = reader.Read(content, fileName);
        var trip = await TripForMetadataAsync(tripId, ct);
        var placement = await PlaceUploadAsync(trip, media, ct);
        var context = Context(trip, placement, userId);
        var details = PhotoMetadata.Details(context);

        try
        {
            var albumId = await AlbumAsync(tripId, ct);
            var upload = await library.UploadAsync(albumId, content, Path.GetFileName(fileName), modifiedAt ?? clock.GetUtcNow(),
                PhotoMetadata.Xmp(context, details), PhotoMetadata.ImmichMetadata(context), ct);
            var photo = await RememberAsync(trip.Id, upload.Id, userId, placement, ct);
            if (upload.Duplicate)
                // Immich l'aveva già e non legge il file XMP nuovo: descrizione e tag via API (il resto ai ricontrolli).
                await ApplyAsync(photo, details, ct);
            else
                // Arrivano con il file XMP. Metterli anche via API farebbe rileggere i metadati mentre Immich legge
                // quelli del caricamento, e due letture insieme in Immich 3.4 possono perderli.
                await RememberAppliedAsync(photo, details.Description, string.Join('\n', details.Tags), ct);
            // Si ricontrolla poco dopo, quando Immich ha finito di leggere i metadati.
            folders.CheckLater(tripId);
        }
        catch (PhotoLibraryUnavailableException e)
        {
            logger.LogWarning(e, "Caricamento su Immich non riuscito per il viaggio {TripId}", tripId);
            return ServiceResult<TripPhotosDto>.Unavailable(Unreachable);
        }
        return await ListAsync(userId, tripId, ct);
    }

    /// <summary>
    /// Allinea l'album al viaggio: nome dell'album (con lo spostamento dei file in Immich, se usa il modello di
    /// archiviazione con l'album) e descrizione e tag delle foto caricate da Travel Planner, quando cambiano i nomi
    /// del viaggio o delle tappe. La prima volta adotta anche le foto caricate prima che Travel Planner le
    /// ricordasse. Rimette descrizione e tag che Immich ha perso (vuota la descrizione, senza i tag del viaggio).
    /// Senza Immich o senza album non fa nulla; se Immich non risponde si riprova al giro successivo. Restituisce se
    /// ha cambiato qualcosa nelle foto (da ricontrollare poco dopo: Immich applica le modifiche in background).
    /// </summary>
    public async Task<bool> SyncAsync(Guid tripId, CancellationToken ct = default)
    {
        if (!options.Value.Enabled)
            return false;
        var trip = await TripForMetadataAsync(tripId, ct);
        if (trip.PhotoAlbumId is not { } albumId)
            return false;

        var folder = TripFolders.FolderName(trip);
        var previous = trip.PhotoAlbumName;
        var renamed = previous != folder;
        if (renamed)
        {
            await library.RenameAlbumAsync(albumId, folder, ct);
            if (previous is null)
                await AdoptAsync(trip, albumId, ct);
        }

        var photos = await db.TripPhotos.AsNoTracking().Where(p => p.TripId == tripId).ToListAsync(ct);
        var changed = false;
        if (renamed)
        {
            // Con l'album rinominato Immich sposta i file alla prossima lettura dei metadati di ogni foto, e ogni
            // modifica (anche eliminare un tag) ne fa una. Due letture insieme durante lo spostamento perdono
            // descrizione, tag e perfino la data dello scatto: in questo giro una sola per foto. Chi ha i tag del nome
            // di prima la fa con la loro eliminazione, le altre con una rilettura; descrizione e tag nuovi al
            // ricontrollo, con i file già al loro posto.
            var hadPrevious = previous is null
                ? new HashSet<string>()
                : await library.TaggedAsync(albumId, PhotoMetadata.TripTag(previous), ct);
            if (previous is not null)
                await library.DeleteTagsAsync([PhotoMetadata.TripTag(previous)], ct);
            var inAlbum = (await library.ListAsync(albumId, ct)).Select(p => p.Id).ToHashSet();
            var others = photos.Select(p => p.AssetId).Where(id => inAlbum.Contains(id) && !hadPrevious.Contains(id)).ToList();
            if (others.Count > 0)
                await library.RefreshAsync(others, ct);
            changed = photos.Any(p => inAlbum.Contains(p.AssetId));
            // Per ultimo: se il giro si interrompe, il successivo lo rifà tutto.
            await db.Trips.Where(t => t.Id == tripId).ExecuteUpdateAsync(s => s.SetProperty(t => t.PhotoAlbumName, folder), ct);
            return changed;
        }

        if (photos.Count == 0)
            return false;
        // Com'è davvero in Immich, che può aver perso quello che Travel Planner ha messo (vedi sopra).
        var actual = (await library.ListAsync(albumId, ct)).ToDictionary(p => p.Id);
        var tagged = await library.TaggedAsync(albumId, PhotoMetadata.TripTag(folder), ct);
        foreach (var photo in photos)
        {
            // Tolta dall'album o eliminata in Immich: non si tocca.
            if (!actual.TryGetValue(photo.AssetId, out var current))
                continue;
            // Si rimette quello che è sparito; una descrizione scritta a mano in Immich invece resta.
            if (!string.IsNullOrEmpty(photo.AppliedDescription) && string.IsNullOrEmpty(current.Description))
                photo.AppliedDescription = null;
            if (photo.AppliedTags is not null && !tagged.Contains(photo.AssetId))
                photo.AppliedTags = null;
            var placement = new Placement(photo.DayId, photo.StopId, photo.LocationDerived ? Derived.Marker : null);
            if (await ApplyAsync(photo, PhotoMetadata.Details(Context(trip, placement, photo.UploadedByUserId)), ct))
                changed = true;
            // Ultima, anche lei da sola nel giro: la posizione della tappa, se Immich ha perso quella ricavata.
            else if (photo.LocationDerived && current.Latitude is null
                && trip.Days.SelectMany(d => d.Stops).FirstOrDefault(s => s.Id == photo.StopId) is { } stop)
            {
                await library.SetLocationAsync(photo.AssetId, stop.Location.Y, stop.Location.X, ct);
                changed = true;
            }
        }
        return changed;
    }

    /// <summary>
    /// Foto caricate dalla persona nei suoi viaggi, per l'esportazione dei dati: nome del file in Immich e file XMP con i
    /// metadati di Travel Planner. Null se Immich non è attivo; le foto tolte dall'album in Immich non ci sono.
    /// </summary>
    public async Task<List<ExportedPhoto>?> UploadedByAsync(Guid userId, CancellationToken ct = default)
    {
        if (!options.Value.Enabled)
            return null;
        var photos = await db.TripPhotos.AsNoTracking()
            .Where(p => p.UploadedByUserId == userId && db.TripMembers.Any(m => m.TripId == p.TripId && m.UserId == userId))
            .OrderBy(p => p.CreatedAt)
            .ToListAsync(ct);
        var result = new List<ExportedPhoto>();
        foreach (var group in photos.GroupBy(p => p.TripId))
        {
            var trip = await TripForMetadataAsync(group.Key, ct);
            if (trip.PhotoAlbumId is not { } albumId)
                continue;
            var inAlbum = (await library.ListAsync(albumId, ct)).ToDictionary(p => p.Id);
            foreach (var photo in group)
            {
                if (!inAlbum.TryGetValue(photo.AssetId, out var current))
                    continue;
                var context = Context(trip, new Placement(photo.DayId, photo.StopId, photo.LocationDerived ? Derived.Marker : null), userId);
                result.Add(new ExportedPhoto(trip.Id, photo.AssetId, current.FileName ?? photo.AssetId, PhotoMetadata.Xmp(context, PhotoMetadata.Details(context))));
            }
        }
        return result;
    }

    /// <summary>Originale della foto per l'esportazione, null se non c'è più.</summary>
    public Task<LibraryFile?> OpenOriginalAsync(string assetId, CancellationToken ct = default) => library.OpenAsync(assetId, PhotoSize.Original, ct);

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

        var name = TripFolders.FolderName(trip);
        var created = await library.CreateAlbumAsync(name, $"{trip.StartDate:yyyy-MM-dd} – {trip.EndDate:yyyy-MM-dd}", ct);
        // Due caricamenti insieme: vince il primo album salvato (l'altro resta vuoto in Immich).
        var saved = await db.Trips.Where(t => t.Id == tripId && t.PhotoAlbumId == null)
            .ExecuteUpdateAsync(s => s.SetProperty(t => t.PhotoAlbumId, created).SetProperty(t => t.PhotoAlbumName, name), ct);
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

    /// <summary>Viaggio con giornate, tappe, pernottamenti, spostamenti e partecipanti: serve per giornata, tappa e nomi.</summary>
    private Task<Trip> TripForMetadataAsync(Guid tripId, CancellationToken ct) =>
        db.Trips.AsNoTracking()
            .Include(t => t.Days).ThenInclude(d => d.Stops)
            .Include(t => t.Lodgings)
            .Include(t => t.Transfers)
            .Include(t => t.Members).ThenInclude(m => m.User)
            .FirstAsync(t => t.Id == tripId, ct);

    /// <summary>Giornata e tappa di una foto; <see cref="Derived"/> se la posizione viene dalla tappa.</summary>
    private sealed record Placement(Guid? DayId, Guid? StopId, DerivedLocation? Derived);

    private static class Derived
    {
        /// <summary>Per ricalcolare i metadati basta sapere che la posizione è ricavata, non le coordinate.</summary>
        public static readonly DerivedLocation Marker = new(0, 0, default, default);
    }

    /// <summary>
    /// Giornata dalla data dello scatto; tappa dalla posizione (entro <see cref="StopRadiusMeters"/>) oppure, per le
    /// foto senza GPS, dall'ora: durante la visita prevista dal programma, con <see cref="VisitMargin"/> di margine.
    /// In quel caso la foto prende la posizione della tappa.
    /// </summary>
    private async Task<Placement> PlaceUploadAsync(Trip trip, MediaMetadata media, CancellationToken ct)
    {
        if (media.LocalTakenAt is not { } taken || trip.Days.FirstOrDefault(d => d.Date == DateOnly.FromDateTime(taken)) is not { } day)
            return new Placement(null, null, null);
        if (media.HasLocation)
            return new Placement(day.Id, NearestStop(day, media.Latitude!.Value, media.Longitude!.Value)?.Id, null);

        var schedule = await dtos.DayAsync(day, trip.Lodgings, trip.Transfers, trip.TimeZone, callProviders: false, ct);
        var minute = taken.TimeOfDay.TotalMinutes;
        var margin = VisitMargin.TotalMinutes;
        var stop = schedule.Stops
            .Where(s => minute >= s.ArrivalMinute - margin && minute <= s.DepartureMinute + margin)
            .OrderBy(s => Math.Abs(minute - (s.ArrivalMinute + s.DepartureMinute) / 2.0))
            .FirstOrDefault();
        if (stop is null)
            return new Placement(day.Id, null, null);
        // Con il fuso indicato nel file Immich non sposta l'ora; altrimenti serve quello del luogo (vedi PhotoMetadata.Xmp).
        var zone = Zone(TimeZoneLookup.GetTimeZone(stop.Latitude, stop.Longitude).Result) ?? Zone(trip.TimeZone) ?? TimeZoneInfo.Utc;
        return new Placement(day.Id, stop.Id, new DerivedLocation(stop.Latitude, stop.Longitude, taken, zone.GetUtcOffset(taken)));
    }

    private static TimeZoneInfo? Zone(string id)
    {
        try
        {
            return TimeZoneInfo.FindSystemTimeZoneById(id);
        }
        catch (Exception e) when (e is TimeZoneNotFoundException or InvalidTimeZoneException)
        {
            return null;
        }
    }

    private static Stop? NearestStop(TripDay day, double latitude, double longitude) =>
        day.Stops
            .Select(s => (Stop: s, Meters: GeoMath.DistanceMeters(latitude, longitude, s.Location.Y, s.Location.X)))
            .Where(x => x.Meters <= StopRadiusMeters)
            .OrderBy(x => x.Meters)
            .Select(x => x.Stop)
            .FirstOrDefault();

    /// <summary>Lingua dei metadati: quella di chi ha creato il viaggio, uguale per tutte le sue foto.</summary>
    private static PhotoContext Context(Trip trip, Placement placement, Guid? uploadedBy)
    {
        var day = trip.Days.FirstOrDefault(d => d.Id == placement.DayId);
        var stop = day?.Stops.FirstOrDefault(s => s.Id == placement.StopId);
        var owner = trip.Members.Where(m => m.Role == TripRole.Owner).Select(m => m.User).FirstOrDefault();
        var uploader = trip.Members.FirstOrDefault(m => m.UserId == uploadedBy)?.User;
        return new PhotoContext(trip.Id, trip.Number, trip.Name, day?.Id, day?.Date, stop?.Id, stop?.Name, uploadedBy,
            uploader?.DisplayName, placement.Derived, owner?.Locale ?? "it");
    }

    private async Task<TripPhoto> RememberAsync(Guid tripId, string assetId, Guid? userId, Placement placement, CancellationToken ct)
    {
        // Una foto già nell'album (stesso contenuto) resta di chi l'ha caricata per primo.
        if (await db.TripPhotos.FirstOrDefaultAsync(p => p.TripId == tripId && p.AssetId == assetId, ct) is { } existing)
            return existing;
        var photo = new TripPhoto
        {
            TripId = tripId,
            AssetId = assetId,
            UploadedByUserId = userId,
            DayId = placement.DayId,
            StopId = placement.StopId,
            LocationDerived = placement.Derived is not null,
            CreatedAt = clock.GetUtcNow(),
        };
        db.TripPhotos.Add(photo);
        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException)
        {
            // Lo stesso file caricato due volte insieme: vale la riga dell'altro caricamento.
            db.ChangeTracker.Clear();
            return await db.TripPhotos.FirstAsync(p => p.TripId == tripId && p.AssetId == assetId, ct);
        }
        return photo;
    }

    /// <summary>
    /// Descrizione e tag in Immich, una modifica per giro: ognuna fa riscrivere il file XMP e rileggere i metadati, e
    /// due letture insieme in Immich 3.4 possono perdere descrizione, tag e data dello scatto. Prima i tag che mancano,
    /// poi quelli che non valgono più (uno alla volta; se esistono ancora: quelli del nome di prima del viaggio li ha
    /// già eliminati <see cref="SyncAsync"/>), poi la descrizione; il resto ai ricontrolli. Restituisce se ha cambiato
    /// qualcosa.
    /// </summary>
    private async Task<bool> ApplyAsync(TripPhoto photo, PhotoDetails details, CancellationToken ct)
    {
        var applied = photo.AppliedTags?.Split('\n').ToList() ?? [];
        if (details.Tags.Except(applied).ToList() is { Count: > 0 } missing)
        {
            await library.TagAsync(photo.AssetId, missing, ct);
            await RememberAppliedAsync(photo, photo.AppliedDescription, string.Join('\n', applied.Concat(missing)), ct);
            return true;
        }
        if (applied.Except(details.Tags).FirstOrDefault() is { } stale)
        {
            await library.UntagAsync(photo.AssetId, [stale], ct);
            await RememberAppliedAsync(photo, photo.AppliedDescription, string.Join('\n', applied.Where(t => t != stale)), ct);
            return true;
        }
        if (photo.AppliedDescription != details.Description)
        {
            await library.SetDescriptionAsync(photo.AssetId, details.Description, ct);
            await RememberAppliedAsync(photo, details.Description, photo.AppliedTags ?? "", ct);
            return true;
        }
        return false;
    }

    private async Task RememberAppliedAsync(TripPhoto photo, string? description, string tags, CancellationToken ct)
    {
        await db.TripPhotos.Where(p => p.Id == photo.Id)
            .ExecuteUpdateAsync(s => s.SetProperty(p => p.AppliedDescription, description).SetProperty(p => p.AppliedTags, tags), ct);
        (photo.AppliedDescription, photo.AppliedTags) = (description, tags);
    }

    /// <summary>
    /// Foto dell'album caricate da Travel Planner prima che le ricordasse (proprietario l'utente di servizio): da qui
    /// in poi hanno anche loro descrizione e tag. Chi le aveva caricate non si sa più.
    /// </summary>
    private async Task AdoptAsync(Trip trip, string albumId, CancellationToken ct)
    {
        var own = await library.OwnUserIdAsync(ct);
        var known = (await db.TripPhotos.Where(p => p.TripId == trip.Id).Select(p => p.AssetId).ToListAsync(ct)).ToHashSet();
        foreach (var photo in (await library.ListAsync(albumId, ct)).Where(p => p.OwnerId == own && !known.Contains(p.Id)))
        {
            var day = photo.LocalTakenAt is { } at ? trip.Days.FirstOrDefault(d => d.Date == DateOnly.FromDateTime(at)) : null;
            var stop = day is not null && photo is { Latitude: { } lat, Longitude: { } lon } ? NearestStop(day, lat, lon) : null;
            await RememberAsync(trip.Id, photo.Id, null, new Placement(day?.Id, stop?.Id, null), ct);
        }
    }

    /// <summary>Chi ha caricato le foto: da Travel Planner, oppure il proprietario Immich (un partecipante, per email).</summary>
    private sealed record Uploaders(IReadOnlyDictionary<string, TripPhoto> Photos, IReadOnlyDictionary<string, Guid> ByImmichUser)
    {
        public static readonly Uploaders None = new(new Dictionary<string, TripPhoto>(), new Dictionary<string, Guid>());

        public (Guid? UserId, bool Derived) Of(LibraryPhoto photo) =>
            Photos.TryGetValue(photo.Id, out var known)
                ? (known.UploadedByUserId, known.LocationDerived)
                : (photo.OwnerId is { } owner && ByImmichUser.TryGetValue(owner, out var member) ? member : null, false);
    }

    private async Task<Uploaders> UploadersAsync(Guid tripId, IReadOnlyList<LibraryPhoto> photos, CancellationToken ct)
    {
        var known = await db.TripPhotos.AsNoTracking().Where(p => p.TripId == tripId).ToDictionaryAsync(p => p.AssetId, ct);
        var byImmichUser = new Dictionary<string, Guid>();
        if (photos.Any(p => !known.ContainsKey(p.Id) && p.OwnerId is not null))
        {
            var users = await cache.GetOrCreateAsync("photos:users", entry =>
            {
                entry.AbsoluteExpirationRelativeToNow = options.Value.ShareRefresh;
                return library.UsersAsync(ct);
            }) ?? new Dictionary<string, string>();
            var members = await db.TripMembers.AsNoTracking().Where(m => m.TripId == tripId)
                .Select(m => new { m.UserId, m.User.Email }).ToListAsync(ct);
            foreach (var (immichId, email) in users)
                if (members.FirstOrDefault(m => string.Equals(m.Email, email, StringComparison.OrdinalIgnoreCase)) is { } member)
                    byImmichUser[immichId] = member.UserId;
        }
        return new Uploaders(known, byImmichUser);
    }

    private IEnumerable<PhotoDto> Place(Trip trip, IReadOnlyList<LibraryPhoto> photos, Uploaders uploaders)
    {
        var days = trip.Days.ToDictionary(d => d.Date);
        // Scadenza arrotondata: lo stesso link vale per ore e le immagini restano in cache.
        var lifetime = (long)options.Value.LinkLifetime.TotalSeconds;
        var expires = (clock.GetUtcNow().ToUnixTimeSeconds() / lifetime + 2) * lifetime;
        foreach (var p in photos.OrderBy(p => p.LocalTakenAt ?? DateTime.MaxValue).ThenBy(p => p.Id, StringComparer.Ordinal))
        {
            var day = p.LocalTakenAt is { } at && days.TryGetValue(DateOnly.FromDateTime(at), out var d) ? d : null;
            var stop = day is not null && p is { Latitude: { } lat, Longitude: { } lon } ? NearestStop(day, lat, lon) : null;
            var (uploadedBy, derived) = uploaders.Of(p);
            yield return new PhotoDto(p.Id, p.IsVideo, p.LocalTakenAt, p.Latitude, p.Longitude, p.Width, p.Height, day?.Id, stop?.Id,
                Url(trip.Id, p.Id, PhotoSize.Thumbnail, expires), Url(trip.Id, p.Id, PhotoSize.Preview, expires), Url(trip.Id, p.Id, PhotoSize.Original, expires),
                uploadedBy, derived);
        }
    }

    private string Url(Guid tripId, string photoId, PhotoSize size, long expires) =>
        $"/api/photos/{tripId}/{Uri.EscapeDataString(photoId)}/{size.ToString().ToLowerInvariant()}?expires={expires}&signature={Uri.EscapeDataString(Sign(tripId, photoId, size, expires))}";

    private string Sign(Guid tripId, string photoId, PhotoSize size, long expires) => signer.Hash($"photo:{tripId:N}:{photoId}:{size}:{expires}");

    private string AlbumUrl(string albumId) => $"{(options.Value.PublicUrl is { Length: > 0 } p ? p : options.Value.BaseUrl).TrimEnd('/')}/albums/{albumId}";

    private static string ShareKey(Guid tripId) => $"photos:shared:{tripId:N}";
}
