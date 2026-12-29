using Microsoft.EntityFrameworkCore;
using NetTopologySuite.Geometries;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Trips;

/// <param name="DayId">Giornata in cui stava; null se non c'è più: per recuperarla se ne sceglie un'altra.</param>
/// <param name="RestorableUntil">Fino a quando si può recuperare.</param>
public record DeletedStopDto(Guid StopId, string Name, Guid? DayId, DateOnly? Date, Guid? DeletedByUserId, string? DeletedByName, DateTimeOffset DeletedAt,
    DateTimeOffset RestorableUntil);

/// <param name="DayId">Giornata in cui rimetterla; assente = quella di prima.</param>
public record StopRestoreInput(Guid? DayId = null);

/// <summary>Tappe eliminate: copia al momento dell'eliminazione, elenco e recupero entro 30 giorni.</summary>
public class DeletedStopService(IAppDbContext db, TripService trips, TripMutator mutator, TimeProvider clock)
{
    private static readonly GeometryFactory Geometry = new(new PrecisionModel(), 4326);

    /// <summary>Tappe che si possono ancora recuperare, dall'ultima eliminata.</summary>
    public async Task<ServiceResult<List<DeletedStopDto>>> ListAsync(Guid userId, Guid tripId, CancellationToken ct = default)
    {
        if (await mutator.GetRoleAsync(tripId, userId, ct) is null)
            return ServiceResult<List<DeletedStopDto>>.NotFound();
        var limit = clock.GetUtcNow() - DeletedStop.KeepFor;
        var copies = await db.DeletedStops.AsNoTracking()
            .Where(d => d.TripId == tripId && d.DeletedAt > limit)
            .OrderByDescending(d => d.DeletedAt)
            .Select(d => new
            {
                Copy = d,
                Date = db.TripDays.Where(x => x.Id == d.DayId && x.TripId == tripId).Select(x => (DateOnly?)x.Date).FirstOrDefault(),
                By = db.Users.Where(u => u.Id == d.DeletedByUserId).Select(u => u.DisplayName).FirstOrDefault(),
            })
            .ToListAsync(ct);
        return ServiceResult<List<DeletedStopDto>>.Ok([.. copies.Select(c => new DeletedStopDto(c.Copy.StopId, c.Copy.Content.Name,
            c.Date is null ? null : c.Copy.DayId, c.Date, c.Copy.DeletedByUserId, c.By, c.Copy.DeletedAt, c.Copy.DeletedAt + DeletedStop.KeepFor))]);
    }

    /// <summary>
    /// Copia la tappa prima di eliminarla: dopo, le chiavi esterne hanno già tolto voti e collegamenti.
    /// </summary>
    internal static async Task KeepAsync(IAppDbContext db, TripMutation m, Stop stop, Guid? previousStopId, CancellationToken ct)
    {
        var id = stop.Id;
        var reviews = await db.StopReviews.AsNoTracking().Where(r => r.StopId == id)
            .Select(r => new StopReviewCopy(r.UserId, r.Rating, r.Comment, r.UpdatedAt)).ToListAsync(ct);
        db.DeletedStops.Add(new DeletedStop
        {
            StopId = id,
            TripId = m.TripId,
            DayId = stop.DayId,
            DeletedByUserId = m.UserId,
            DeletedAt = m.Now,
            ReviewedBy = [.. reviews.Select(r => r.UserId)],
            Content = new StopCopy(
                stop.Name,
                stop.Location.Y,
                stop.Location.X,
                stop.Address,
                stop.Category,
                stop.OpeningHours,
                stop.PlaceId,
                stop.SortOrder,
                previousStopId,
                stop.DurationMinutes,
                stop.FixedTime,
                stop.ArrivalMode,
                stop.RouteOption,
                [.. stop.Via],
                stop.Notes,
                stop.VisitedAt,
                stop.VisitedByUserId,
                stop.Outdoor,
                reviews,
                await db.Expenses.Where(e => e.StopId == id).Select(e => e.Id).ToListAsync(ct),
                await db.Attachments.Where(a => a.StopId == id).Select(a => a.Id).ToListAsync(ct),
                await db.Proposals.Where(p => p.StopId == id).Select(p => p.Id).ToListAsync(ct),
                await db.TripPhotos.Where(p => p.StopId == id).Select(p => p.Id).ToListAsync(ct),
                await db.Journeys.Where(j => j.TripId == m.TripId && j.Placement != null && j.Placement.AfterStopId == id).Select(j => j.Id).ToListAsync(ct)),
        });
    }

    /// <summary>
    /// Rimette la tappa dov'era, con i suoi voti. Spese, documenti, proposte e foto si ricollegano solo se nel frattempo
    /// non sono stati collegati ad altro.
    /// </summary>
    public Task<ServiceResult<TripDto>> RestoreAsync(Guid userId, Guid tripId, Guid stopId, StopRestoreInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, async m =>
        {
            if (await db.TripDays.AnyAsync(d => d.TripId == tripId && d.Stops.Any(s => s.Id == stopId), ct))
                return ServiceResult<bool>.Conflict("La tappa è già stata recuperata.");
            var copy = await db.DeletedStops.FirstOrDefaultAsync(d => d.StopId == stopId && d.TripId == tripId, ct);
            if (copy is null || copy.DeletedAt <= m.Now - DeletedStop.KeepFor)
                return ServiceResult<bool>.Conflict("Questa tappa non si può più recuperare.");

            var dayId = input.DayId ?? copy.DayId;
            var day = await db.TripDays.Include(d => d.Stops).FirstOrDefaultAsync(d => d.Id == dayId && d.TripId == tripId, ct);
            if (day is null)
                return ServiceResult<bool>.Invalid(new() { ["dayId"] = ["La giornata della tappa non c’è più: scegline un’altra."] });
            if (day.Stops.Count >= TripPlanService.MaxStopsPerDay)
                return ServiceResult<bool>.Invalid(new() { ["dayId"] = [$"Una giornata può avere al massimo {TripPlanService.MaxStopsPerDay} tappe."] });

            var c = copy.Content;
            var sameDay = day.Id == copy.DayId;
            var stop = new Stop
            {
                Id = stopId,
                DayId = day.Id,
                // Il luogo salvato può essere stato eliminato: la tappa ha comunque la sua copia dei dati.
                PlaceId = await db.Places.Where(p => p.Id == c.PlaceId).Select(p => (Guid?)p.Id).FirstOrDefaultAsync(ct),
                Name = c.Name,
                Location = Geometry.CreatePoint(new Coordinate(c.Longitude, c.Latitude)),
                Address = c.Address,
                Category = c.Category,
                OpeningHours = c.OpeningHours,
                DurationMinutes = c.DurationMinutes,
                FixedTime = c.FixedTime,
                ArrivalMode = c.ArrivalMode,
                RouteOption = c.RouteOption,
                Via = [.. c.Via],
                Notes = c.Notes,
                VisitedAt = c.VisitedAt,
                VisitedByUserId = await db.Users.Where(u => u.Id == c.VisitedByUserId).Select(u => (Guid?)u.Id).FirstOrDefaultAsync(ct),
                Outdoor = c.Outdoor,
            };
            var ordered = day.Stops.OrderBy(s => s.SortOrder).ToList();
            var before = TripPlanService.Predecessors(ordered);
            // In un'altra giornata la tratta parte da un altro punto: il percorso scelto non vale più.
            if (sameDay)
                before[stopId] = c.PreviousStopId;
            var previous = ordered.FindIndex(s => s.Id == c.PreviousStopId);
            ordered.Insert(!sameDay ? ordered.Count : previous >= 0 ? previous + 1 : Math.Clamp(c.SortOrder, 0, ordered.Count), stop);
            TripPlanService.Renumber(ordered, before);
            db.Stops.Add(stop);
            day.Stops.Add(stop);

            var members = await db.TripMembers.Where(x => x.TripId == tripId).Select(x => x.UserId).ToListAsync(ct);
            db.StopReviews.AddRange(c.Reviews.Where(r => members.Contains(r.UserId)).Select(r => new StopReview
            {
                TripId = tripId, StopId = stopId, UserId = r.UserId, Rating = r.Rating, Comment = r.Comment, UpdatedAt = r.UpdatedAt,
            }));
            db.DeletedStops.Remove(copy);
            if (sameDay)
                foreach (var journey in await db.Journeys.Where(j => j.TripId == tripId && c.JourneyIds.Contains(j.Id) && j.Placement != null
                             && j.Placement.DayId == day.Id && j.Placement.AfterStopId == c.PreviousStopId).ToListAsync(ct))
                    journey.Placement = journey.Placement! with { AfterStopId = stopId };
            // Prima la tappa, poi chi la indica: le chiavi esterne si controllano subito.
            await db.SaveChangesAsync(ct);

            var (oldDay, newDay) = (copy.DayId, day.Id);
            await db.Expenses.Where(e => e.TripId == tripId && c.ExpenseIds.Contains(e.Id) && e.StopId == null && e.JourneyLegId == null
                    && (e.DayId == null || e.DayId == oldDay))
                .ExecuteUpdateAsync(s => s.SetProperty(e => e.StopId, stopId).SetProperty(e => e.DayId, newDay), ct);
            await db.Attachments.Where(a => a.TripId == tripId && c.AttachmentIds.Contains(a.Id) && a.StopId == null && a.LodgingId == null
                    && a.JourneyLegId == null && (a.DayId == null || a.DayId == oldDay))
                .ExecuteUpdateAsync(s => s.SetProperty(a => a.StopId, stopId).SetProperty(a => a.DayId, newDay), ct);
            await db.Proposals.Where(p => p.TripId == tripId && c.ProposalIds.Contains(p.Id) && p.StopId == null && p.WinnerOptionId != null)
                .ExecuteUpdateAsync(s => s.SetProperty(p => p.StopId, stopId).SetProperty(p => p.DayId, newDay), ct);
            await db.TripPhotos.Where(p => p.TripId == tripId && c.PhotoIds.Contains(p.Id) && p.StopId == null)
                .ExecuteUpdateAsync(s => s.SetProperty(p => p.StopId, stopId), ct);

            m.Restore("stop", stopId);
            m.Upsert("day", day.Id);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    /// <summary>Toglie dalle copie i voti di chi elimina l'account.</summary>
    internal static async Task ForgetReviewsAsync(IAppDbContext db, Guid userId, CancellationToken ct)
    {
        foreach (var copy in await db.DeletedStops.Where(d => d.ReviewedBy.Contains(userId)).ToListAsync(ct))
        {
            copy.ReviewedBy = [.. copy.ReviewedBy.Where(id => id != userId)];
            copy.Content = copy.Content with { Reviews = [.. copy.Content.Reviews.Where(r => r.UserId != userId)] };
        }
        await db.SaveChangesAsync(ct);
    }
}
