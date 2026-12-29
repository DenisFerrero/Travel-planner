using System.Data.Common;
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

/// <summary>
/// Quello che l'app dice della modifica oltre al contenuto, uguale per tutte le chiamate (intestazioni della richiesta).
/// </summary>
public class EditContext
{
    /// <summary>Secondi passati da quando la modifica è stata fatta senza rete; assente per quelle inviate subito.</summary>
    public const string AgeHeader = "X-Edit-Age";

    /// <summary>Versione del viaggio che la persona aveva davanti eliminando qualcosa.</summary>
    public const string BaseVersionHeader = "X-Base-Version";

    /// <summary>
    /// Età e non ora: un orologio sbagliato sul telefono non cambia l'ordine delle modifiche.
    /// </summary>
    public TimeSpan? Age { get; set; }

    /// <summary>Identificativo dato dall'app alla richiesta: ripetendola dopo una risposta persa resta lo stesso.</summary>
    public const string RequestKeyHeader = "X-Request-Key";

    public Guid? RequestKey { get; set; }

    public long? BaseVersion { get; set; }
}

/// <summary>Contesto di una modifica in corso: versione assegnata e voci da scrivere nel registro.</summary>
/// <param name="madeAt">Quando la persona l'ha fatta: prima di <paramref name="now"/> se era in coda senza rete.</param>
public class TripMutation(Guid tripId, long version, Guid userId, TripRole role, DateTimeOffset now, DateTimeOffset madeAt, string timeZone, Guid? requestKey)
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

    public DateTimeOffset MadeAt => madeAt;

    public string TimeZone => timeZone;

    /// <summary>
    /// Registra che cosa è cambiato, mai il contenuto: il registro lo legge chi partecipa e dura più dei dati (anche di
    /// una Casa tolta o di un account eliminato).
    /// </summary>
    public void Upsert(string entity, Guid entityId) => Add(entity, entityId, "upsert");

    public void Delete(string entity, Guid entityId) => Add(entity, entityId, "delete");

    /// <summary>Elemento nuovo: per i conflitti vale come <see cref="Upsert"/>, la cronologia dice "ha aggiunto".</summary>
    public void Create(string entity, Guid entityId) => Add(entity, entityId, "create");

    /// <summary>Elemento eliminato e recuperato.</summary>
    public void Restore(string entity, Guid entityId) => Add(entity, entityId, "restore");

    /// <summary>Segni personali, che la cronologia non mostra: voto a una proposta, spunta in una lista, passo fatto in Oggi.</summary>
    public const string Vote = "vote", Tick = "tick", LegStep = "legstep";

    /// <summary>Notifica per un partecipante (chi fa la modifica non la riceve). Le modifiche al programma si notificano da sole.</summary>
    /// <param name="replace">Sostituisce la notifica dello stesso tipo e oggetto non ancora letta (es. un ritardo aggiornato).</param>
    public void Notify(Guid recipient, NotificationKind kind, string? subject = null, decimal? amount = null, string? currency = null, TripRole? role = null,
        string? detail = null, string? place = null, Guid? replaceFor = null) =>
        Notifications.Add(new PendingNotification(recipient, kind, subject, amount, currency, role, detail, place, replaceFor));

    /// <summary>
    /// La modifica ha già la sua notifica (es. il ritardo di una tratta): niente "ha modificato il programma" in più,
    /// anche se cambiano le giornate.
    /// </summary>
    internal bool QuietPlan { get; set; }

    internal List<Func<Task>> SavedActions { get; } = [];

    /// <summary>
    /// Da fare appena la modifica è salvata (togliere un file, scollegare chi è uscito), anche se chi l'ha chiesta non
    /// aspetta più la risposta o il calcolo dei percorsi non riesce: ripetendo la richiesta non si rifarebbe.
    /// </summary>
    public void WhenSaved(Func<Task> action) => SavedActions.Add(action);

    /// <summary>Avvisa tutti gli altri partecipanti con una notifica che conta le volte finché non viene letta.</summary>
    public void NotifyAll(NotificationKind kind) => GroupedNotifications.Add(kind);

    private void Add(string entity, Guid entityId, string op) => Changes.Add(new TripChange
    {
        TripId = tripId,
        Version = version,
        Entity = entity,
        EntityId = entityId,
        Op = op,
        UserId = userId,
        CreatedAt = now,
        MadeAt = madeAt,
        RequestKey = requestKey,
    });
}

/// <summary>
/// Esegue le modifiche a un viaggio in modo serializzato: controlla il ruolo, incrementa la versione del viaggio
/// (il lock sulla riga mette in fila le modifiche concorrenti) e scrive il registro nella stessa transazione.
/// Dopo il salvataggio avvisa in tempo reale gli altri partecipanti.
/// </summary>
public class TripMutator(IAppDbContext db, TimeProvider clock, ITripNotifier notifier, NotificationWriter notifications, TripFolderQueue folders,
    EditContext edit, ILogger<TripMutator> logger)
{
    /// <summary>
    /// Elementi che si modificano direttamente. Gli altri del registro ("trip", "day", "journey") sono il risultato
    /// ricalcolato e cambiano anche per modifiche ad altro: non dicono che qualcuno ha toccato proprio quello. Le voci che
    /// servono solo alla cronologia ("stopmove", "dayorder", "dayswap", "journeyadd", "legadd"…) restano fuori.
    /// </summary>
    private static readonly HashSet<string> EditedEntities =
        ["tripsettings", "daysettings", "stop", "lodging", "expense", "attachment", "checklist", "proposal", "visit", "review", "diary", "journeysettings", "journeyleg", "journeydefaults", "budget"];

    /// <summary>
    /// Due modifiche fatte una dopo l'altra arrivano dalla coda con età misurate con qualche errore (secondi interi, tempi
    /// della rete): sotto questa differenza vale l'ordine di arrivo.
    /// </summary>
    private static readonly TimeSpan AgeTolerance = TimeSpan.FromSeconds(5);

    /// <summary>Violazione di un vincolo di unicità in PostgreSQL (unique_violation).</summary>
    private const string UniqueViolation = "23505";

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
        // Chi non partecipa non aspetta il turno degli altri né li fa aspettare.
        if (await GetRoleAsync(tripId, userId, ct) is null)
            return ServiceResult<T>.NotFound();

        await using var transaction = await db.Database.BeginTransactionAsync(ct);
        var now = clock.GetUtcNow();
        var version = await db.IncrementTripVersionAsync(tripId, now, ct);
        if (version == 0)
            return ServiceResult<T>.NotFound();

        // Il ruolo si legge quando è il proprio turno: chi è stato tolto mentre aspettava non modifica più niente.
        var member = await db.TripMembers
            .Where(m => m.TripId == tripId && m.UserId == userId)
            .Select(m => new { m.Role, db.Trips.First(t => t.Id == m.TripId).TimeZone })
            .FirstOrDefaultAsync(ct);
        if (member is null || member.Role < requiredRole)
        {
            await transaction.RollbackAsync(ct);
            return member is null ? ServiceResult<T>.NotFound() : ServiceResult<T>.Forbidden();
        }
        // Richiesta ripetuta dopo una risposta persa: la modifica c'è già, si risponde con il viaggio com'è adesso.
        if (edit.RequestKey is { } key && await db.TripChanges.AnyAsync(c => c.TripId == tripId && c.RequestKey == key && c.UserId == userId, ct))
        {
            await transaction.RollbackAsync(ct);
            return ServiceResult<T>.Ok(default!);
        }
        var mutation = new TripMutation(tripId, version, userId, member.Role, now, edit.Age is { } age ? now - age : now, member.TimeZone, edit.RequestKey);

        ServiceResult<T> result;
        IReadOnlyCollection<Guid> recipients;
        try
        {
            result = await action(mutation);
            if (result.Error is not null)
            {
                await transaction.RollbackAsync(ct);
                return result;
            }

            if (await OvertakenAsync(mutation, ct) is { } overtaken)
            {
                await transaction.RollbackAsync(ct);
                return ServiceResult<T>.Conflict(overtaken);
            }

            db.TripChanges.AddRange(mutation.Changes);
            recipients = await notifications.WriteAsync(mutation, ct);
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException e) when (e.InnerException is DbException { SqlState: UniqueViolation })
        {
            // Identificativo scelto dall'app già usato da un altro elemento (anche due volte nella stessa richiesta).
            logger.LogInformation("Identificativo già usato in una modifica del viaggio {TripId}", tripId);
            await transaction.RollbackAsync(ct);
            return ServiceResult<T>.Conflict("Esiste già un elemento con questo identificativo.");
        }
        await transaction.CommitAsync(ct);
        // Da qui la modifica è salvata: se chi l'ha chiesta non aspetta più, gli altri vanno avvisati lo stesso.
        if (mutation.Changes.Any(c => FolderEntities.Contains(c.Entity)))
            folders.Enqueue(tripId);

        foreach (var saved in mutation.SavedActions)
        {
            try
            {
                await saved();
            }
            catch (Exception e)
            {
                logger.LogError(e, "Modifica del viaggio {TripId} salvata, ma non quello che ne segue", tripId);
            }
        }

        try
        {
            await notifier.TripChangedAsync(new TripChangedEvent(tripId, version, userId, mutation.Changes.Select(c => c.Entity).Distinct().ToList()), CancellationToken.None);
            if (recipients.Count > 0)
                await notifier.NotificationsChangedAsync(recipients, CancellationToken.None);
        }
        catch (Exception e)
        {
            // La modifica è salvata: chi non riceve l'avviso la vedrà al prossimo caricamento.
            logger.LogWarning(e, "Avviso in tempo reale non inviato per il viaggio {TripId}", tripId);
        }
        return result;
    }

    /// <summary>
    /// Regole che valgono per ogni modifica. Fatta senza rete e arrivata dopo una più recente della stessa persona (dal
    /// web o da un altro dispositivo): resta la più recente. Eliminazione: non cancella ciò che un altro ha cambiato
    /// dopo che la si è chiesta.
    /// </summary>
    private async Task<string?> OvertakenAsync(TripMutation m, CancellationToken ct)
    {
        var edited = m.Changes.Where(c => EditedEntities.Contains(c.Entity)).ToList();
        if (edit.Age is not null && edited.Count > 0)
        {
            var ids = edited.Select(c => c.EntityId).ToHashSet();
            var limit = m.MadeAt + AgeTolerance;
            var newer = await db.TripChanges
                .Where(c => c.TripId == m.TripId && c.UserId == m.UserId && ids.Contains(c.EntityId) && c.MadeAt > limit)
                .Select(c => new { c.Entity, c.EntityId })
                .ToListAsync(ct);
            if (newer.Any(n => edited.Any(c => c.Entity == n.Entity && c.EntityId == n.EntityId)))
                return "Dopo questa modifica ne hai fatta una più recente da un altro dispositivo: resta quella.";
        }
        if (edit.BaseVersion is not null)
            foreach (var deleted in edited.Where(c => c.Op == "delete"))
                if (await ConflictAsync(m, edit.BaseVersion, deleted.Entity, deleted.EntityId, "quello che vuoi eliminare", ct) is { } conflict)
                    return conflict;
        return null;
    }

    /// <summary>
    /// Conflitto di modifica: qualcun altro ha cambiato l'elemento dopo la versione che l'utente aveva davanti
    /// (<paramref name="baseVersion"/>, assente = nessun controllo). Restituisce il messaggio da mostrare, oppure null.
    /// </summary>
    public async Task<string?> ConflictAsync(TripMutation m, long? baseVersion, string entity, Guid entityId, string what, CancellationToken ct = default)
    {
        if (baseVersion is not { } since)
            return null;
        // Versione che il server non ha mai dato: il database è stato ripristinato da una copia precedente, e dal
        // registro non si può sapere che cosa è cambiato.
        if (since >= m.Version)
            return $"Il server è tornato a una copia precedente del viaggio: controlla {what} e salva di nuovo.";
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

    /// <summary>
    /// Partecipa ancora al viaggio, con l'account attivo: per i link firmati, che si aprono senza token. Si ricontrolla a
    /// ogni apertura, senza ricordare la risposta: chi esce, è tolto o bloccato perde subito l'accesso.
    /// </summary>
    public Task<bool> StillMemberAsync(Guid tripId, Guid userId, CancellationToken ct = default) =>
        db.TripMembers.AsNoTracking().AnyAsync(m => m.TripId == tripId && m.UserId == userId && m.User.IsActive && m.User.DeletedAt == null, ct);

    /// <summary>Ruolo dell'utente nel viaggio, null se non partecipa.</summary>
    public Task<TripRole?> GetRoleAsync(Guid tripId, Guid userId, CancellationToken ct = default) =>
        db.TripMembers
            .Where(m => m.TripId == tripId && m.UserId == userId)
            .Select(m => (TripRole?)m.Role)
            .FirstOrDefaultAsync(ct);
}
