using System.Text.Json;
using System.Text.Json.Serialization;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Notifications;
using TravelPlanner.Application.Realtime;
using TravelPlanner.Domain.Notifications;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Trips;

/// <summary>Contesto di una modifica in corso: versione assegnata e voci da scrivere nel registro.</summary>
public class TripMutation(Guid tripId, long version, Guid userId, TripRole role, DateTimeOffset now, string timeZone)
{
    public static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web) { Converters = { new JsonStringEnumConverter() } };

    internal List<TripChange> Changes { get; } = [];

    internal List<PendingNotification> Notifications { get; } = [];

    /// <summary>Notifiche per tutti gli altri partecipanti, raggruppate per autore come le modifiche al programma.</summary>
    internal HashSet<NotificationKind> GroupedNotifications { get; } = [];

    public Guid TripId => tripId;

    public long Version => version;

    public Guid UserId => userId;

    public TripRole Role => role;

    public DateTimeOffset Now => now;

    public string TimeZone => timeZone;

    public void Upsert<T>(string entity, Guid entityId, T data) => Add(entity, entityId, "upsert", JsonSerializer.Serialize(data, Json));

    public void Delete(string entity, Guid entityId) => Add(entity, entityId, "delete", null);

    /// <summary>Notifica per un partecipante (chi fa la modifica non la riceve). Le modifiche al programma si notificano da sole.</summary>
    /// <param name="replace">Sostituisce la notifica dello stesso tipo e oggetto non ancora letta (es. un ritardo aggiornato).</param>
    public void Notify(Guid recipient, NotificationKind kind, string? subject = null, decimal? amount = null, string? currency = null, TripRole? role = null,
        string? detail = null, string? place = null, bool replace = false) =>
        Notifications.Add(new PendingNotification(recipient, kind, subject, amount, currency, role, detail, place, replace));

    /// <summary>
    /// La modifica ha già la sua notifica (es. il ritardo di una tratta): niente "ha modificato il programma" in più,
    /// anche se cambiano le giornate.
    /// </summary>
    internal bool QuietPlan { get; set; }

    /// <summary>Avvisa tutti gli altri partecipanti con una notifica che conta le volte finché non viene letta.</summary>
    public void NotifyAll(NotificationKind kind) => GroupedNotifications.Add(kind);

    private void Add(string entity, Guid entityId, string op, string? data) => Changes.Add(new TripChange
    {
        TripId = tripId,
        Version = version,
        Entity = entity,
        EntityId = entityId,
        Op = op,
        Data = data,
        UserId = userId,
        CreatedAt = now,
    });
}

/// <summary>
/// Esegue le modifiche a un viaggio in modo serializzato: controlla il ruolo, incrementa la versione del viaggio
/// (il lock sulla riga mette in fila le modifiche concorrenti) e scrive il registro nella stessa transazione.
/// Dopo il salvataggio avvisa in tempo reale gli altri partecipanti.
/// </summary>
public class TripMutator(IAppDbContext db, TimeProvider clock, ITripNotifier notifier, NotificationWriter notifications, TripFolderQueue folders,
    ILogger<TripMutator> logger)
{
    /// <summary>
    /// Modifiche che possono cambiare la cartella del viaggio, i metadati delle foto (nomi, collegamenti) o con chi è
    /// condiviso l'album (partecipanti).
    /// </summary>
    private static readonly HashSet<string> FolderEntities = ["trip", "day", "stop", "attachment", "expense", "member"];

    public async Task<ServiceResult<T>> RunAsync<T>(
        Guid tripId,
        Guid userId,
        TripRole requiredRole,
        Func<TripMutation, Task<ServiceResult<T>>> action,
        CancellationToken ct = default)
    {
        await using var transaction = await db.Database.BeginTransactionAsync(ct);

        var member = await db.TripMembers
            .Where(m => m.TripId == tripId && m.UserId == userId)
            .Select(m => new { m.Role, db.Trips.First(t => t.Id == m.TripId).TimeZone })
            .FirstOrDefaultAsync(ct);
        if (member is null)
            return ServiceResult<T>.NotFound();
        if (member.Role < requiredRole)
            return ServiceResult<T>.Forbidden();

        var now = clock.GetUtcNow();
        var version = await db.IncrementTripVersionAsync(tripId, now, ct);
        var mutation = new TripMutation(tripId, version, userId, member.Role, now, member.TimeZone);

        var result = await action(mutation);
        if (result.Error is not null)
        {
            await transaction.RollbackAsync(ct);
            return result;
        }

        db.TripChanges.AddRange(mutation.Changes);
        var recipients = await notifications.WriteAsync(mutation, ct);
        await db.SaveChangesAsync(ct);
        await transaction.CommitAsync(ct);
        if (mutation.Changes.Any(c => FolderEntities.Contains(c.Entity)))
            folders.Enqueue(tripId);

        try
        {
            await notifier.TripChangedAsync(new TripChangedEvent(tripId, version, userId, mutation.Changes.Select(c => c.Entity).Distinct().ToList()), ct);
            if (recipients.Count > 0)
                await notifier.NotificationsChangedAsync(recipients, ct);
        }
        catch (Exception e) when (e is not OperationCanceledException)
        {
            // La modifica è salvata: chi non riceve l'avviso la vedrà al prossimo caricamento.
            logger.LogWarning(e, "Avviso in tempo reale non inviato per il viaggio {TripId}", tripId);
        }
        return result;
    }

    /// <summary>
    /// Conflitto di modifica: qualcun altro ha cambiato l'elemento dopo la versione che l'utente aveva davanti
    /// (<paramref name="baseVersion"/>, assente = nessun controllo). Restituisce il messaggio da mostrare, oppure null.
    /// </summary>
    public async Task<string?> ConflictAsync(TripMutation m, long? baseVersion, string entity, Guid entityId, string what, CancellationToken ct = default)
    {
        if (baseVersion is not { } since)
            return null;
        // Registro ripulito dopo la versione su cui si è lavorato (modifica offline rimasta in coda per più di un
        // anno): le modifiche degli altri nel frattempo non si vedono più, quindi si chiede di ricontrollare.
        if (since < await db.Trips.Where(t => t.Id == m.TripId).Select(t => t.ChangesPrunedVersion).FirstAsync(ct))
            return $"I dati su cui hai modificato {what} sono troppo vecchi: controlla i dati aggiornati e salva di nuovo.";
        var other = await db.TripChanges
            .Where(c => c.TripId == m.TripId && c.Entity == entity && c.EntityId == entityId && c.Version > since && c.UserId != m.UserId)
            .OrderByDescending(c => c.Version)
            .Select(c => (Guid?)c.UserId)
            .FirstOrDefaultAsync(ct);
        if (other is null)
            return null;
        var name = await db.Users.Where(u => u.Id == other).Select(u => u.DisplayName).FirstOrDefaultAsync(ct) ?? "Un altro partecipante";
        return $"{name} ha appena modificato {what}: controlla i dati aggiornati e salva di nuovo.";
    }

    /// <summary>Ruolo dell'utente nel viaggio, null se non partecipa.</summary>
    public Task<TripRole?> GetRoleAsync(Guid tripId, Guid userId, CancellationToken ct = default) =>
        db.TripMembers
            .Where(m => m.TripId == tripId && m.UserId == userId)
            .Select(m => (TripRole?)m.Role)
            .FirstOrDefaultAsync(ct);
}
