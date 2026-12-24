using Microsoft.EntityFrameworkCore;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Domain.Notifications;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Notifications;

public record NotificationDto(
    Guid Id,
    NotificationKind Kind,
    Guid? TripId,
    string TripName,
    Guid? ActorId,
    string ActorName,
    string? Subject,
    string? Detail,
    decimal? Amount,
    string? Currency,
    TripRole? Role,
    int Count,
    DateTimeOffset CreatedAt,
    bool Read,
    string? Place = null);

public record NotificationsPageDto(List<NotificationDto> Items, int UnreadCount, bool HasMore);

public record UnreadCountDto(int Count);

/// <summary>Segna come lette: le notifiche indicate, quelle di un viaggio, oppure tutte (nessun campo).</summary>
public record MarkReadInput(List<Guid>? Ids, Guid? TripId);

/// <summary>Notifiche nell'app dell'utente corrente. Si tengono per <see cref="RetentionDays"/> giorni.</summary>
public class NotificationService(IAppDbContext db, TimeProvider clock)
{
    public const int RetentionDays = 90;
    public const int MaxPageSize = 100;

    public async Task<NotificationsPageDto> ListAsync(Guid userId, DateTimeOffset? before, Guid? beforeId, int? limit, CancellationToken ct = default)
    {
        await db.Notifications.Where(n => n.UserId == userId && n.CreatedAt < clock.GetUtcNow().AddDays(-RetentionDays)).ExecuteDeleteAsync(ct);

        var take = Math.Clamp(limit ?? 30, 1, MaxPageSize);
        var query = db.Notifications.AsNoTracking().Where(n => n.UserId == userId);
        // Pagina successiva: dopo l'ultima ricevuta (data e, a parità di data, identificativo).
        if (before is { } b)
            query = beforeId is { } id
                ? query.Where(n => n.CreatedAt < b || (n.CreatedAt == b && n.Id.CompareTo(id) < 0))
                : query.Where(n => n.CreatedAt < b);
        var items = await query
            .OrderByDescending(n => n.CreatedAt)
            .ThenByDescending(n => n.Id)
            .Take(take + 1)
            .Select(n => new NotificationDto(n.Id, n.Kind, n.TripId, n.TripName, n.ActorId, n.ActorName, n.Subject, n.Detail, n.Amount, n.Currency, n.Role, n.Count, n.CreatedAt, n.ReadAt != null, n.Place))
            .ToListAsync(ct);
        var hasMore = items.Count > take;
        return new NotificationsPageDto(items.Take(take).ToList(), await CountUnreadAsync(userId, ct), hasMore);
    }

    public async Task<UnreadCountDto> UnreadAsync(Guid userId, CancellationToken ct = default) => new(await CountUnreadAsync(userId, ct));

    public async Task<UnreadCountDto> MarkReadAsync(Guid userId, MarkReadInput input, CancellationToken ct = default)
    {
        var query = db.Notifications.Where(n => n.UserId == userId && n.ReadAt == null);
        // Un elenco vuoto non segna niente: solo senza elenco si segnano tutte.
        if (input.Ids is { } ids)
            query = query.Where(n => ids.Contains(n.Id));
        if (input.TripId is { } tripId)
            query = query.Where(n => n.TripId == tripId);
        var now = clock.GetUtcNow();
        await query.ExecuteUpdateAsync(s => s.SetProperty(n => n.ReadAt, now), ct);
        return new UnreadCountDto(await CountUnreadAsync(userId, ct));
    }

    private Task<int> CountUnreadAsync(Guid userId, CancellationToken ct) =>
        db.Notifications.CountAsync(n => n.UserId == userId && n.ReadAt == null, ct);
}
