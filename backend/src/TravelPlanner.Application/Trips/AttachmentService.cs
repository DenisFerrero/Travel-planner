using System.Security.Cryptography;
using System.Text;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Domain.Notifications;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Trips;

public class AttachmentOptions
{
    public const string SectionName = "Attachments";

    public long MaxBytes { get; set; } = 20 * 1024 * 1024;

    /// <summary>Validità dei link temporanei per aprire o scaricare un file.</summary>
    public TimeSpan LinkLifetime { get; set; } = TimeSpan.FromMinutes(10);
}

/// <summary>Contenuto di un allegato da inviare al client.</summary>
public record AttachmentContent(Stream Content, string ContentType, string FileName);

/// <summary>
/// Documenti del viaggio (biglietti, prenotazioni, foto). I file stanno in <see cref="IFileStorage"/>, nella cartella
/// del viaggio (<see cref="TripFolders"/>, tenuta in ordine da <see cref="TripFolderService"/>); i dati nel viaggio,
/// così compaiono a tutti in tempo reale e restano consultabili (come elenco) anche offline.
/// </summary>
public class AttachmentService(
    IAppDbContext db,
    TripService trips,
    TripMutator mutator,
    IFileStorage storage,
    ISecretHasher signer,
    IOptions<AttachmentOptions> options,
    TimeProvider clock)
{
    /// <summary>Tipi ammessi, riconosciuti dall'estensione (il tipo dichiarato dal browser non è affidabile).</summary>
    public static readonly IReadOnlyDictionary<string, string> AllowedTypes = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase)
    {
        [".pdf"] = "application/pdf",
        [".jpg"] = "image/jpeg",
        [".jpeg"] = "image/jpeg",
        [".png"] = "image/png",
        [".webp"] = "image/webp",
        [".gif"] = "image/gif",
        [".heic"] = "image/heic",
        [".txt"] = "text/plain",
    };

    /// <summary>Cartella dei caricamenti in corso (il punto la esclude dalla ricerca dei file).</summary>
    private const string Incoming = ".incoming";

    /// <summary>
    /// Carica un file. Con <paramref name="attachmentId"/> (dato dall'app, come per le spese) lo stesso caricamento
    /// ripetuto, es. dalla coda offline dopo una risposta persa, restituisce il viaggio senza un secondo allegato.
    /// </summary>
    public async Task<ServiceResult<TripDto>> UploadAsync(Guid userId, Guid tripId, Stream content, string fileName, long size, AttachmentLinks links,
        CancellationToken ct = default, Guid? attachmentId = null)
    {
        var role = await mutator.GetRoleAsync(tripId, userId, ct);
        if (role is null)
            return ServiceResult<TripDto>.NotFound();
        if (role < TripRole.Editor)
            return ServiceResult<TripDto>.Forbidden();
        if (attachmentId is { } requested && await ExistingTripAsync(requested, ct) is { } existingTrip)
            return existingTrip == tripId
                ? await trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, _ => Task.FromResult(ServiceResult<bool>.Ok(true)), ct)
                : ServiceResult<TripDto>.Conflict("Esiste già un allegato con questo identificativo.");

        var name = CleanFileName(fileName);
        var errors = new ValidationErrors();
        errors.Require(AllowedTypes.ContainsKey(Path.GetExtension(name)), "file", "Formato non ammesso: carica PDF, immagini (JPG, PNG, WEBP, GIF, HEIC) o testo.");
        errors.Require(size > 0, "file", "Il file è vuoto.");
        errors.Require(size <= options.Value.MaxBytes, "file", $"Il file supera {options.Value.MaxBytes / 1024 / 1024} MB.");
        if (errors.Any)
            return ServiceResult<TripDto>.Invalid(errors.ToDictionary());

        var attachment = new Attachment
        {
            Id = attachmentId ?? Guid.CreateVersion7(),
            TripId = tripId,
            FileName = name,
            ContentType = AllowedTypes[Path.GetExtension(name)],
            Size = size,
            StorageKey = "",
            UploadedByUserId = userId,
        };
        // Nella cartella del viaggio: gli scontrini (file di una spesa) in Receipt, gli altri in Documents.
        var trip = await db.Trips.AsNoTracking().Where(t => t.Id == tripId).Select(t => new { t.Number, t.Name }).FirstAsync(ct);
        attachment.StorageKey = TripFolders.AttachmentKey(TripFolders.FolderName(trip.Number, trip.Name), attachment.Id, name, links.ExpenseId is not null);
        // Prima in una cartella d'arrivo: nel posto definitivo va solo se l'allegato si registra davvero, così un
        // caricamento ripetuto o interrotto non tocca il file di quello riuscito e non lascia file senza riga.
        var incoming = $"{Incoming}/{Guid.NewGuid():N}";
        var moved = false;
        try
        {
            await storage.SaveAsync(incoming, content, ct);
            return await trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, SaveAsync, ct);
        }
        finally
        {
            await storage.DeleteAsync(incoming, CancellationToken.None);
            // Anche dopo un errore: la modifica può essere stata salvata comunque (risposta interrotta dopo la conferma).
            if (moved && await ExistingTripAsync(attachment.Id, CancellationToken.None) is null)
                await storage.DeleteAsync(attachment.StorageKey, CancellationToken.None);
        }

        async Task<ServiceResult<bool>> SaveAsync(TripMutation m)
        {
            // Lo stesso caricamento arrivato due volte insieme: vale il primo.
            if (attachmentId is not null && await ExistingTripAsync(attachment.Id, ct) is { } other)
                return other == tripId ? ServiceResult<bool>.Ok(true) : ServiceResult<bool>.Conflict("Esiste già un allegato con questo identificativo.");
            var linkErrors = await ValidateLinksAsync(tripId, links, ct);
            if (linkErrors.Any)
                return ServiceResult<bool>.Invalid(linkErrors.ToDictionary());
            moved = await storage.MoveAsync(incoming, attachment.StorageKey, ct);
            (attachment.DayId, attachment.StopId, attachment.LodgingId, attachment.ExpenseId, attachment.JourneyLegId) =
                (links.DayId, links.StopId, links.LodgingId, links.ExpenseId, links.JourneyLegId);
            attachment.CreatedAt = m.Now;
            db.Attachments.Add(attachment);
            Record(m, attachment);
            foreach (var member in await db.TripMembers.Where(x => x.TripId == tripId).Select(x => x.UserId).ToListAsync(ct))
                m.Notify(member, NotificationKind.AttachmentAdded, attachment.FileName);
            return ServiceResult<bool>.Ok(true);
        }
    }

    private Task<Guid?> ExistingTripAsync(Guid attachmentId, CancellationToken ct) =>
        db.Attachments.AsNoTracking().Where(a => a.Id == attachmentId).Select(a => (Guid?)a.TripId).FirstOrDefaultAsync(ct);

    /// <summary>Cambia i collegamenti (giornata, tappa, pernottamento, spesa, spostamento).</summary>
    public Task<ServiceResult<TripDto>> UpdateLinksAsync(Guid userId, Guid tripId, Guid attachmentId, AttachmentLinks links, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, async m =>
        {
            var attachment = await db.Attachments.FirstOrDefaultAsync(a => a.Id == attachmentId && a.TripId == tripId, ct);
            if (attachment is null)
                return ServiceResult<bool>.NotFound();
            var errors = await ValidateLinksAsync(tripId, links, ct);
            if (errors.Any)
                return ServiceResult<bool>.Invalid(errors.ToDictionary());
            (attachment.DayId, attachment.StopId, attachment.LodgingId, attachment.ExpenseId, attachment.JourneyLegId) =
                (links.DayId, links.StopId, links.LodgingId, links.ExpenseId, links.JourneyLegId);
            Record(m, attachment);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    public async Task<ServiceResult<TripDto>> DeleteAsync(Guid userId, Guid tripId, Guid attachmentId, CancellationToken ct = default)
    {
        string? key = null;
        var result = await trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, async m =>
        {
            var attachment = await db.Attachments.FirstOrDefaultAsync(a => a.Id == attachmentId && a.TripId == tripId, ct);
            if (attachment is null)
                return ServiceResult<bool>.NotFound();
            key = attachment.StorageKey;
            db.Attachments.Remove(attachment);
            m.Delete("attachment", attachmentId);
            return ServiceResult<bool>.Ok(true);
        }, ct);
        // Il file si toglie solo dopo che la modifica è salvata.
        if (result.Error is null && key is not null)
            await storage.DeleteAsync(key, CancellationToken.None);
        return result;
    }

    /// <summary>Contenuto per chi partecipa al viaggio (anche in sola lettura).</summary>
    public async Task<ServiceResult<AttachmentContent>> OpenAsync(Guid userId, Guid tripId, Guid attachmentId, CancellationToken ct = default)
    {
        if (await mutator.GetRoleAsync(tripId, userId, ct) is null)
            return ServiceResult<AttachmentContent>.NotFound();
        var attachment = await db.Attachments.AsNoTracking().FirstOrDefaultAsync(a => a.Id == attachmentId && a.TripId == tripId, ct);
        return await ContentAsync(attachment, ct);
    }

    /// <summary>Link temporaneo firmato: il browser lo apre in una nuova scheda senza token.</summary>
    public async Task<ServiceResult<AttachmentLinkDto>> CreateLinkAsync(Guid userId, Guid tripId, Guid attachmentId, CancellationToken ct = default)
    {
        if (await mutator.GetRoleAsync(tripId, userId, ct) is null || !await db.Attachments.AnyAsync(a => a.Id == attachmentId && a.TripId == tripId, ct))
            return ServiceResult<AttachmentLinkDto>.NotFound();
        var expires = clock.GetUtcNow().Add(options.Value.LinkLifetime);
        var unix = expires.ToUnixTimeSeconds();
        var url = $"/api/attachments/{attachmentId}/content?user={userId:N}&expires={unix}&signature={Uri.EscapeDataString(Sign(attachmentId, userId, unix))}";
        return ServiceResult<AttachmentLinkDto>.Ok(new AttachmentLinkDto(url, DateTimeOffset.FromUnixTimeSeconds(unix)));
    }

    /// <summary>Il link porta chi l'ha chiesto: vale solo finché partecipa ancora al viaggio e ha l'account attivo.</summary>
    public async Task<ServiceResult<AttachmentContent>> OpenSignedAsync(Guid attachmentId, Guid userId, long expires, string? signature, CancellationToken ct = default)
    {
        var valid = signature is not null
            && expires >= clock.GetUtcNow().ToUnixTimeSeconds()
            && CryptographicOperations.FixedTimeEquals(Encoding.UTF8.GetBytes(Sign(attachmentId, userId, expires)), Encoding.UTF8.GetBytes(signature));
        if (!valid)
            return ServiceResult<AttachmentContent>.Forbidden();
        var attachment = await db.Attachments.AsNoTracking().FirstOrDefaultAsync(a => a.Id == attachmentId, ct);
        if (attachment is not null && !await mutator.StillMemberAsync(attachment.TripId, userId, ct))
            return ServiceResult<AttachmentContent>.Forbidden();
        return await ContentAsync(attachment, ct);
    }

    private string Sign(Guid attachmentId, Guid userId, long expires) => signer.Hash($"attachment:{attachmentId:N}:{userId:N}:{expires}");

    private async Task<ServiceResult<AttachmentContent>> ContentAsync(Attachment? attachment, CancellationToken ct)
    {
        if (attachment is null || await storage.OpenReadAsync(attachment.StorageKey, ct) is not { } stream)
            return ServiceResult<AttachmentContent>.NotFound();
        return ServiceResult<AttachmentContent>.Ok(new AttachmentContent(stream, attachment.ContentType, attachment.FileName));
    }

    private static void Record(TripMutation m, Attachment a) =>
        m.Upsert("attachment", a.Id);

    private async Task<ValidationErrors> ValidateLinksAsync(Guid tripId, AttachmentLinks links, CancellationToken ct)
    {
        var errors = new ValidationErrors();
        if (links.DayId is { } dayId)
            errors.Require(await db.TripDays.AnyAsync(d => d.Id == dayId && d.TripId == tripId, ct), "dayId", "La giornata non appartiene al viaggio.");
        if (links.StopId is { } stopId)
            errors.Require(await db.Stops.AnyAsync(s => s.Id == stopId && db.TripDays.Any(d => d.Id == s.DayId && d.TripId == tripId), ct), "stopId", "La tappa non appartiene al viaggio.");
        if (links.LodgingId is { } lodgingId)
            errors.Require(await db.Lodgings.AnyAsync(l => l.Id == lodgingId && l.TripId == tripId, ct), "lodgingId", "Il pernottamento non appartiene al viaggio.");
        if (links.ExpenseId is { } expenseId)
            errors.Require(await db.Expenses.AnyAsync(e => e.Id == expenseId && e.TripId == tripId, ct), "expenseId", "La spesa non appartiene al viaggio.");
        if (links.JourneyLegId is { } legId)
            errors.Require(await db.JourneyLegs.AnyAsync(l => l.Id == legId && db.Journeys.Any(j => j.Id == l.JourneyId && j.TripId == tripId), ct), "journeyLegId",
                "La tratta non appartiene al viaggio.");
        return errors;
    }

    /// <summary>Solo il nome (senza cartelle) e senza caratteri di controllo; massimo 255 caratteri mantenendo l'estensione.</summary>
    public static string CleanFileName(string fileName)
    {
        var name = Path.GetFileName(fileName.Replace('\\', '/')).Trim();
        name = new string(Text.Printable(name).Where(c => !char.IsControl(c) && c is not ('/' or '"')).ToArray());
        if (string.IsNullOrEmpty(name))
            name = "documento";
        if (name.Length > 255)
        {
            var extension = Path.GetExtension(name);
            name = Text.Truncate(name, Math.Max(1, 255 - extension.Length)) + extension;
        }
        return name;
    }
}
