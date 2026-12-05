using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Realtime;
using TravelPlanner.Application.Trips;
using TravelPlanner.Application.Weather;
using TravelPlanner.Domain.Notifications;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Notifications;

/// <summary>
/// Promemoria dei conti aperti a viaggio finito: a chi deve dare o ricevere, il giorno dopo la fine e poi ogni
/// <see cref="TripMember.DebtReminderDays"/> giorni, tra le 10 e le 20 dell'ora del viaggio, finché i conti non tornano
/// o finché non li spegne. Contano solo i rimborsi tra partecipanti attuali (<see cref="Balances.BetweenMembers"/>):
/// quelli con chi è uscito dal viaggio restano nella scheda Spese, da saldare, senza promemoria.
/// </summary>
public class DebtReminderService(
    IAppDbContext db,
    ITripNotifier notifier,
    TimeProvider clock,
    BackgroundJobMonitor monitor,
    ILogger<DebtReminderService> logger)
{
    public static readonly TimeOnly SendFrom = new(10, 0);
    public static readonly TimeOnly SendTo = new(20, 0);

    /// <summary>Controllo periodico dei viaggi finiti; restituisce i promemoria inviati.</summary>
    public async Task<int> CheckAsync(CancellationToken ct = default)
    {
        var now = clock.GetUtcNow();
        // "Finito" dipende dal fuso del viaggio: si prende largo e si filtra dopo. L'intervallo più breve è di 3 giorni.
        var utcToday = DateOnly.FromDateTime(now.UtcDateTime);
        var recent = now.AddDays(-2);
        var trips = await db.Trips.AsNoTracking()
            .Where(t => t.EndDate <= utcToday && t.Expenses.Any())
            .Where(t => t.Members.Any(m => m.DebtReminderDays > 0 && (m.DebtReminderSentAt == null || m.DebtReminderSentAt < recent)))
            .Select(t => t.Id)
            .ToListAsync(ct);

        var sent = 0;
        var failures = 0;
        string? lastError = null;
        foreach (var tripId in trips)
        {
            try
            {
                sent += await CheckTripAsync(tripId, now, ct);
            }
            catch (Exception e) when (e is not OperationCanceledException)
            {
                // Un viaggio che non si riesce a controllare non blocca gli altri.
                logger.LogWarning(e, "Promemoria dei conti non riuscito per il viaggio {TripId}", tripId);
                db.ChangeTracker.Clear();
                failures++;
                lastError = e.Message;
            }
        }
        monitor.Report(BackgroundJob.DebtReminders, failures, lastError, sent);
        return sent;
    }

    private async Task<int> CheckTripAsync(Guid tripId, DateTimeOffset now, CancellationToken ct)
    {
        var trip = await db.Trips
            .Include(t => t.Members).ThenInclude(m => m.User)
            .Include(t => t.Expenses)
            .FirstAsync(t => t.Id == tripId, ct);
        var zone = WeatherService.Zone(trip);
        var local = TimeZoneInfo.ConvertTime(now, zone).DateTime;
        var today = DateOnly.FromDateTime(local);
        var time = TimeOnly.FromDateTime(local);
        if (today <= trip.EndDate || time < SendFrom || time >= SendTo)
            return 0;

        var members = trip.Members.Select(m => m.UserId).ToList();
        var settlements = Balances.BetweenMembers(Balances.Settle(trip.Expenses, members), members);
        if (settlements.Count == 0)
            return 0;

        var due = trip.Members.Where(m => m.DebtReminderDays > 0 && m.User is { IsActive: true, DeletedAt: null })
            .Where(m => m.DebtReminderSentAt is not { } last || DateOnly.FromDateTime(TimeZoneInfo.ConvertTime(last, zone).DateTime).AddDays(m.DebtReminderDays) <= today)
            .Select(m => (Member: m, Mine: settlements.Where(s => s.From == m.UserId || s.To == m.UserId).ToList()))
            .Where(x => x.Mine.Count > 0)
            .ToList();
        if (due.Count == 0)
            return 0;

        var names = trip.Members.ToDictionary(m => m.UserId, m => m.User.DisplayName);
        foreach (var (member, mine) in due)
        {
            // Con il calcolo dei rimborsi una persona o dà o riceve, mai le due cose insieme.
            var cents = mine.Sum(s => s.To == member.UserId ? s.Cents : -s.Cents);
            var other = mine[0].From == member.UserId ? mine[0].To : mine[0].From;
            db.Notifications.Add(new Notification
            {
                UserId = member.UserId,
                TripId = trip.Id,
                TripName = trip.Name,
                Kind = NotificationKind.DebtReminder,
                ActorName = "",
                Subject = mine.Count == 1 ? names[other] : null,
                Amount = cents / 100m,
                Currency = trip.Currency,
                Count = mine.Count,
                CreatedAt = now,
            });
            member.DebtReminderSentAt = now;
        }
        await db.SaveChangesAsync(ct);

        var recipients = due.Select(x => x.Member.UserId).ToList();
        try
        {
            await notifier.NotificationsChangedAsync(recipients, ct);
        }
        catch (Exception e) when (e is not OperationCanceledException)
        {
            logger.LogWarning(e, "Avviso in tempo reale non inviato per i conti del viaggio {TripId}", trip.Id);
        }
        return recipients.Count;
    }
}
