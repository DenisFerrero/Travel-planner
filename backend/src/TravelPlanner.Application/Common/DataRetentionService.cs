using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Notifications;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Common;

/// <summary>
/// Cancella i dati che non servono più e che altrimenti crescerebbero senza limite: sessioni scadute, notifiche vecchie,
/// avvisi di pioggia passati, tappe eliminate, registro delle modifiche e percorsi non più usati. Ogni giorno (DataRetentionWorker).
/// </summary>
public class DataRetentionService(IAppDbContext db, TimeProvider clock, BackgroundJobMonitor monitor, ILogger<DataRetentionService> logger)
{
    /// <summary>
    /// Refresh token scaduti: non danno più accesso. Si tengono un po' oltre la scadenza perché il riuso di un token già
    /// ruotato chiude tutte le sessioni dell'utente.
    /// </summary>
    public static readonly TimeSpan RefreshTokensAfterExpiry = TimeSpan.FromDays(30);

    /// <summary>Gli avvisi di pioggia servono solo a non ripetere quello della stessa giornata.</summary>
    public const int RainAlertDays = 30;

    /// <summary>
    /// Registro delle modifiche: serve al controllo dei conflitti (baseVersion), anche per le modifiche fatte offline e
    /// inviate giorni dopo. Un anno basta per qualunque coda offline.
    /// </summary>
    public static readonly TimeSpan TripChanges = TimeSpan.FromDays(365);

    /// <summary>Percorsi non letti da nessuna tratta per un anno: tappe spostate o viaggi mai riaperti.</summary>
    public static readonly TimeSpan UnusedRoutes = TimeSpan.FromDays(365);

    /// <summary>Un giro: restituisce le righe cancellate.</summary>
    public async Task<int> CleanAsync(CancellationToken ct = default)
    {
        var now = clock.GetUtcNow();
        var today = DateOnly.FromDateTime(now.UtcDateTime);
        var steps = new (string What, Func<Task<int>> Delete)[]
        {
            ("sessioni", () => db.RefreshTokens.Where(t => t.ExpiresAt < now - RefreshTokensAfterExpiry).ExecuteDeleteAsync(ct)),
            ("notifiche", () => db.Notifications.Where(n => n.CreatedAt < now.AddDays(-NotificationService.RetentionDays)).ExecuteDeleteAsync(ct)),
            ("avvisi di pioggia", () => db.RainAlerts.Where(a => a.Date < today.AddDays(-RainAlertDays)).ExecuteDeleteAsync(ct)),
            ("registro delle modifiche", () => DeleteTripChangesAsync(now - TripChanges, ct)),
            ("tappe eliminate", () => db.DeletedStops.Where(d => d.DeletedAt <= now - DeletedStop.KeepFor).ExecuteDeleteAsync(ct)),
            ("percorsi", () => db.RouteCache.Where(e => e.UsedAt < now - UnusedRoutes).ExecuteDeleteAsync(ct)),
        };

        var deleted = 0;
        var failures = 0;
        string? lastError = null;
        foreach (var (what, delete) in steps)
        {
            try
            {
                deleted += await delete();
            }
            catch (Exception e) when (e is not OperationCanceledException)
            {
                // Una tabella che non si riesce a pulire non blocca le altre.
                logger.LogWarning(e, "Pulizia non riuscita: {What}", what);
                failures++;
                lastError = e.Message;
            }
        }
        monitor.Report(BackgroundJob.DataRetention, failures, lastError, deleted);
        return deleted;
    }

    /// <summary>
    /// Prima segna in ogni viaggio fin dove arriva la pulizia (<c>ChangesPrunedVersion</c>), poi cancella: una modifica
    /// fatta su una versione già ripulita vale come conflitto invece di sfuggire al controllo.
    /// </summary>
    private async Task<int> DeleteTripChangesAsync(DateTimeOffset before, CancellationToken ct)
    {
        await db.Trips
            .Where(t => db.TripChanges.Any(c => c.TripId == t.Id && c.CreatedAt < before))
            .ExecuteUpdateAsync(s => s.SetProperty(t => t.ChangesPrunedVersion,
                t => db.TripChanges.Where(c => c.TripId == t.Id && c.CreatedAt < before).Max(c => c.Version)), ct);
        return await db.TripChanges.Where(c => c.CreatedAt < before).ExecuteDeleteAsync(ct);
    }
}
