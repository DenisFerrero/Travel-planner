using System.Collections.Concurrent;

namespace TravelPlanner.Application.Common;

/// <summary>Lavori periodici del server, mostrati nella pagina Stato del sistema.</summary>
public enum BackgroundJob
{
    /// <summary>Avvisi di pioggia (RainAlertService), ogni Weather:RainCheckInterval.</summary>
    RainAlerts,

    /// <summary>Cartelle dei file e metadati delle foto in Immich (TripFolderService), giro completo ogni 30 minuti.</summary>
    TripFolders,

    /// <summary>Scaricamento dei cambi BCE (ExchangeRateService): al bisogno, non a orari fissi.</summary>
    ExchangeRates,

    /// <summary>Promemoria dei conti aperti a viaggio finito (DebtReminderService), ogni 30 minuti.</summary>
    DebtReminders,

    /// <summary>Pulizia dei dati che non servono più (DataRetentionService), ogni giorno.</summary>
    DataRetention,
}

/// <summary>
/// Ultimo giro di un lavoro. <see cref="Failures"/> sono gli elementi non riusciti (es. viaggi) nell'ultimo giro e
/// <see cref="LastError"/> il messaggio tecnico dell'ultimo errore, così come l'ha dato il servizio.
/// </summary>
public record BackgroundJobStatus(
    DateTimeOffset LastRunAt,
    DateTimeOffset? LastSuccessAt,
    DateTimeOffset? LastErrorAt,
    string? LastError,
    int Failures,
    int? Count);

/// <summary>
/// Esito dei lavori periodici, in memoria: dopo un riavvio dell'API riparte vuoto ("non ancora eseguito"). Basta
/// per sapere se un lavoro gira e se l'ultimo giro ha dato errore; la storia completa è nei log.
/// </summary>
public class BackgroundJobMonitor(TimeProvider clock)
{
    private readonly ConcurrentDictionary<BackgroundJob, BackgroundJobStatus> _jobs = new();

    /// <summary>Momento di avvio, per distinguere "non ancora eseguito" da "fermo".</summary>
    public DateTimeOffset StartedAt { get; } = clock.GetUtcNow();

    /// <param name="failures">Elementi non riusciti nel giro; 0 = giro riuscito.</param>
    /// <param name="count">Risultato del giro, se ha senso (avvisi inviati, viaggi visti, giorni di cambi salvati).</param>
    public void Report(BackgroundJob job, int failures = 0, string? error = null, int? count = null)
    {
        var now = clock.GetUtcNow();
        _jobs.AddOrUpdate(job,
            _ => new BackgroundJobStatus(now, failures == 0 ? now : null, failures == 0 ? null : now, failures == 0 ? null : error, failures, count),
            (_, previous) => failures == 0
                ? previous with { LastRunAt = now, LastSuccessAt = now, Failures = 0, Count = count }
                : previous with { LastRunAt = now, LastErrorAt = now, LastError = error, Failures = failures, Count = count });
    }

    public void Failed(BackgroundJob job, Exception error) => Report(job, 1, error.Message);

    public BackgroundJobStatus? Get(BackgroundJob job) => _jobs.TryGetValue(job, out var status) ? status : null;
}
