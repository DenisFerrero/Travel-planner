using System.Collections.Concurrent;
using System.IdentityModel.Tokens.Jwt;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.SignalR;
using TravelPlanner.Api.Auth;
using TravelPlanner.Application.Notifications;
using TravelPlanner.Application.Realtime;
using TravelPlanner.Application.Trips;

namespace TravelPlanner.Api.Realtime;

/// <summary>Chi sta guardando il viaggio e quale giornata.</summary>
public record ViewerDto(Guid UserId, string DisplayName, Guid? DayId);

public record PresenceDto(Guid TripId, List<ViewerDto> Viewers);

/// <summary>Eventi che il server invia ai client collegati.</summary>
public interface ITripClient
{
    Task TripChanged(TripChangedEvent change);

    Task Presence(PresenceDto presence);

    Task TripDeleted(Guid tripId);

    Task AccessRevoked(Guid tripId);

    Task NotificationsChanged();
}

/// <summary>
/// Canale in tempo reale dei viaggi (<c>/hubs/trips</c>). Il client entra nel viaggio che ha aperto, dice quale giornata
/// sta guardando e riceve modifiche e presenza degli altri. Le modifiche si fanno sempre con l'API REST.
/// </summary>
[Authorize]
public class TripHub(TripMutator trips, PresenceTracker presence, HubConnections connections) : Hub<ITripClient>
{
    public static string Group(Guid tripId) => $"trip:{tripId}";

    /// <summary>Tutte le connessioni di un utente, per le notifiche.</summary>
    public static string UserGroup(Guid userId) => $"user:{userId}";

    public override async Task OnConnectedAsync()
    {
        var userId = Context.User!.GetUserId();
        connections.Add(userId, Context);
        await Groups.AddToGroupAsync(Context.ConnectionId, UserGroup(userId));
        await base.OnConnectedAsync();
    }

    /// <summary>Entra nel viaggio: restituisce chi lo sta guardando, oppure un errore se non si partecipa.</summary>
    public async Task<PresenceDto> JoinTrip(Guid tripId, Guid? dayId)
    {
        var userId = Context.User!.GetUserId();
        if (await trips.GetRoleAsync(tripId, userId) is null)
            throw new HubException("Non partecipi a questo viaggio.");

        await Groups.AddToGroupAsync(Context.ConnectionId, Group(tripId));
        presence.Set(Context.ConnectionId, tripId, userId, DisplayName(), dayId);
        // Tolto dal viaggio tra il controllo e l'ingresso: chi lo ha tolto non poteva ancora vedere questa connessione.
        if (await trips.GetRoleAsync(tripId, userId) is null)
        {
            await Groups.RemoveFromGroupAsync(Context.ConnectionId, Group(tripId));
            presence.Remove(Context.ConnectionId, tripId);
            throw new HubException("Non partecipi a questo viaggio.");
        }
        return await BroadcastAsync(tripId);
    }

    public async Task ViewDay(Guid tripId, Guid? dayId)
    {
        if (presence.Update(Context.ConnectionId, tripId, dayId))
            await BroadcastAsync(tripId);
    }

    public async Task LeaveTrip(Guid tripId)
    {
        await Groups.RemoveFromGroupAsync(Context.ConnectionId, Group(tripId));
        if (presence.Remove(Context.ConnectionId, tripId))
            await BroadcastAsync(tripId);
    }

    public override async Task OnDisconnectedAsync(Exception? exception)
    {
        connections.Remove(Context.ConnectionId);
        foreach (var tripId in presence.RemoveConnection(Context.ConnectionId))
            await BroadcastAsync(tripId);
        await base.OnDisconnectedAsync(exception);
    }

    private string DisplayName() => Context.User?.FindFirst(JwtRegisteredClaimNames.Name)?.Value ?? "Partecipante";

    private async Task<PresenceDto> BroadcastAsync(Guid tripId)
    {
        var dto = presence.Of(tripId);
        await Clients.Group(Group(tripId)).Presence(dto);
        return dto;
    }
}

/// <summary>
/// Presenza in memoria, per connessione. Basta con una sola istanza dell'API; con più istanze servirebbe un backplane (es. Redis).
/// </summary>
public class PresenceTracker
{
    private record Entry(Guid TripId, Guid UserId, string DisplayName, Guid? DayId, long Seen);

    private readonly ConcurrentDictionary<(string Connection, Guid TripId), Entry> _entries = new();
    private long _clock;

    public void Set(string connection, Guid tripId, Guid userId, string displayName, Guid? dayId) =>
        _entries[(connection, tripId)] = new Entry(tripId, userId, displayName, dayId, Interlocked.Increment(ref _clock));

    public bool Update(string connection, Guid tripId, Guid? dayId)
    {
        if (!_entries.TryGetValue((connection, tripId), out var entry))
            return false;
        _entries[(connection, tripId)] = entry with { DayId = dayId, Seen = Interlocked.Increment(ref _clock) };
        return true;
    }

    public bool Remove(string connection, Guid tripId) => _entries.TryRemove((connection, tripId), out _);

    /// <summary>Toglie tutte le presenze della connessione; restituisce i viaggi interessati.</summary>
    public List<Guid> RemoveConnection(string connection)
    {
        var trips = new List<Guid>();
        foreach (var key in _entries.Keys.Where(k => k.Connection == connection))
            if (_entries.TryRemove(key, out var entry))
                trips.Add(entry.TripId);
        return trips;
    }

    /// <summary>Connessioni di un utente su un viaggio (per toglierle dal gruppo quando perde l'accesso).</summary>
    public List<string> ConnectionsOf(Guid tripId, Guid userId) =>
        _entries.Where(e => e.Key.TripId == tripId && e.Value.UserId == userId).Select(e => e.Key.Connection).ToList();

    /// <summary>Un utente con più schede aperte compare una volta, con la giornata guardata più di recente.</summary>
    public PresenceDto Of(Guid tripId) => new(
        tripId,
        _entries.Values
            .Where(e => e.TripId == tripId)
            .GroupBy(e => e.UserId)
            .Select(g => g.MaxBy(e => e.Seen)!)
            .OrderBy(e => e.DisplayName)
            .Select(e => new ViewerDto(e.UserId, e.DisplayName, e.DayId))
            .ToList());
}

/// <summary>
/// Connessioni aperte, per utente: quando un account viene bloccato o eliminato si chiudono dal server
/// (<see cref="HubCallerContext.Abort"/>), altrimenti continuerebbe a ricevere presenze e avvisi fino alla riconnessione.
/// </summary>
public class HubConnections
{
    private readonly ConcurrentDictionary<string, (Guid UserId, HubCallerContext Context)> _open = new();

    public void Add(Guid userId, HubCallerContext context) => _open[context.ConnectionId] = (userId, context);

    public void Remove(string connectionId) => _open.TryRemove(connectionId, out _);

    /// <summary>Chiude tutte le connessioni dell'utente; restituisce quante erano.</summary>
    public int Abort(Guid userId)
    {
        var closed = 0;
        foreach (var (id, (user, context)) in _open)
        {
            if (user != userId)
                continue;
            context.Abort();
            _open.TryRemove(id, out _);
            closed++;
        }
        return closed;
    }
}

/// <summary>Avvisi in tempo reale via SignalR; le notifiche nuove partono anche come notifiche push.</summary>
public class SignalRTripNotifier(IHubContext<TripHub, ITripClient> hub, PresenceTracker presence, PushQueue push, HubConnections connections) : ITripNotifier
{
    public Task TripChangedAsync(TripChangedEvent change, CancellationToken ct = default) =>
        hub.Clients.Group(TripHub.Group(change.TripId)).TripChanged(change);

    public Task TripDeletedAsync(Guid tripId, Guid byUserId, CancellationToken ct = default) =>
        hub.Clients.Group(TripHub.Group(tripId)).TripDeleted(tripId);

    public async Task AccessRevokedAsync(Guid tripId, Guid userId, CancellationToken ct = default)
    {
        foreach (var connection in presence.ConnectionsOf(tripId, userId))
        {
            await hub.Clients.Client(connection).AccessRevoked(tripId);
            await hub.Groups.RemoveFromGroupAsync(connection, TripHub.Group(tripId), ct);
            presence.Remove(connection, tripId);
        }
        await hub.Clients.Group(TripHub.Group(tripId)).Presence(presence.Of(tripId));
    }

    public Task NotificationsChangedAsync(IReadOnlyCollection<Guid> userIds, CancellationToken ct = default)
    {
        push.Enqueue(userIds);
        return hub.Clients.Groups(userIds.Select(TripHub.UserGroup).ToList()).NotificationsChanged();
    }

    public Task UserRevokedAsync(Guid userId, CancellationToken ct = default)
    {
        connections.Abort(userId);
        return Task.CompletedTask;
    }
}
