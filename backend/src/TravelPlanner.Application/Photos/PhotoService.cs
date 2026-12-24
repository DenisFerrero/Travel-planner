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

    /// <summary>Limite di ogni chiamata a Immich; un caricamento ha in più il tempo del file a 1 MB/s.</summary>
    public TimeSpan Timeout { get; set; } = TimeSpan.FromSeconds(30);

    /// <summary>Peso massimo di una foto.</summary>
    public long MaxBytes { get; set; } = 25 * 1024 * 1024;

    /// <summary>
    /// Peso massimo di un video in MB (<c>PHOTOS_MAX_VIDEO_MB</c> in produzione): 300 sono circa due minuti in Full HD
    /// dal telefono. Il file arriva su disco (cartella temporanea di ASP.NET, <c>ASPNETCORE_TEMP</c>), non in memoria,
    /// e da lì va a Immich.
    /// </summary>
    public int MaxVideoMegabytes { get; set; } = 300;

    public long MaxVideoBytes => MaxVideoMegabytes * 1024L * 1024;

    /// <summary>Il più grande dei due limiti: quello della richiesta di caricamento.</summary>
    public long MaxUploadBytes => Math.Max(MaxBytes, MaxVideoBytes);

    /// <summary>
    /// Validità dei link alle miniature: lunga, così il telefono e il browser le tengono in cache. Non dà accesso a
    /// chi esce dal viaggio: a ogni apertura si ricontrolla che chi ha ricevuto il link partecipi ancora.
    /// </summary>
    public TimeSpan LinkLifetime { get; set; } = TimeSpan.FromHours(12);


    /// <summary>Ogni quanto si ricontrolla con chi è condiviso l'album (partecipanti aggiunti nel frattempo).</summary>
    public TimeSpan ShareRefresh { get; set; } = TimeSpan.FromMinutes(10);

    /// <summary>
    /// Tempo che si lascia a Immich dopo un caricamento o una modifica di Travel Planner (lettura dei metadati e del
    /// file XMP, spostamento del file) prima di toccare di nuovo la stessa foto.
    /// </summary>
    public TimeSpan SettleTime { get; set; } = TimeSpan.FromMinutes(3);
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

    /// <summary>
    /// Condivide l'album, in modifica, con gli utenti Immich che hanno queste email (gli altri si ignorano) e lo toglie
    /// a chi non è tra loro (il proprietario resta).
    /// </summary>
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

    /// <summary>Toglie le foto dall'album senza eliminarle.</summary>
    Task RemoveFromAlbumAsync(string albumId, IReadOnlyCollection<string> photoIds, CancellationToken ct = default);

    /// <summary>Utenti Immich: id → email.</summary>
    Task<IReadOnlyDictionary<string, string>> UsersAsync(CancellationToken ct = default);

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

/// <summary>
/// <see cref="AlbumUrl"/>: l'album in Immich, nullo finché nessuno carica una foto. <see cref="MaxBytes"/> vale per le
/// foto, <see cref="MaxVideoBytes"/> per i video.
/// </summary>
public record TripPhotosDto(bool Available, string? AlbumUrl, long MaxBytes, List<PhotoDto> Photos, long MaxVideoBytes);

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

    private static readonly HashSet<string> VideoExtensions = [".mp4", ".mov", ".m4v", ".3gp", ".webm"];

    private static readonly HashSet<string> Extensions = [".jpg", ".jpeg", ".png", ".heic", ".heif", ".webp", ".gif", ".avif", ".dng", .. VideoExtensions];

    public async Task<ServiceResult<TripPhotosDto>> ListAsync(Guid userId, Guid tripId, CancellationToken ct = default)
    {
        if (await mutator.GetRoleAsync(tripId, userId, ct) is null)
            return ServiceResult<TripPhotosDto>.NotFound();
        if (!options.Value.Enabled)
            return ServiceResult<TripPhotosDto>.Ok(new TripPhotosDto(false, null, 0, [], 0));

        var trip = await db.Trips.AsNoTracking().Include(t => t.Days).ThenInclude(d => d.Stops).FirstAsync(t => t.Id == tripId, ct);
        if (trip.PhotoAlbumId is not { } albumId)
            return ServiceResult<TripPhotosDto>.Ok(new TripPhotosDto(true, null, options.Value.MaxBytes, [], options.Value.MaxVideoBytes));
        try
        {
            await ShareIfDueAsync(trip.Id, albumId, ct);
            var photos = await library.ListAsync(albumId, ct);
            var uploaders = await UploadersAsync(trip.Id, photos, ct);
            return ServiceResult<TripPhotosDto>.Ok(new TripPhotosDto(true, AlbumUrl(albumId), options.Value.MaxBytes, [.. Place(trip, photos, uploaders, userId)],
                options.Value.MaxVideoBytes));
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
        var extension = Path.GetExtension(fileName).ToLowerInvariant();
        var video = VideoExtensions.Contains(extension);
        var max = video ? options.Value.MaxVideoBytes : options.Value.MaxBytes;
        errors.Require(length > 0 && length <= max, "file",
            video ? $"Il video può pesare al massimo {max / 1024 / 1024} MB." : $"La foto può pesare al massimo {max / 1024 / 1024} MB.");
        errors.Require(Extensions.Contains(extension), "file", "Si possono caricare solo foto e video.");
        if (errors.Any)
            return ServiceResult<TripPhotosDto>.Invalid(errors.ToDictionary());

        // I metadati si leggono prima di inviare il file: serve uno stream che torni all'inizio. Quello del modulo lo è
        // già (ASP.NET lo tiene su disco); un altro si copia in un file temporaneo, mai in memoria (video grandi).
        await using var buffer = content.CanSeek ? null : TempFile.Create();
        if (buffer is not null)
        {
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
            var (photo, created) = await RememberAsync(trip.Id, upload.Id, userId, placement, ct);
            if (!upload.Duplicate)
                // Arrivano con il file XMP. Metterli anche via API farebbe rileggere i metadati mentre Immich legge
                // quelli del caricamento, e due letture insieme in Immich 3.4 possono perderli.
                await RememberAppliedAsync(photo, details.Description, string.Join('\n', details.Tags), ct);
            else if ((created || !Settling(photo)) && !await OthersFirstAsync(photo, ct))
                // Immich l'aveva già e non legge il file XMP nuovo: descrizione e tag via API (il resto ai ricontrolli).
                // Non se la stessa foto è appena stata caricata o modificata in questo viaggio: ci penseranno i giri.
                await ApplyAsync(photo, details, ct);
            // Si ricontrolla quando Immich ha finito di leggere i metadati.
            folders.CheckLater(tripId, delay: options.Value.SettleTime);
        }
        catch (PhotoLibraryUnavailableException e)
        {
            logger.LogWarning(e, "Caricamento su Immich non riuscito per il viaggio {TripId}", tripId);
            return ServiceResult<TripPhotosDto>.Unavailable(Unreachable);
        }
        return await ListAsync(userId, tripId, ct);
    }

    /// <summary>
    /// Allinea l'album al viaggio: con chi è condiviso (i partecipanti), nome dell'album (con lo spostamento dei file in Immich, se usa il modello di
    /// archiviazione con l'album) e descrizione e tag delle foto caricate da Travel Planner, quando cambiano i nomi
    /// del viaggio o delle tappe. Rimette descrizione e tag che Immich ha perso (vuota la descrizione, senza i tag del viaggio).
    /// Senza Immich o senza album non fa nulla; se Immich non risponde si riprova al giro successivo. Una foto appena
    /// caricata o modificata non si tocca per <see cref="PhotosOptions.SettleTime"/>: Immich la sta ancora elaborando
    /// e una seconda lettura dei metadati insieme alla prima li perderebbe. Restituisce tra quanto ricontrollare
    /// (null se non resta niente da fare).
    /// </summary>
    public async Task<TimeSpan?> SyncAsync(Guid tripId, CancellationToken ct = default)
    {
        if (!options.Value.Enabled)
            return null;
        var trip = await TripForMetadataAsync(tripId, ct);
        if (trip.PhotoAlbumId is not { } albumId)
            return null;
        // Partecipanti aggiunti o usciti dopo l'ultima condivisione.
        await ShareIfDueAsync(tripId, albumId, ct);

        var folder = TripFolders.FolderName(trip);
        var previous = trip.PhotoAlbumName;
        var renamed = previous != folder;
        var photos = await db.TripPhotos.AsNoTracking().Where(p => p.TripId == tripId).ToListAsync(ct);
        var settle = options.Value.SettleTime;
        TimeSpan? recheck = null;
        void CheckIn(TimeSpan delay) => recheck = recheck is { } r && r <= delay ? r : delay;
        if (renamed)
        {
            // Con l'album rinominato Immich sposta i file alla prossima lettura dei metadati di ogni foto, e ogni
            // modifica (anche eliminare un tag) ne fa una. Due letture insieme durante lo spostamento perdono
            // descrizione, tag e perfino la data dello scatto: in questo giro una sola per foto. Chi ha i tag del nome
            // di prima la fa con la loro eliminazione, le altre con una rilettura; descrizione e tag nuovi al
            // ricontrollo, con i file già al loro posto.
            // Eliminare i tag del nome di prima e rileggere tocca tutte le foto: si aspetta che Immich abbia finito con
            // quelle appena caricate o modificate.
            if (photos.Select(SettlingFor).Max() is { } busy)
                return busy;
            await library.RenameAlbumAsync(albumId, folder, ct);
            var hadPrevious = previous is null
                ? new HashSet<string>()
                : await library.TaggedAsync(albumId, PhotoMetadata.TripTag(previous), ct);
            if (previous is not null)
                await library.DeleteTagsAsync([PhotoMetadata.TripTag(previous)], ct);
            var inAlbum = (await library.ListAsync(albumId, ct)).Select(p => p.Id).ToHashSet();
            var others = photos.Select(p => p.AssetId).Where(id => inAlbum.Contains(id) && !hadPrevious.Contains(id)).ToList();
            if (others.Count > 0)
                await library.RefreshAsync(others, ct);
            var touched = photos.Where(p => inAlbum.Contains(p.AssetId)).Select(p => p.Id).ToList();
            await db.TripPhotos.Where(p => touched.Contains(p.Id)).ExecuteUpdateAsync(s => s.SetProperty(p => p.WrittenAt, clock.GetUtcNow()), ct);
            // Per ultimo: se il giro si interrompe, il successivo lo rifà tutto.
            await db.Trips.Where(t => t.Id == tripId).ExecuteUpdateAsync(s => s.SetProperty(t => t.PhotoAlbumName, folder), ct);
            return touched.Count > 0 ? settle : null;
        }

        // Una foto che sta anche in un altro viaggio ha i metadati di quello in cui è arrivata prima.
        var ids = photos.Select(p => p.AssetId).ToList();
        var twins = await db.TripPhotos.AsNoTracking().Where(p => ids.Contains(p.AssetId) && p.TripId != tripId).ToListAsync(ct);
        photos.RemoveAll(p => twins.Any(t => t.AssetId == p.AssetId && Before(t, p)));
        if (photos.Count == 0)
            return null;
        // Com'è davvero in Immich, che può aver perso quello che Travel Planner ha messo (vedi sopra).
        var actual = (await library.ListAsync(albumId, ct)).ToDictionary(p => p.Id);
        var tagged = await library.TaggedAsync(albumId, PhotoMetadata.TripTag(folder), ct);
        foreach (var photo in photos)
        {
            // Tolta dall'album o eliminata in Immich: non si tocca.
            if (!actual.TryGetValue(photo.AssetId, out var current))
                continue;
            // Immich sta ancora leggendo i metadati (caricamento o modifica recente): descrizione e tag possono
            // sembrare spariti, e toccarla ora sovrapporrebbe due letture. Al prossimo giro.
            if (SettlingFor(photo) is { } wait)
            {
                CheckIn(wait);
                continue;
            }
            // Si rimette quello che è sparito; una descrizione scritta a mano in Immich invece resta.
            if (!string.IsNullOrEmpty(photo.AppliedDescription) && string.IsNullOrEmpty(current.Description))
                photo.AppliedDescription = null;
            if (photo.AppliedTags is not null && !tagged.Contains(photo.AssetId))
                photo.AppliedTags = null;
            var placement = new Placement(photo.DayId, photo.StopId, photo.LocationDerived ? Derived.Marker : null);
            if (await ApplyAsync(photo, PhotoMetadata.Details(Context(trip, placement, photo.UploadedByUserId)), ct))
                CheckIn(settle);
            // Ultima, anche lei da sola nel giro: la posizione della tappa, se Immich ha perso quella ricavata.
            else if (photo.LocationDerived && current.Latitude is null
                && trip.Days.SelectMany(d => d.Stops).FirstOrDefault(s => s.Id == photo.StopId) is { } stop)
            {
                await library.SetLocationAsync(photo.AssetId, stop.Location.Y, stop.Location.X, ct);
                await db.TripPhotos.Where(p => p.Id == photo.Id).ExecuteUpdateAsync(s => s.SetProperty(p => p.WrittenAt, clock.GetUtcNow()), ct);
                CheckIn(settle);
            }
        }
        return recheck;
    }

    /// <summary>Quanto manca perché Immich abbia finito con l'ultima modifica di Travel Planner; null se ha finito.</summary>
    private TimeSpan? SettlingFor(TripPhoto photo) =>
        photo.WrittenAt is { } at && at + options.Value.SettleTime - clock.GetUtcNow() is { } left && left > TimeSpan.Zero ? left : null;

    private bool Settling(TripPhoto photo) => SettlingFor(photo) is not null;

    /// <summary>
    /// Miniatura, anteprima o originale con un link firmato (senza token: lo usano le immagini dell'app). Il link
    /// porta chi l'ha ricevuto: vale solo finché partecipa ancora al viaggio e ha l'account attivo.
    /// </summary>
    public async Task<ServiceResult<LibraryFile>> OpenSignedAsync(Guid tripId, string photoId, PhotoSize size, Guid userId, long expires, string? signature, CancellationToken ct = default)
    {
        if (expires < clock.GetUtcNow().ToUnixTimeSeconds() || signature is null
            || !CryptographicOperations.FixedTimeEquals(Encoding.UTF8.GetBytes(Sign(tripId, userId, photoId, size, expires)), Encoding.UTF8.GetBytes(signature))
            || !await mutator.StillMemberAsync(tripId, userId, ct))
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
        var emails = trip.Members.Where(m => m.User.IsActive).Select(m => m.User.Email).ToList();
        await library.ShareAlbumAsync(albumId, emails, ct);
        cache.Set(ShareKey(tripId), SharedWith(emails), options.Value.ShareRefresh);
        return albumId;
    }

    /// <summary>
    /// I partecipanti aggiunti dopo la creazione dell'album lo ricevono alla prima lettura o al primo allineamento
    /// successivo; a chi esce dal viaggio, o ha l'account bloccato, la condivisione si toglie allo stesso modo. Con gli stessi
    /// partecipanti si ricondivide solo ogni <see cref="PhotosOptions.ShareRefresh"/>, per chi crea l'account Immich dopo.
    /// </summary>
    private async Task ShareIfDueAsync(Guid tripId, string albumId, CancellationToken ct)
    {
        var emails = await db.TripMembers.AsNoTracking().Where(m => m.TripId == tripId && m.User.IsActive).Select(m => m.User.Email).ToListAsync(ct);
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
            .Include(t => t.Journeys).ThenInclude(j => j.Legs)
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

        var schedule = await dtos.DayAsync(day, trip.Lodgings, await JourneyContext.ForTripAsync(db, trip, ct), trip.TimeZone, callProviders: false, ct);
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

    /// <summary>La riga della foto nel viaggio e se è nuova.</summary>
    /// <summary>
    /// La stessa foto (stesso contenuto, quindi una sola in Immich) è già in un altro viaggio: descrizione, tag e
    /// posizione restano quelli di là, altrimenti chi la ricarica cambierebbe l'album di altri.
    /// </summary>
    private async Task<bool> OthersFirstAsync(TripPhoto photo, CancellationToken ct) =>
        (await db.TripPhotos.AsNoTracking().Where(p => p.AssetId == photo.AssetId && p.TripId != photo.TripId).ToListAsync(ct)).Any(p => Before(p, photo));

    private static bool Before(TripPhoto a, TripPhoto b) => a.CreatedAt != b.CreatedAt ? a.CreatedAt < b.CreatedAt : a.Id.CompareTo(b.Id) < 0;

    private async Task<(TripPhoto Photo, bool Created)> RememberAsync(Guid tripId, string assetId, Guid? userId, Placement placement, CancellationToken ct)
    {
        // Una foto già nell'album (stesso contenuto) resta di chi l'ha caricata per primo.
        if (await db.TripPhotos.FirstOrDefaultAsync(p => p.TripId == tripId && p.AssetId == assetId, ct) is { } existing)
            return (existing, false);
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
            return (await db.TripPhotos.FirstAsync(p => p.TripId == tripId && p.AssetId == assetId, ct), false);
        }
        return (photo, true);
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

    /// <summary>Metadati dati alla foto adesso (con il caricamento o con una modifica): da qui parte l'attesa di Immich.</summary>
    private async Task RememberAppliedAsync(TripPhoto photo, string? description, string tags, CancellationToken ct)
    {
        var now = clock.GetUtcNow();
        await db.TripPhotos.Where(p => p.Id == photo.Id)
            .ExecuteUpdateAsync(s => s.SetProperty(p => p.AppliedDescription, description).SetProperty(p => p.AppliedTags, tags).SetProperty(p => p.WrittenAt, now), ct);
        (photo.AppliedDescription, photo.AppliedTags, photo.WrittenAt) = (description, tags, now);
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

    private IEnumerable<PhotoDto> Place(Trip trip, IReadOnlyList<LibraryPhoto> photos, Uploaders uploaders, Guid userId)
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
                Url(trip.Id, userId, p.Id, PhotoSize.Thumbnail, expires), Url(trip.Id, userId, p.Id, PhotoSize.Preview, expires), Url(trip.Id, userId, p.Id, PhotoSize.Original, expires),
                uploadedBy, derived);
        }
    }

    private string Url(Guid tripId, Guid userId, string photoId, PhotoSize size, long expires) =>
        $"/api/photos/{tripId}/{Uri.EscapeDataString(photoId)}/{size.ToString().ToLowerInvariant()}?user={userId:N}&expires={expires}&signature={Uri.EscapeDataString(Sign(tripId, userId, photoId, size, expires))}";

    private string Sign(Guid tripId, Guid userId, string photoId, PhotoSize size, long expires) => signer.Hash($"photo:{tripId:N}:{userId:N}:{photoId}:{size}:{expires}");

    private string AlbumUrl(string albumId) => $"{(options.Value.PublicUrl is { Length: > 0 } p ? p : options.Value.BaseUrl).TrimEnd('/')}/albums/{albumId}";

    private static string ShareKey(Guid tripId) => $"photos:shared:{tripId:N}";
}
