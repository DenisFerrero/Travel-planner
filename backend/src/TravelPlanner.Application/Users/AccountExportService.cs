using System.IO.Compression;
using System.Security.Cryptography;
using System.Text;
using System.Text.Encodings.Web;
using System.Text.Json;
using System.Text.Json.Serialization;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Exports;
using TravelPlanner.Application.Photos;
using TravelPlanner.Application.Places;
using TravelPlanner.Application.Trips;

namespace TravelPlanner.Application.Users;

/// <summary>Archivio pronto da scaricare: di chi è e con che nome si salva.</summary>
public record AccountArchive(Guid UserId, string FileName);

/// <summary>
/// "Esporta i miei dati": un archivio ZIP con i dati della persona in JSON leggibile (profilo, luoghi e raccolte, liste
/// modello, notifiche, i viaggi a cui partecipa con giornate, tappe, spese, liste, diario) e i file che ha caricato lei:
/// scontrini e documenti nelle cartelle del viaggio, e le foto originali da Immich con il loro file XMP.
/// L'archivio si scrive mentre si scarica (niente file temporanei sul server) da un link firmato che scade presto.
/// </summary>
public class AccountExportService(
    IAppDbContext db,
    ISecretHasher signer,
    TripService trips,
    TripDtoBuilder dtos,
    PlaceService places,
    CollectionService collections,
    ChecklistTemplateService templates,
    PhotoService photos,
    IFileStorage storage,
    TimeProvider clock,
    ILogger<AccountExportService> logger)
{
    public static readonly TimeSpan LinkLifetime = TimeSpan.FromMinutes(30);

    /// <summary>Cartella delle foto dentro quella del viaggio (accanto a Receipt e Documents).</summary>
    public const string PhotosFolder = "Album";

    private static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web)
    {
        WriteIndented = true,
        // Lettere accentate e simboli scritti così come sono: il file si legge anche a mano.
        Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping,
        Converters = { new JsonStringEnumConverter() },
    };

    public async Task<ExportLinkDto?> CreateLinkAsync(Guid userId, CancellationToken ct = default)
    {
        if (!await db.Users.AnyAsync(u => u.Id == userId && u.IsActive && u.DeletedAt == null, ct))
            return null;
        var expires = clock.GetUtcNow().Add(LinkLifetime).ToUnixTimeSeconds();
        var url = $"/api/me/export/{userId}?expires={expires}&signature={Uri.EscapeDataString(Sign(userId, expires))}";
        return new ExportLinkDto(url, DateTimeOffset.FromUnixTimeSeconds(expires));
    }

    /// <summary>Controlla il link: scaduto, alterato o di un account non più attivo = non trovato.</summary>
    public async Task<ServiceResult<AccountArchive>> OpenSignedAsync(Guid userId, long expires, string? signature, CancellationToken ct = default)
    {
        if (expires < clock.GetUtcNow().ToUnixTimeSeconds() || signature is null
            || !CryptographicOperations.FixedTimeEquals(Encoding.UTF8.GetBytes(Sign(userId, expires)), Encoding.UTF8.GetBytes(signature)))
            return ServiceResult<AccountArchive>.NotFound();
        var user = await db.Users.AsNoTracking().FirstOrDefaultAsync(u => u.Id == userId && u.IsActive && u.DeletedAt == null, ct);
        if (user is null)
            return ServiceResult<AccountArchive>.NotFound();
        var date = clock.GetUtcNow().ToString("yyyy-MM-dd");
        return ServiceResult<AccountArchive>.Ok(new AccountArchive(userId, $"travel-planner-{TripExportService.FileName(user.DisplayName)}-{date}.zip"));
    }

    /// <summary>Scrive l'archivio. Un file che non si riesce a leggere si salta e si elenca nel file di istruzioni.</summary>
    public async Task WriteAsync(Guid userId, Stream output, CancellationToken ct = default)
    {
        var user = await db.Users.AsNoTracking().FirstAsync(u => u.Id == userId, ct);
        var texts = ArchiveTexts.For(user.Locale);
        var missing = new List<string>();
        var names = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

        await using var zip = await ZipArchive.CreateAsync(output, ZipArchiveMode.Create, leaveOpen: true, entryNameEncoding: Encoding.UTF8, ct);

        async Task WriteJson(string name, object value)
        {
            var entry = zip.CreateEntry(Unique(names, name), CompressionLevel.Optimal);
            await using var stream = await entry.OpenAsync(ct);
            await JsonSerializer.SerializeAsync(stream, value, Json, ct);
        }

        // Restituisce il nome usato (con "(2)" se ce n'era già uno uguale).
        async Task<string> WriteFile(string name, Stream content)
        {
            name = Unique(names, name);
            // Foto e PDF sono già compressi: si salvano così come sono.
            var entry = zip.CreateEntry(name, CompressionLevel.NoCompression);
            await using var stream = await entry.OpenAsync(ct);
            await content.CopyToAsync(stream, ct);
            return name;
        }

        await WriteJson("account.json", new
        {
            exportedAt = clock.GetUtcNow(),
            user.Id,
            user.Email,
            user.DisplayName,
            user.Locale,
            Role = user.Role.ToString(),
            user.CreatedAt,
            user.LastLoginAt,
            CalendarFeed = user.CalendarFeedEnabled,
        });
        await WriteJson("places.json", new { places = await places.AllAsync(userId, ct), collections = await collections.ListAsync(userId, ct) });
        await WriteJson("checklist-templates.json", await templates.ListAsync(userId, ct));
        await WriteJson("notifications.json", await db.Notifications.AsNoTracking()
            .Where(n => n.UserId == userId)
            .OrderByDescending(n => n.CreatedAt)
            .Select(n => new { n.Kind, n.TripId, n.TripName, n.ActorName, n.Subject, n.Detail, n.Amount, n.Currency, n.Role, n.Count, n.CreatedAt, Read = n.ReadAt != null })
            .ToListAsync(ct));

        var memberships = await db.TripMembers.AsNoTracking().Where(m => m.UserId == userId).ToListAsync(ct);
        var folders = new Dictionary<Guid, string>();
        foreach (var membership in memberships)
        {
            if (await trips.LoadAsync(membership.TripId, ct) is not { } trip)
                continue;
            var folder = TripFolders.FolderName(trip);
            folders[trip.Id] = folder;
            await WriteJson($"{folder}/trip.json", await dtos.BuildAsync(trip, membership.Role, callProviders: false, ct));
            foreach (var attachment in trip.Attachments.Where(a => a.UploadedByUserId == userId).OrderBy(a => a.CreatedAt))
            {
                var name = TripFolders.AttachmentKey(folder, attachment);
                await using var content = await storage.OpenReadAsync(attachment.StorageKey, ct);
                if (content is null)
                    missing.Add(name);
                else
                    await WriteFile(name, content);
            }
        }

        var photosNote = "";
        try
        {
            foreach (var photo in await photos.UploadedByAsync(userId, ct) ?? [])
            {
                var name = $"{folders.GetValueOrDefault(photo.TripId, photo.TripId.ToString())}/{PhotosFolder}/{TripFolders.SafeFileName(photo.FileName)}";
                var file = await photos.OpenOriginalAsync(photo.AssetId, ct);
                if (file is null)
                {
                    missing.Add(name);
                    continue;
                }
                await using (file.Content)
                    name = await WriteFile(name, file.Content);
                var xmp = zip.CreateEntry(name + ".xmp", CompressionLevel.Optimal);
                await using var stream = await xmp.OpenAsync(ct);
                await stream.WriteAsync(Encoding.UTF8.GetBytes(photo.Xmp), ct);
            }
        }
        catch (PhotoLibraryUnavailableException e)
        {
            logger.LogWarning(e, "Foto non incluse nell'esportazione dell'account {UserId}", userId);
            photosNote = texts.PhotosUnavailable;
        }

        var readme = zip.CreateEntry(Unique(names, texts.ReadmeName), CompressionLevel.Optimal);
        await using (var stream = await readme.OpenAsync(ct))
            await stream.WriteAsync(Encoding.UTF8.GetBytes(texts.Readme(user.DisplayName, clock.GetUtcNow(), photosNote, missing)), ct);
    }

    /// <summary>Due file con lo stesso nome nella stessa cartella: "foto (2).jpg".</summary>
    private static string Unique(HashSet<string> names, string name)
    {
        if (names.Add(name))
            return name;
        var extension = Path.GetExtension(name);
        var stem = name[..^extension.Length];
        for (var i = 2; ; i++)
            if (names.Add($"{stem} ({i}){extension}"))
                return $"{stem} ({i}){extension}";
    }

    private string Sign(Guid userId, long expires) => signer.Hash($"account-export:{userId:N}:{expires}");
}

/// <summary>Testi dell'archivio (il file di istruzioni), nella lingua dell'account.</summary>
internal sealed record ArchiveTexts(string ReadmeName, string Intro, string Contents, string MissingTitle, string PhotosUnavailable)
{
    private static readonly Dictionary<string, ArchiveTexts> Languages = new()
    {
        ["it"] = new("LEGGIMI.txt",
            "Dati di {0} in Travel Planner, esportati il {1:yyyy-MM-dd HH:mm} (UTC).",
            """
            account.json               profilo
            places.json                luoghi salvati e raccolte
            checklist-templates.json   liste modello
            notifications.json         notifiche
            <numero> - <viaggio>/      un viaggio a cui partecipi:
              trip.json                giornate, tappe, pernottamenti, spostamenti, spese, liste, proposte, diario
              Receipt/                 scontrini che hai caricato
              Documents/               altri documenti che hai caricato
              Album/                   foto che hai caricato (originali), ognuna con il suo file .xmp

            I saldi si ricavano dalle spese in trip.json. Importi nella valuta indicata, date e ore nel formato ISO 8601.
            """,
            "File non trovati:",
            "Le foto non ci sono: il servizio delle foto (Immich) non rispondeva. Riprova più tardi."),
        ["en"] = new("README.txt",
            "Data of {0} in Travel Planner, exported on {1:yyyy-MM-dd HH:mm} (UTC).",
            """
            account.json               profile
            places.json                saved places and collections
            checklist-templates.json   template lists
            notifications.json         notifications
            <number> - <trip>/         a trip you take part in:
              trip.json                days, stops, stays, transfers, expenses, lists, proposals, diary
              Receipt/                 receipts you uploaded
              Documents/               other documents you uploaded
              Album/                   photos you uploaded (originals), each with its .xmp file

            Balances can be worked out from the expenses in trip.json. Amounts in the stated currency, dates and times in ISO 8601.
            """,
            "Files not found:",
            "Photos are missing: the photo service (Immich) did not respond. Try again later."),
        ["es"] = new("LEEME.txt",
            "Datos de {0} en Travel Planner, exportados el {1:yyyy-MM-dd HH:mm} (UTC).",
            """
            account.json               perfil
            places.json                lugares guardados y colecciones
            checklist-templates.json   listas modelo
            notifications.json         notificaciones
            <número> - <viaje>/        un viaje en el que participas:
              trip.json                días, paradas, alojamientos, traslados, gastos, listas, propuestas, diario
              Receipt/                 tickets que subiste
              Documents/               otros documentos que subiste
              Album/                   fotos que subiste (originales), cada una con su archivo .xmp

            Los saldos se obtienen de los gastos de trip.json. Importes en la moneda indicada, fechas y horas en ISO 8601.
            """,
            "Archivos no encontrados:",
            "Faltan las fotos: el servicio de fotos (Immich) no respondía. Inténtalo más tarde."),
    };

    public static ArchiveTexts For(string language) => Languages.GetValueOrDefault(language) ?? Languages["it"];

    public string Readme(string name, DateTimeOffset at, string photosNote, IReadOnlyList<string> missing)
    {
        var text = new StringBuilder()
            .AppendLine(string.Format(System.Globalization.CultureInfo.InvariantCulture, Intro, name, at.UtcDateTime))
            .AppendLine()
            .Append(Contents.ReplaceLineEndings("\r\n"));
        if (photosNote.Length > 0)
            text.AppendLine().AppendLine(photosNote);
        if (missing.Count > 0)
        {
            text.AppendLine().AppendLine(MissingTitle);
            foreach (var file in missing)
                text.AppendLine("  " + file);
        }
        return text.ToString().ReplaceLineEndings("\r\n");
    }
}
