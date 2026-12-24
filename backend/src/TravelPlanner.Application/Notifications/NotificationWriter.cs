using Microsoft.EntityFrameworkCore;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Notifications;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Notifications;

/// <summary>
/// Notifica chiesta da un servizio durante una modifica (vedi <see cref="TripMutation.Notify"/>). Con
/// <see cref="ReplaceFor"/> prende il posto di quella non ancora letta sullo stesso elemento.
/// </summary>
public record PendingNotification(Guid Recipient, NotificationKind Kind, string? Subject, decimal? Amount, string? Currency, TripRole? Role, string? Detail = null,
    string? Place = null, Guid? ReplaceFor = null);

/// <summary>
/// Scrive le notifiche di una modifica nella stessa transazione, così non si perdono né si duplicano.
/// Le modifiche al programma (e le voci del diario) diventano una sola notifica per autore, che le conta finché non
/// viene letta.
/// </summary>
public class NotificationWriter(IAppDbContext db)
{
    /// <summary>Entità del programma: cambiarle avvisa tutti gli altri partecipanti.</summary>
    private static readonly HashSet<string> PlanEntities = ["trip", "day", "daysettings", "stop", "lodging", "journey", "journeyleg", "journeydefaults"];

    /// <summary>Aggiunge le notifiche (senza salvare) e restituisce chi le riceve.</summary>
    public async Task<List<Guid>> WriteAsync(TripMutation m, CancellationToken ct)
    {
        var explicitOnes = m.Notifications.Where(n => n.Recipient != m.UserId).ToList();
        if (explicitOnes.Count > 0)
        {
            // Chi ha eliminato l'account resta citato nelle spese, ma non legge più niente.
            var ids = explicitOnes.Select(n => n.Recipient).ToHashSet();
            var deleted = await db.Users.Where(u => ids.Contains(u.Id) && u.DeletedAt != null).Select(u => u.Id).ToListAsync(ct);
            explicitOnes.RemoveAll(n => deleted.Contains(n.Recipient));
        }
        var grouped = m.GroupedNotifications.ToList();
        if (!m.QuietPlan && m.Changes.Any(c => PlanEntities.Contains(c.Entity)))
            grouped.Add(NotificationKind.TripChanged);
        if (explicitOnes.Count == 0 && grouped.Count == 0)
            return [];

        var tripName = await db.Trips.Where(t => t.Id == m.TripId).Select(t => t.Name).FirstAsync(ct);
        // Il nome può essere appena cambiato in questa modifica.
        tripName = db.ChangeTracker.Entries<Trip>().FirstOrDefault(e => e.Entity.Id == m.TripId)?.Entity.Name ?? tripName;
        var actorName = await ActorNameAsync(m.UserId, ct);

        var recipients = new HashSet<Guid>();
        foreach (var n in explicitOnes)
        {
            var subject = Trim(n.Subject);
            if (n.ReplaceFor is { } entityId && await db.Notifications.FirstOrDefaultAsync(x => x.UserId == n.Recipient && x.TripId == m.TripId && x.Kind == n.Kind
                    && x.EntityId == entityId && x.ReadAt == null, ct) is { } previous)
            {
                // Stessa notifica non ancora letta: si aggiorna (e, con la data nuova, si manda di nuovo sul telefono).
                (previous.ActorId, previous.ActorName, previous.TripName) = (m.UserId, actorName, tripName);
                (previous.Subject, previous.Detail, previous.Place, previous.Amount, previous.Currency) = (subject, Trim(n.Detail), Trim(n.Place), n.Amount, n.Currency);
                previous.CreatedAt = m.Now;
                recipients.Add(n.Recipient);
                continue;
            }
            db.Notifications.Add(new Notification
            {
                UserId = n.Recipient,
                TripId = m.TripId,
                TripName = tripName,
                Kind = n.Kind,
                ActorId = m.UserId,
                ActorName = actorName,
                EntityId = n.ReplaceFor,
                Subject = subject,
                Detail = Trim(n.Detail),
                Place = Trim(n.Place),
                Amount = n.Amount,
                Currency = n.Currency,
                Role = n.Role,
                CreatedAt = m.Now,
            });
            recipients.Add(n.Recipient);
        }

        foreach (var kind in grouped)
        {
            var members = await db.TripMembers.Where(x => x.TripId == m.TripId && x.UserId != m.UserId).Select(x => x.UserId).ToListAsync(ct);
            var open = await db.Notifications
                .Where(n => n.TripId == m.TripId && n.Kind == kind && n.ActorId == m.UserId && n.ReadAt == null && members.Contains(n.UserId))
                .ToListAsync(ct);
            foreach (var member in members)
            {
                if (open.FirstOrDefault(n => n.UserId == member) is { } existing)
                {
                    existing.Count++;
                    existing.CreatedAt = m.Now;
                    existing.TripName = tripName;
                }
                else
                {
                    db.Notifications.Add(new Notification
                    {
                        UserId = member,
                        TripId = m.TripId,
                        TripName = tripName,
                        Kind = kind,
                        ActorId = m.UserId,
                        ActorName = actorName,
                        CreatedAt = m.Now,
                    });
                }
                recipients.Add(member);
            }
        }
        return [.. recipients];
    }

    /// <summary>Viaggio eliminato: avvisa gli altri partecipanti (senza salvare).</summary>
    public async Task<List<Guid>> TripDeletedAsync(Guid tripId, Guid actorId, DateTimeOffset now, CancellationToken ct)
    {
        var trip = await db.Trips.Where(t => t.Id == tripId).Select(t => new { t.Name, Members = t.Members.Select(x => x.UserId).ToList() }).FirstAsync(ct);
        var actorName = await ActorNameAsync(actorId, ct);
        var recipients = trip.Members.Where(id => id != actorId).ToList();
        foreach (var member in recipients)
            db.Notifications.Add(new Notification
            {
                UserId = member,
                TripId = null,
                TripName = trip.Name,
                Kind = NotificationKind.TripDeleted,
                ActorId = actorId,
                ActorName = actorName,
                CreatedAt = now,
            });
        return recipients;
    }

    private async Task<string> ActorNameAsync(Guid userId, CancellationToken ct) =>
        await db.Users.Where(u => u.Id == userId).Select(u => u.DisplayName).FirstOrDefaultAsync(ct) ?? "";

    private static string? Trim(string? text) => text is null ? null : Text.Truncate(text, Notification.SubjectMaxLength);
}
