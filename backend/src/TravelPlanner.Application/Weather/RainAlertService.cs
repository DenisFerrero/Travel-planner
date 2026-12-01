using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Realtime;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Notifications;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Weather;

/// <summary>
/// Avvisi di pioggia al gruppo: la sera prima (18–22) per la giornata di domani, oppure la mattina (6–11) per
/// quella di oggi, se sulle tappe all'aperto è prevista pioggia nelle ore della visita. Un solo avviso per giornata.
/// </summary>
public class RainAlertService(
    IAppDbContext db,
    WeatherService weather,
    ITripNotifier notifier,
    IOptions<WeatherOptions> options,
    TimeProvider clock,
    BackgroundJobMonitor monitor,
    ILogger<RainAlertService> logger)
{
    public static readonly TimeOnly EveningFrom = new(18, 0);
    public static readonly TimeOnly EveningTo = new(22, 0);
    public static readonly TimeOnly MorningFrom = new(6, 0);
    public static readonly TimeOnly MorningTo = new(11, 0);

    /// <summary>Controllo periodico di tutti i viaggi in corso o in partenza; restituisce gli avvisi inviati.</summary>
    public async Task<int> CheckAsync(CancellationToken ct = default)
    {
        if (!options.Value.Enabled || !options.Value.RainAlerts)
            return 0;

        // Oggi e domani dipendono dal fuso del viaggio: si prendono largo e si filtra dopo.
        var utcToday = DateOnly.FromDateTime(clock.GetUtcNow().UtcDateTime);
        var trips = await db.TripDays.AsNoTracking()
            .Where(d => d.Date >= utcToday.AddDays(-1) && d.Date <= utcToday.AddDays(2) && d.Stops.Any())
            .Where(d => !db.RainAlerts.Any(a => a.DayId == d.Id && a.Date == d.Date))
            .Select(d => d.TripId)
            .Distinct()
            .ToListAsync(ct);

        var sent = 0;
        var failures = 0;
        string? lastError = null;
        foreach (var tripId in trips)
        {
            try
            {
                if (await CheckTripAsync(tripId, ct))
                    sent++;
            }
            catch (Exception e) when (e is not OperationCanceledException)
            {
                // Un viaggio che non si riesce a controllare non blocca gli altri.
                logger.LogWarning(e, "Controllo della pioggia non riuscito per il viaggio {TripId}", tripId);
                db.ChangeTracker.Clear();
                failures++;
                lastError = e.Message;
            }
        }
        monitor.Report(BackgroundJob.RainAlerts, failures, lastError, sent);
        return sent;
    }

    private async Task<bool> CheckTripAsync(Guid tripId, CancellationToken ct)
    {
        var trip = await weather.LoadTripAsync(tripId, ct);
        var now = clock.GetUtcNow();
        var local = TimeZoneInfo.ConvertTime(now, WeatherService.Zone(trip)).DateTime;
        var today = DateOnly.FromDateTime(local);
        var time = TimeOnly.FromDateTime(local);

        var date = time >= EveningFrom && time < EveningTo ? today.AddDays(1)
            : time >= MorningFrom && time < MorningTo ? today
            : (DateOnly?)null;
        if (date is null || trip.Days.FirstOrDefault(d => d.Date == date) is not { } day || !day.Stops.Any(s => s.IsOutdoor))
            return false;
        if (await db.RainAlerts.AnyAsync(a => a.DayId == day.Id && a.Date == day.Date, ct))
            return false;

        var rain = (await weather.RainAsync(trip, [day], ct)).GetValueOrDefault(day.Id) ?? [];
        // La mattina contano solo le tappe in cui la pioggia deve ancora arrivare.
        var minute = time.Hour * 60 + time.Minute;
        if (day.Date == today)
            rain = rain.Where(r => r.FromMinute >= minute).ToList();
        if (rain.Count == 0)
            return false;

        var from = rain.Min(r => r.FromMinute);
        db.RainAlerts.Add(new RainAlert { DayId = day.Id, Date = day.Date, TripId = trip.Id, SentAt = now, FromMinute = from, Stops = rain.Count });
        var members = await db.TripMembers.Where(m => m.TripId == trip.Id).Select(m => m.UserId).ToListAsync(ct);
        foreach (var member in members)
            db.Notifications.Add(new Notification
            {
                UserId = member,
                TripId = trip.Id,
                TripName = trip.Name,
                Kind = NotificationKind.RainExpected,
                ActorName = "",
                Subject = day.Date.ToString("yyyy-MM-dd"),
                Detail = Times.Format(new TimeOnly(from / 60 % 24, from % 60)),
                Amount = rain.Max(r => r.Probability),
                Count = rain.Count,
                CreatedAt = now,
            });
        try
        {
            await db.SaveChangesAsync(ct);
        }
        catch (DbUpdateException e)
        {
            // Di solito un'altra istanza dell'API ha appena inviato lo stesso avviso.
            logger.LogWarning(e, "Avviso di pioggia non salvato per il viaggio {TripId}", trip.Id);
            db.ChangeTracker.Clear();
            return false;
        }

        try
        {
            await notifier.NotificationsChangedAsync(members, ct);
        }
        catch (Exception e) when (e is not OperationCanceledException)
        {
            logger.LogWarning(e, "Avviso in tempo reale non inviato per la pioggia nel viaggio {TripId}", trip.Id);
        }
        return true;
    }
}
