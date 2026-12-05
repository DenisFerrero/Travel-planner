namespace TravelPlanner.Application.Realtime;

/// <summary>
/// Modifica appena salvata: chi la riceve e ha una versione più vecchia ricarica il viaggio
/// (o legge il registro da <see cref="Version"/> in poi). <see cref="Entities"/>: tipi toccati (day, stop, lodging...).
/// </summary>
public record TripChangedEvent(Guid TripId, long Version, Guid UserId, List<string> Entities);

/// <summary>Avvisa in tempo reale i partecipanti di un viaggio. L'API lo implementa con SignalR.</summary>
public interface ITripNotifier
{
    Task TripChangedAsync(TripChangedEvent change, CancellationToken ct = default);

    Task TripDeletedAsync(Guid tripId, Guid byUserId, CancellationToken ct = default);

    /// <summary>L'utente non partecipa più al viaggio: smette di ricevere gli aggiornamenti.</summary>
    Task AccessRevokedAsync(Guid tripId, Guid userId, CancellationToken ct = default);

    /// <summary>Nuove notifiche per questi utenti: le app collegate aggiornano il numero delle non lette.</summary>
    Task NotificationsChangedAsync(IReadOnlyCollection<Guid> userIds, CancellationToken ct = default);

    /// <summary>Account bloccato o eliminato: si chiudono subito tutte le sue connessioni in tempo reale.</summary>
    Task UserRevokedAsync(Guid userId, CancellationToken ct = default);
}

/// <summary>Senza tempo reale (es. strumenti a riga di comando): non avvisa nessuno.</summary>
public class NullTripNotifier : ITripNotifier
{
    public Task TripChangedAsync(TripChangedEvent change, CancellationToken ct = default) => Task.CompletedTask;

    public Task TripDeletedAsync(Guid tripId, Guid byUserId, CancellationToken ct = default) => Task.CompletedTask;

    public Task AccessRevokedAsync(Guid tripId, Guid userId, CancellationToken ct = default) => Task.CompletedTask;

    public Task NotificationsChangedAsync(IReadOnlyCollection<Guid> userIds, CancellationToken ct = default) => Task.CompletedTask;

    public Task UserRevokedAsync(Guid userId, CancellationToken ct = default) => Task.CompletedTask;
}
