using Microsoft.EntityFrameworkCore;
using NetTopologySuite.Geometries;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Places;
using TravelPlanner.Domain.Places;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Trips;

/// <summary>Giornate e tappe di un viaggio. Ogni modifica registra la giornata aggiornata nel registro del viaggio.</summary>
public class TripPlanService(IAppDbContext db, TripService trips, TripDtoBuilder dtos)
{
    public const int MaxStopsPerDay = 50;
    public const int DefaultStopMinutes = 60;

    private static readonly GeometryFactory Geometry = new(new PrecisionModel(), 4326);

    public Task<ServiceResult<TripDto>> UpdateDayAsync(Guid userId, Guid tripId, Guid dayId, DayInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, async m =>
        {
            var errors = new ValidationErrors();
            errors.Require(input.Title is not { Length: > 100 }, "title", "Il titolo può avere al massimo 100 caratteri.");
            errors.Require(input.Notes is not { Length: > 4000 }, "notes", "Le note possono avere al massimo 4000 caratteri.");
            var startTime = default(TimeOnly);
            errors.Require(input.StartTime is null || Times.TryParse(input.StartTime, out startTime), "startTime", "Indica l'ora di partenza nel formato HH:mm.");
            if (errors.Any)
                return ServiceResult<bool>.Invalid(errors.ToDictionary());

            var day = await LoadDayAsync(tripId, dayId, ct);
            if (day is null)
                return ServiceResult<bool>.NotFound();

            day.Title = Text.Clean(input.Title);
            day.Notes = Text.Clean(input.Notes);
            if (input.StartTime is not null)
                day.StartTime = startTime;
            if (input.DefaultMode is { } mode)
                day.DefaultMode = mode;
            await RecordDayAsync(m, day, ct);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    /// <summary>Aggiunge una tappa copiando nome, coordinate e durata tipica dal luogo salvato, se indicato.</summary>
    public Task<ServiceResult<TripDto>> AddStopAsync(Guid userId, Guid tripId, Guid dayId, StopCreateInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, async m =>
        {
            var day = await LoadDayAsync(tripId, dayId, ct);
            if (day is null)
                return ServiceResult<bool>.NotFound();
            if (day.Stops.Count >= MaxStopsPerDay)
                return ServiceResult<bool>.Invalid(new() { ["dayId"] = [$"Una giornata può avere al massimo {MaxStopsPerDay} tappe."] });

            var errors = new ValidationErrors();
            ValidateStopFields(errors, input.DurationMinutes, input.FixedTime, input.Notes, out var fixedTime);
            Stop stop;
            if (input.PlaceId is { } placeId)
            {
                // Solo i luoghi salvati da chi aggiunge la tappa: i dati copiati restano poi visibili a tutto il viaggio.
                var place = await db.Places.FirstOrDefaultAsync(p => p.Id == placeId && p.OwnerId == userId, ct);
                if (place is null)
                    errors.Add("placeId", "Luogo non trovato tra i tuoi luoghi salvati.");
                if (errors.Any)
                    return ServiceResult<bool>.Invalid(errors.ToDictionary());

                stop = new Stop
                {
                    PlaceId = place!.Id,
                    Name = place.Name,
                    Location = (Point)place.Location.Copy(),
                    Address = place.Address,
                    Category = place.Category,
                    OpeningHours = place.OpeningHours,
                    DurationMinutes = input.DurationMinutes ?? place.DefaultVisitMinutes ?? DefaultStopMinutes,
                };
            }
            else
            {
                var name = input.Name?.Trim();
                errors.Require(!string.IsNullOrEmpty(name) && name.Length <= 200, "name", "Scegli un luogo salvato oppure indica nome e posizione della tappa.");
                errors.Require(input.Latitude is >= -90 and <= 90, "latitude", "La latitudine deve essere compresa tra -90 e 90.");
                errors.Require(input.Longitude is >= -180 and <= 180, "longitude", "La longitudine deve essere compresa tra -180 e 180.");
                errors.Require(input.Address is not { Length: > 300 }, "address", "L'indirizzo può avere al massimo 300 caratteri.");
                if (errors.Any)
                    return ServiceResult<bool>.Invalid(errors.ToDictionary());

                stop = new Stop
                {
                    Name = name!,
                    Location = Geometry.CreatePoint(new Coordinate(input.Longitude!.Value, input.Latitude!.Value)),
                    Address = Text.Clean(input.Address),
                    Category = input.Category ?? PlaceCategory.Other,
                    DurationMinutes = input.DurationMinutes ?? DefaultStopMinutes,
                };
            }
            stop.DayId = day.Id;
            stop.FixedTime = fixedTime;
            stop.Notes = Text.Clean(input.Notes);

            var ordered = day.Stops.OrderBy(s => s.SortOrder).ToList();
            ordered.Insert(Math.Clamp(input.Position ?? ordered.Count, 0, ordered.Count), stop);
            Renumber(ordered);
            db.Stops.Add(stop);
            day.Stops.Add(stop);

            await RecordDayAsync(m, day, ct);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    public Task<ServiceResult<TripDto>> UpdateStopAsync(Guid userId, Guid tripId, Guid stopId, StopUpdateInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, async m =>
        {
            var errors = new ValidationErrors();
            var name = input.Name?.Trim();
            errors.Require(input.Name is null || !string.IsNullOrEmpty(name) && name.Length <= 200, "name", "Il nome è obbligatorio (massimo 200 caratteri).");
            ValidateStopFields(errors, input.DurationMinutes, input.FixedTime, input.Notes, out var fixedTime);
            if (errors.Any)
                return ServiceResult<bool>.Invalid(errors.ToDictionary());

            var day = await LoadDayOfStopAsync(tripId, stopId, ct);
            if (day is null)
                return ServiceResult<bool>.NotFound();

            var stop = day.Stops.First(s => s.Id == stopId);
            if (name is not null)
                stop.Name = name;
            if (input.DurationMinutes is { } duration)
                stop.DurationMinutes = duration;
            stop.FixedTime = fixedTime;
            stop.Notes = Text.Clean(input.Notes);

            await RecordDayAsync(m, day, ct);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    /// <summary>Sposta una tappa nella stessa giornata o in un'altra, nella posizione indicata.</summary>
    public Task<ServiceResult<TripDto>> MoveStopAsync(Guid userId, Guid tripId, Guid stopId, StopMoveInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, async m =>
        {
            var source = await LoadDayOfStopAsync(tripId, stopId, ct);
            if (source is null)
                return ServiceResult<bool>.NotFound();

            var target = input.DayId is { } targetId && targetId != source.Id ? await LoadDayAsync(tripId, targetId, ct) : source;
            if (target is null)
                return ServiceResult<bool>.Invalid(new() { ["dayId"] = ["La giornata di destinazione non appartiene a questo viaggio."] });
            if (target != source && target.Stops.Count >= MaxStopsPerDay)
                return ServiceResult<bool>.Invalid(new() { ["dayId"] = [$"Una giornata può avere al massimo {MaxStopsPerDay} tappe."] });

            var stop = source.Stops.First(s => s.Id == stopId);
            var sourceOrder = source.Stops.OrderBy(s => s.SortOrder).Where(s => s != stop).ToList();
            var targetOrder = target == source ? sourceOrder : target.Stops.OrderBy(s => s.SortOrder).ToList();
            targetOrder.Insert(Math.Clamp(input.Position ?? targetOrder.Count, 0, targetOrder.Count), stop);
            Renumber(sourceOrder);
            Renumber(targetOrder);

            if (target != source)
            {
                source.Stops.Remove(stop);
                target.Stops.Add(stop);
                stop.DayId = target.Id;
                await RecordDayAsync(m, source, ct);
            }
            await RecordDayAsync(m, target, ct);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    public Task<ServiceResult<TripDto>> DeleteStopAsync(Guid userId, Guid tripId, Guid stopId, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, async m =>
        {
            var day = await LoadDayOfStopAsync(tripId, stopId, ct);
            if (day is null)
                return ServiceResult<bool>.NotFound();

            var stop = day.Stops.First(s => s.Id == stopId);
            day.Stops.Remove(stop);
            db.Stops.Remove(stop);
            Renumber(day.Stops.OrderBy(s => s.SortOrder).ToList());

            await RecordDayAsync(m, day, ct);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    /// <summary>Sceglie il mezzo della tratta verso la tappa e, tra le alternative proposte, quella da seguire.</summary>
    public Task<ServiceResult<TripDto>> UpdateLegAsync(Guid userId, Guid tripId, Guid stopId, LegInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, async m =>
        {
            if (input.Option is < 0 or > 10)
                return ServiceResult<bool>.Invalid(new() { ["option"] = ["Alternativa non valida."] });

            var day = await LoadDayOfStopAsync(tripId, stopId, ct);
            if (day is null)
                return ServiceResult<bool>.NotFound();

            var stop = day.Stops.First(s => s.Id == stopId);
            var modeChanged = stop.ArrivalMode != input.Mode;
            stop.ArrivalMode = input.Mode;
            // Cambiando mezzo le alternative precedenti non hanno più senso.
            stop.RouteOption = input.Option ?? (modeChanged ? 0 : stop.RouteOption);

            await RecordDayAsync(m, day, ct);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    private async Task RecordDayAsync(TripMutation m, TripDay day, CancellationToken ct) =>
        m.Upsert("day", day.Id, await dtos.DayAsync(day, m.TimeZone, callProviders: false, ct));

    private Task<TripDay?> LoadDayAsync(Guid tripId, Guid dayId, CancellationToken ct) =>
        db.TripDays.Include(d => d.Stops).FirstOrDefaultAsync(d => d.Id == dayId && d.TripId == tripId, ct);

    private Task<TripDay?> LoadDayOfStopAsync(Guid tripId, Guid stopId, CancellationToken ct) =>
        db.TripDays.Include(d => d.Stops).FirstOrDefaultAsync(d => d.TripId == tripId && d.Stops.Any(s => s.Id == stopId), ct);

    private static void Renumber(List<Stop> ordered)
    {
        for (var i = 0; i < ordered.Count; i++)
            ordered[i].SortOrder = i;
    }

    private static void ValidateStopFields(ValidationErrors errors, int? durationMinutes, string? fixedTime, string? notes, out TimeOnly? parsedFixedTime)
    {
        errors.Require(durationMinutes is null or (>= 0 and <= 1440), "durationMinutes", "La durata deve essere tra 0 e 1440 minuti.");
        errors.Require(notes is not { Length: > 4000 }, "notes", "Le note possono avere al massimo 4000 caratteri.");
        parsedFixedTime = null;
        if (string.IsNullOrWhiteSpace(fixedTime))
            return;
        if (Times.TryParse(fixedTime, out var time))
            parsedFixedTime = time;
        else
            errors.Add("fixedTime", "Indica l'orario nel formato HH:mm.");
    }
}
