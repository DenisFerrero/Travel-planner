using Microsoft.EntityFrameworkCore;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Places;
using TravelPlanner.Domain.Notifications;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Trips;

/// <summary>
/// Ricordi del viaggio mentre lo si fa: "ci siamo stati" sulle tappe (spunta del gruppo, la mette chi può modificare),
/// voti personali alle tappe e diario delle giornate (li scrive ogni partecipante, anche in sola lettura, per sé).
/// Niente di tutto questo cambia il programma: non genera notifiche di modifica, solo quelle del diario.
/// </summary>
public class DiaryService(IAppDbContext db, TripService trips)
{
    /// <summary>Segna (o toglie) "ci siamo stati" su una tappa. Ripetere la richiesta non cambia chi l'ha segnata.</summary>
    public Task<ServiceResult<TripDto>> SetVisitedAsync(Guid userId, Guid tripId, Guid stopId, bool visited, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, async m =>
        {
            var stop = await StopAsync(tripId, stopId, ct);
            if (stop is null)
                return ServiceResult<bool>.NotFound();
            if (visited && stop.VisitedAt is null)
            {
                stop.VisitedAt = m.Now;
                stop.VisitedByUserId = userId;
            }
            else if (!visited)
            {
                stop.VisitedAt = null;
                stop.VisitedByUserId = null;
            }
            m.Upsert("visit", stop.Id);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    /// <summary>Voto di <paramref name="forUserId"/>, che deve essere chi fa la richiesta.</summary>
    public Task<ServiceResult<TripDto>> SetReviewAsync(Guid userId, Guid tripId, Guid stopId, Guid forUserId, StopReviewInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Viewer, async m =>
        {
            if (forUserId != userId)
                return ServiceResult<bool>.Forbidden();
            if (await StopAsync(tripId, stopId, ct) is null)
                return ServiceResult<bool>.NotFound();
            var errors = new ValidationErrors();
            errors.Require(input.Rating is >= 1 and <= 5, "rating", "Il voto va da 1 a 5 stelle.");
            errors.Require(input.Comment is not { Length: > StopReview.MaxCommentLength }, "comment", "Il commento può avere al massimo 280 caratteri.");
            if (errors.Any)
                return ServiceResult<bool>.Invalid(errors.ToDictionary());

            var review = await db.StopReviews.FirstOrDefaultAsync(r => r.StopId == stopId && r.UserId == userId, ct);
            if (review is null)
            {
                review = new StopReview { TripId = tripId, StopId = stopId, UserId = userId };
                db.StopReviews.Add(review);
            }
            review.Rating = input.Rating!.Value;
            review.Comment = Text.Clean(input.Comment);
            review.UpdatedAt = m.Now;
            m.Upsert("review", ReviewKey(stopId, userId));
            return ServiceResult<bool>.Ok(true);
        }, ct);

    public Task<ServiceResult<TripDto>> DeleteReviewAsync(Guid userId, Guid tripId, Guid stopId, Guid forUserId, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Viewer, async m =>
        {
            if (forUserId != userId)
                return ServiceResult<bool>.Forbidden();
            // Già tolto (es. dalla coda offline ripetuta): nessuna modifica.
            if (await db.StopReviews.FirstOrDefaultAsync(r => r.TripId == tripId && r.StopId == stopId && r.UserId == userId, ct) is { } review)
            {
                db.StopReviews.Remove(review);
                m.Delete("review", ReviewKey(stopId, userId));
            }
            return ServiceResult<bool>.Ok(true);
        }, ct);

    public Task<ServiceResult<TripDto>> CreateEntryAsync(Guid userId, Guid tripId, DiaryEntryInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Viewer, async m =>
        {
            if (input.Id is { } id && await db.DiaryEntries.AsNoTracking().FirstOrDefaultAsync(e => e.Id == id, ct) is { } existing)
            {
                // Stessa voce inviata di nuovo (es. coda offline ripetuta): nessuna modifica.
                return existing.TripId == tripId && existing.UserId == userId
                    ? ServiceResult<bool>.Ok(true)
                    : ServiceResult<bool>.Conflict("Esiste già una voce con questo identificativo.");
            }
            var errors = new ValidationErrors();
            var dayExists = input.DayId is { } dayId && await db.TripDays.AnyAsync(d => d.Id == dayId && d.TripId == tripId, ct);
            errors.Require(dayExists, "dayId", "Scegli una giornata del viaggio.");
            var text = ValidateText(input.Text, errors);
            if (errors.Any)
                return ServiceResult<bool>.Invalid(errors.ToDictionary());
            if (await db.DiaryEntries.CountAsync(e => e.DayId == input.DayId && e.UserId == userId, ct) >= DiaryEntry.MaxEntriesPerPersonPerDay)
                return ServiceResult<bool>.Invalid(new() { ["text"] = [$"Puoi scrivere al massimo {DiaryEntry.MaxEntriesPerPersonPerDay} voci al giorno nel diario."] });

            var entry = new DiaryEntry
            {
                Id = input.Id ?? Guid.CreateVersion7(),
                TripId = tripId,
                DayId = input.DayId!.Value,
                UserId = userId,
                Text = text!,
                CreatedAt = m.Now,
                UpdatedAt = m.Now,
            };
            db.DiaryEntries.Add(entry);
            Record(m, entry);
            m.NotifyAll(NotificationKind.DiaryAdded);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    public Task<ServiceResult<TripDto>> UpdateEntryAsync(Guid userId, Guid tripId, Guid entryId, DiaryEntryInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Viewer, async m =>
        {
            var entry = await db.DiaryEntries.FirstOrDefaultAsync(e => e.Id == entryId && e.TripId == tripId, ct);
            if (entry is null)
                return ServiceResult<bool>.NotFound();
            // Solo l'autore la modifica: non ci sono conflitti con gli altri, vale l'ultima versione.
            if (entry.UserId != userId)
                return ServiceResult<bool>.Forbidden();
            var errors = new ValidationErrors();
            var text = ValidateText(input.Text, errors);
            if (errors.Any)
                return ServiceResult<bool>.Invalid(errors.ToDictionary());
            entry.Text = text!;
            entry.UpdatedAt = m.Now;
            Record(m, entry);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    /// <summary>La propria voce; il proprietario del viaggio può togliere anche quelle di chi non partecipa più.</summary>
    public Task<ServiceResult<TripDto>> DeleteEntryAsync(Guid userId, Guid tripId, Guid entryId, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Viewer, async m =>
        {
            var entry = await db.DiaryEntries.FirstOrDefaultAsync(e => e.Id == entryId && e.TripId == tripId, ct);
            if (entry is null)
                return ServiceResult<bool>.Ok(true);
            if (entry.UserId != userId
                && (m.Role < TripRole.Owner || await db.TripMembers.AnyAsync(x => x.TripId == tripId && x.UserId == entry.UserId, ct)))
                return ServiceResult<bool>.Forbidden();
            db.DiaryEntries.Remove(entry);
            m.Delete("diary", entryId);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    private Task<Stop?> StopAsync(Guid tripId, Guid stopId, CancellationToken ct) =>
        db.Stops.FirstOrDefaultAsync(s => s.Id == stopId && db.TripDays.Any(d => d.Id == s.DayId && d.TripId == tripId), ct);

    private static string? ValidateText(string? value, ValidationErrors errors)
    {
        var text = value?.Trim();
        errors.Require(!string.IsNullOrEmpty(text) && text.Length <= DiaryEntry.MaxTextLength, "text", "Scrivi la voce del diario (massimo 2000 caratteri).");
        return text;
    }

    private static void Record(TripMutation m, DiaryEntry e) => m.Upsert("diary", e.Id);

    /// <summary>Chiave del registro per il voto di una persona a una tappa (il voto non ha un id proprio).</summary>
    internal static Guid ReviewKey(Guid stopId, Guid userId)
    {
        var a = stopId.ToByteArray();
        var b = userId.ToByteArray();
        for (var i = 0; i < a.Length; i++)
            a[i] ^= b[i];
        return new Guid(a);
    }
}
