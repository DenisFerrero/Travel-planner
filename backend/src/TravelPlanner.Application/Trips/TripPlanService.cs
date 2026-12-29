using Microsoft.EntityFrameworkCore;
using NetTopologySuite.Geometries;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Places;
using TravelPlanner.Application.Routing;
using TravelPlanner.Domain.Places;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Trips;

/// <summary>Giornate e tappe di un viaggio. Ogni modifica registra la giornata aggiornata nel registro del viaggio.</summary>
public class TripPlanService(IAppDbContext db, TripService trips, TripDtoBuilder dtos, TripMutator mutator)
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
            errors.Require(input.StartTime is null || Times.TryParse(input.StartTime, out startTime), "startTime", "Indica l’ora di partenza nel formato HH:mm.");
            if (errors.Any)
                return ServiceResult<bool>.Invalid(errors.ToDictionary());

            var day = await LoadDayAsync(tripId, dayId, ct);
            if (day is null)
                return ServiceResult<bool>.NotFound();

            if (await mutator.ConflictAsync(m, input.BaseVersion, "daysettings", day.Id, "questa giornata", ct) is { } conflict)
                return ServiceResult<bool>.Conflict(conflict);

            var lodgings = await LodgingsAsync(tripId, ct);
            var journeys = await JourneyContext.LoadAsync(db, tripId, ct);
            var pointsBefore = await dtos.PreviousPointsAsync(day, lodgings, journeys, m.TimeZone, ct);
            if (input.Start is not null || input.End is not null)
            {
                var start = input.Start is null ? day.StartAnchor : await ParseAnchorAsync(userId, input.Start, lodgings, errors, "start", ct);
                var end = input.End is null ? day.EndAnchor : await ParseAnchorAsync(userId, input.End, lodgings, errors, "end", ct);
                if (errors.Any)
                    return ServiceResult<bool>.Invalid(errors.ToDictionary());
                day.StartAnchor = start!;
                day.EndAnchor = end!;
            }
            day.Title = Text.Clean(input.Title);
            day.Notes = Text.Clean(input.Notes);
            if (input.StartTime is not null)
                day.StartTime = startTime;
            if (input.DefaultMode is { } mode)
                day.DefaultMode = mode;
            // Partenza, arrivo e ora (uno spostamento può aprire o chiudere la giornata a seconda dell'ora d'inizio)
            // cambiano da dove arrivano le tappe.
            ResetLegsIfPreviousMoved(day, pointsBefore, await dtos.PreviousPointsAsync(day, lodgings, journeys, m.TimeZone, ct));
            m.Upsert("daysettings", day.Id);
            m.Upsert("day", day.Id);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    /// <summary>Massimo ritardo (o anticipo) indicabile: mezza giornata.</summary>
    public const int MaxDelayMinutes = 720;

    /// <summary>
    /// Ritardo del gruppo per la giornata ("siamo in ritardo", "partiamo adesso"): sposta gli orari dalla tappa indicata
    /// in poi senza cambiare il programma. 0 minuti = in orario. Non si controllano i conflitti: vale l'ultimo indicato.
    /// </summary>
    public Task<ServiceResult<TripDto>> SetDelayAsync(Guid userId, Guid tripId, Guid dayId, DayDelayInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, async m =>
        {
            var errors = new ValidationErrors();
            errors.Require(input.Minutes is { } minutes && Math.Abs(minutes) <= MaxDelayMinutes, "minutes", "Il ritardo deve essere al massimo di 12 ore.");
            if (errors.Any)
                return ServiceResult<bool>.Invalid(errors.ToDictionary());

            var day = await LoadDayAsync(tripId, dayId, ct);
            if (day is null)
                return ServiceResult<bool>.NotFound();
            if (input.Minutes == 0)
            {
                day.DelayMinutes = 0;
                day.DelayFromStopId = null;
            }
            else
            {
                errors.Require(input.FromStopId is { } from && day.Stops.Any(s => s.Id == from), "fromStopId", "La tappa non è in questa giornata.");
                if (errors.Any)
                    return ServiceResult<bool>.Invalid(errors.ToDictionary());
                day.DelayMinutes = input.Minutes!.Value;
                day.DelayFromStopId = input.FromStopId;
            }
            m.Upsert("day", day.Id);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    /// <summary>Aggiunge una tappa copiando nome, coordinate e durata tipica dal luogo salvato, se indicato.</summary>
    public Task<ServiceResult<TripDto>> AddStopAsync(Guid userId, Guid tripId, Guid dayId, StopCreateInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, async m => (await AddStopAsync(m, dayId, input, ct)).Result, ct);

    /// <summary>
    /// Aggiunge la tappa dentro una modifica già avviata (anche da altri servizi, es. una proposta chiusa).
    /// <see cref="Stop"/> è null se la tappa non è valida: allora <c>Result</c> dice perché.
    /// </summary>
    internal async Task<(Stop? Stop, ServiceResult<bool> Result)> AddStopAsync(TripMutation m, Guid dayId, StopCreateInput input, CancellationToken ct)
    {
        var (userId, tripId) = (m.UserId, m.TripId);
        var day = await LoadDayAsync(tripId, dayId, ct);
        if (day is null)
            return (null, ServiceResult<bool>.NotFound());
        if (day.Stops.Count >= MaxStopsPerDay)
            return (null, ServiceResult<bool>.Invalid(new() { ["dayId"] = [$"Una giornata può avere al massimo {MaxStopsPerDay} tappe."] }));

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
                return (null, ServiceResult<bool>.Invalid(errors.ToDictionary()));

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
            errors.Require(input.Address is not { Length: > 300 }, "address", "L’indirizzo può avere al massimo 300 caratteri.");
            if (errors.Any)
                return (null, ServiceResult<bool>.Invalid(errors.ToDictionary()));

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
        var before = Predecessors(ordered);
        ordered.Insert(Math.Clamp(input.Position ?? ordered.Count, 0, ordered.Count), stop);
        Renumber(ordered, before);
        db.Stops.Add(stop);
        day.Stops.Add(stop);

        m.Create("stop", stop.Id);
        m.Upsert("day", day.Id);
        return (stop, ServiceResult<bool>.Ok(true));
    }

    public Task<ServiceResult<TripDto>> UpdateStopAsync(Guid userId, Guid tripId, Guid stopId, StopUpdateInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, async m =>
        {
            var errors = new ValidationErrors();
            var name = input.Name?.Trim();
            errors.Require(input.Name is null || !string.IsNullOrEmpty(name) && name.Length <= 200, "name", "Il nome è obbligatorio (massimo 200 caratteri).");
            ValidateStopFields(errors, input.DurationMinutes, input.FixedTime, input.Notes, out var fixedTime);
            errors.Require(input.OpeningHours is not { Length: > 255 }, "openingHours", "Gli orari possono avere al massimo 255 caratteri.");
            errors.Require(string.IsNullOrWhiteSpace(input.OpeningHours) || OpeningHours.Parse(input.OpeningHours) is not null, "openingHours",
                "Orari non riconosciuti: usa il formato di OpenStreetMap, es. \"Tu-Su 09:00-19:00\".");
            if (errors.Any)
                return ServiceResult<bool>.Invalid(errors.ToDictionary());

            var day = await LoadDayOfStopAsync(tripId, stopId, ct);
            if (day is null)
                return ServiceResult<bool>.NotFound();

            if (await mutator.ConflictAsync(m, input.BaseVersion, "stop", stopId, "questa tappa", ct) is { } conflict)
                return ServiceResult<bool>.Conflict(conflict);

            var stop = day.Stops.First(s => s.Id == stopId);
            if (name is not null)
                stop.Name = name;
            if (input.DurationMinutes is { } duration)
                stop.DurationMinutes = duration;
            stop.FixedTime = fixedTime;
            stop.Notes = Text.Clean(input.Notes);
            stop.OpeningHours = Text.Clean(input.OpeningHours);
            // Uguale a quanto direbbe la categoria: non si fissa, così segue la categoria.
            if (input.Outdoor is { } outdoor)
                stop.Outdoor = outdoor == Stop.OutdoorByDefault(stop.Category) ? null : outdoor;

            RecordStop(m, stop);
            m.Upsert("day", day.Id);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    /// <summary>
    /// Scambia il programma di due giornate (es. per evitare la pioggia): tappe, titolo, note, ora di partenza e mezzo
    /// predefinito. Restano legati alla data pernottamenti, spostamenti (nella posizione predefinita), punti di partenza e
    /// arrivo, diario, spese e documenti della giornata; spese, documenti e proposte collegati a una tappa la seguono. Il
    /// ritardo del gruppo si azzera in entrambe.
    /// </summary>
    public Task<ServiceResult<TripDto>> SwapDaysAsync(Guid userId, Guid tripId, Guid dayId, DaySwapInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, async m =>
        {
            var day = await LoadDayAsync(tripId, dayId, ct);
            if (day is null)
                return ServiceResult<bool>.NotFound();
            if (input.OtherDayId is not { } otherId || otherId == dayId)
                return ServiceResult<bool>.Invalid(new() { ["otherDayId"] = ["Scegli un’altra giornata del viaggio."] });
            var other = await LoadDayAsync(tripId, otherId, ct);
            if (other is null)
                return ServiceResult<bool>.Invalid(new() { ["otherDayId"] = ["La giornata da scambiare non appartiene a questo viaggio."] });
            // Anche una propria modifica: lo stesso scambio ripetuto dopo una risposta persa si annullerebbe da solo.
            if (input.BaseVersion is { } since
                && (since >= m.Version || await db.TripChanges.AnyAsync(c => c.TripId == tripId && c.Version > since && c.Entity == "day"
                    && (c.EntityId == dayId || c.EntityId == otherId), ct)))
                return ServiceResult<bool>.Conflict("Una delle due giornate è appena cambiata, o lo scambio è già stato fatto: controlla i dati aggiornati.");

            var (stopsA, stopsB) = (day.Stops.ToList(), other.Stops.ToList());
            day.Stops.Clear();
            other.Stops.Clear();
            foreach (var stop in stopsB)
            {
                stop.DayId = day.Id;
                day.Stops.Add(stop);
            }
            foreach (var stop in stopsA)
            {
                stop.DayId = other.Id;
                other.Stops.Add(stop);
            }
            (day.Title, other.Title) = (other.Title, day.Title);
            (day.Notes, other.Notes) = (other.Notes, day.Notes);
            (day.StartTime, other.StartTime) = (other.StartTime, day.StartTime);
            (day.DefaultMode, other.DefaultMode) = (other.DefaultMode, day.DefaultMode);
            await FollowStopsAsync(stopsB.Select(s => s.Id).ToList(), day.Id, ct);
            await FollowStopsAsync(stopsA.Select(s => s.Id).ToList(), other.Id, ct);
            // Gli spostamenti restano alla loro data: la posizione scelta tra le tappe di prima non vale più.
            foreach (var journey in await db.Journeys.Where(j => j.TripId == tripId && j.Placement != null
                         && (j.Placement.DayId == day.Id || j.Placement.DayId == other.Id)).ToListAsync(ct))
                journey.Placement = null;
            foreach (var d in new[] { day, other })
            {
                d.DelayMinutes = 0;
                d.DelayFromStopId = null;
                // La prima tratta ora parte da un altro alloggio o punto di partenza.
                if (d.Stops.MinBy(s => s.SortOrder) is { } first)
                    ResetLeg(first);
                m.Upsert("dayswap", d.Id);
                m.Upsert("daysettings", d.Id);
                m.Upsert("day", d.Id);
            }
            return ServiceResult<bool>.Ok(true);
        }, ct);

    /// <summary>
    /// Sposta una tappa nella stessa giornata o in un'altra, nella posizione indicata. Spese, documenti e proposte
    /// collegati alla tappa la seguono nella nuova giornata.
    /// </summary>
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
            var before = Predecessors(source.Stops.OrderBy(s => s.SortOrder).ToList());
            var previousInSource = before.GetValueOrDefault(stop.Id);
            if (target != source)
                foreach (var (id, previous) in Predecessors(target.Stops.OrderBy(s => s.SortOrder).ToList()))
                    before[id] = previous;
            var sourceOrder = source.Stops.OrderBy(s => s.SortOrder).Where(s => s != stop).ToList();
            var targetOrder = target == source ? sourceOrder : target.Stops.OrderBy(s => s.SortOrder).ToList();
            targetOrder.Insert(Math.Clamp(input.Position ?? targetOrder.Count, 0, targetOrder.Count), stop);
            before.Remove(stop.Id);
            Renumber(sourceOrder, before);
            Renumber(targetOrder, before);
            if (target != source)
                ResetLeg(stop);

            if (target != source)
            {
                await KeepJourneysInPlaceAsync(tripId, stop.Id, previousInSource, ct);
                source.Stops.Remove(stop);
                target.Stops.Add(stop);
                stop.DayId = target.Id;
                await FollowStopsAsync([stop.Id], target.Id, ct);
                m.Upsert("day", source.Id);
            }
            m.Upsert(target == source ? "dayorder" : "stopmove", target == source ? target.Id : stop.Id);
            m.Upsert("day", target.Id);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    public Task<ServiceResult<TripDto>> DeleteStopAsync(Guid userId, Guid tripId, Guid stopId, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, async m =>
        {
            var day = await LoadDayOfStopAsync(tripId, stopId, ct);
            if (day is null)
                return ServiceResult<bool>.NotFound();

            var stop = day.Stops.First(s => s.Id == stopId);
            var before = Predecessors(day.Stops.OrderBy(s => s.SortOrder).ToList());
            await DeletedStopService.KeepAsync(db, m, stop, before.GetValueOrDefault(stop.Id), ct);
            await KeepJourneysInPlaceAsync(tripId, stop.Id, before.GetValueOrDefault(stop.Id), ct);
            day.Stops.Remove(stop);
            db.Stops.Remove(stop);
            m.Delete("stop", stopId);
            Renumber(day.Stops.OrderBy(s => s.SortOrder).ToList(), before);

            m.Upsert("day", day.Id);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    /// <summary>Nuovo ordine completo delle tappe di una giornata (es. proposta dell'ottimizzazione).</summary>
    public Task<ServiceResult<TripDto>> ReorderDayAsync(Guid userId, Guid tripId, Guid dayId, DayOrderInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, async m =>
        {
            var day = await LoadDayAsync(tripId, dayId, ct);
            if (day is null)
                return ServiceResult<bool>.NotFound();
            var ids = input.StopIds ?? [];
            var byId = day.Stops.ToDictionary(s => s.Id);
            if (ids.Count != byId.Count || ids.Distinct().Count() != ids.Count || ids.Any(id => !byId.ContainsKey(id)))
                return ServiceResult<bool>.Invalid(new() { ["stopIds"] = ["L’ordine deve contenere una volta ciascuna tappa della giornata."] });

            var before = Predecessors(day.Stops.OrderBy(s => s.SortOrder).ToList());
            Renumber(ids.Select(id => byId[id]).ToList(), before);
            m.Upsert("dayorder", day.Id);
            m.Upsert("day", day.Id);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    /// <summary>Sceglie il mezzo della tratta verso la tappa e, tra le alternative proposte, quella da seguire.</summary>
    public Task<ServiceResult<TripDto>> UpdateLegAsync(Guid userId, Guid tripId, Guid stopId, LegInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, async m =>
        {
            if (input.Option is < 0 or > 10)
                return ServiceResult<bool>.Invalid(new() { ["option"] = ["Alternativa non valida."] });
            if (input.Via is { Count: > MaxWaypoints })
                return ServiceResult<bool>.Invalid(new() { ["via"] = [$"Al massimo {MaxWaypoints} punti di passaggio per tratta."] });
            if (input.Via?.Any(w => w.Latitude is < -90 or > 90 || w.Longitude is < -180 or > 180) == true)
                return ServiceResult<bool>.Invalid(new() { ["via"] = ["Coordinate di un punto di passaggio non valide."] });

            var day = await LoadDayOfStopAsync(tripId, stopId, ct);
            if (day is null)
                return ServiceResult<bool>.NotFound();

            if (await mutator.ConflictAsync(m, input.BaseVersion, "stop", stopId, "questa tratta", ct) is { } conflict)
                return ServiceResult<bool>.Conflict(conflict);

            var stop = day.Stops.First(s => s.Id == stopId);
            var modeChanged = stop.ArrivalMode != input.Mode;
            stop.ArrivalMode = input.Mode;
            if (input.Via is not null)
                stop.Via = input.Via.Select(w => new Waypoint(Math.Round(w.Latitude, 6), Math.Round(w.Longitude, 6))).ToList();
            // Cambiando mezzo o punti di passaggio le alternative precedenti non hanno più senso.
            stop.RouteOption = input.Option ?? (modeChanged || input.Via is not null ? 0 : stop.RouteOption);

            RecordStop(m, stop);
            m.Upsert("day", day.Id);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    /// <summary>Campi modificabili della tappa: servono a riconoscere le modifiche concorrenti alla stessa tappa.</summary>
    private static void RecordStop(TripMutation m, Stop stop) => m.Upsert("stop", stop.Id);

    /// <summary>
    /// Spese, documenti e proposte collegati alle tappe passano alla loro nuova giornata: altrimenti il collegamento
    /// direbbe una giornata e una tappa che non stanno più insieme. Le foto no: la loro giornata è quella dello scatto.
    /// </summary>
    private async Task FollowStopsAsync(IReadOnlyCollection<Guid> stopIds, Guid dayId, CancellationToken ct)
    {
        if (stopIds.Count == 0)
            return;
        await db.Expenses.Where(e => e.StopId != null && stopIds.Contains(e.StopId.Value) && e.DayId != dayId)
            .ExecuteUpdateAsync(s => s.SetProperty(e => e.DayId, dayId), ct);
        await db.Attachments.Where(a => a.StopId != null && stopIds.Contains(a.StopId.Value) && a.DayId != dayId)
            .ExecuteUpdateAsync(s => s.SetProperty(a => a.DayId, dayId), ct);
        await db.Proposals.Where(p => p.StopId != null && stopIds.Contains(p.StopId.Value) && p.DayId != dayId)
            .ExecuteUpdateAsync(s => s.SetProperty(p => p.DayId, dayId), ct);
    }


    private Task<List<Lodging>> LodgingsAsync(Guid tripId, CancellationToken ct) =>
        db.Lodgings.AsNoTracking().Where(l => l.TripId == tripId).ToListAsync(ct);

    /// <summary>
    /// Uno spostamento messo dopo una tappa che se ne va (eliminata o spostata in un'altra giornata) resta allo stesso
    /// punto: dopo la tappa che la precedeva, o in cima.
    /// </summary>
    private async Task KeepJourneysInPlaceAsync(Guid tripId, Guid stopId, Guid? previousStopId, CancellationToken ct)
    {
        foreach (var journey in await db.Journeys.Where(j => j.TripId == tripId && j.Placement != null && j.Placement.AfterStopId == stopId).ToListAsync(ct))
            journey.Placement = journey.Placement! with { AfterStopId = previousStopId };
    }

    /// <summary>Tappe che ora arrivano da un altro punto (partenza della giornata, spostamento): il percorso scelto non vale più.</summary>
    internal static void ResetLegsIfPreviousMoved(TripDay day, Dictionary<Guid, GeoPoint?> before, Dictionary<Guid, GeoPoint?> after)
    {
        foreach (var stop in day.Stops)
            if (before.GetValueOrDefault(stop.Id) != after.GetValueOrDefault(stop.Id))
                ResetLeg(stop);
    }

    private async Task<DayAnchor?> ParseAnchorAsync(Guid userId, DayAnchorInput input, List<Lodging> lodgings, ValidationErrors errors, string field, CancellationToken ct)
    {
        switch (input.Kind)
        {
            case AnchorKind.Auto or AnchorKind.None:
                return new DayAnchor(input.Kind.Value);
            case AnchorKind.Lodging:
                if (lodgings.Any(l => l.Id == input.LodgingId))
                    return new DayAnchor(AnchorKind.Lodging, input.LodgingId);
                errors.Add(field, "Pernottamento non trovato in questo viaggio.");
                return null;
            case AnchorKind.Custom when input.PlaceId is { } placeId:
                var place = await db.Places.AsNoTracking().FirstOrDefaultAsync(p => p.Id == placeId && p.OwnerId == userId, ct);
                if (place is not null)
                    return new DayAnchor(AnchorKind.Custom, null, place.Name, place.Location.Y, place.Location.X);
                errors.Add(field, "Luogo non trovato tra i tuoi luoghi salvati.");
                return null;
            case AnchorKind.Custom:
                var name = input.Name?.Trim();
                if (string.IsNullOrEmpty(name) || name.Length > 200 || input.Latitude is not (>= -90 and <= 90) || input.Longitude is not (>= -180 and <= 180))
                {
                    errors.Add(field, "Indica nome e posizione del punto.");
                    return null;
                }
                return new DayAnchor(AnchorKind.Custom, null, name, Math.Round(input.Latitude.Value, 6), Math.Round(input.Longitude.Value, 6));
            default:
                errors.Add(field, "Scegli come impostare il punto.");
                return null;
        }
    }

    private Task<TripDay?> LoadDayAsync(Guid tripId, Guid dayId, CancellationToken ct) =>
        db.TripDays.Include(d => d.Stops).FirstOrDefaultAsync(d => d.Id == dayId && d.TripId == tripId, ct);

    private Task<TripDay?> LoadDayOfStopAsync(Guid tripId, Guid stopId, CancellationToken ct) =>
        db.TripDays.Include(d => d.Stops).FirstOrDefaultAsync(d => d.TripId == tripId && d.Stops.Any(s => s.Id == stopId), ct);

    public const int MaxWaypoints = 5;

    internal static Dictionary<Guid, Guid?> Predecessors(List<Stop> ordered) =>
        ordered.Select((s, i) => (s.Id, Previous: i == 0 ? (Guid?)null : ordered[i - 1].Id)).ToDictionary(x => x.Id, x => x.Previous);

    /// <summary>Rinumera; dove la tappa precedente è cambiata, alternativa e punti di passaggio non valgono più.</summary>
    internal static void Renumber(List<Stop> ordered, Dictionary<Guid, Guid?>? before = null)
    {
        for (var i = 0; i < ordered.Count; i++)
        {
            ordered[i].SortOrder = i;
            var previous = i == 0 ? (Guid?)null : ordered[i - 1].Id;
            if (before is not null && (!before.TryGetValue(ordered[i].Id, out var old) || old != previous))
                ResetLeg(ordered[i]);
        }
    }

    /// <summary>Il mezzo scelto resta (è una preferenza su come arrivare), il percorso no.</summary>
    internal static void ResetLeg(Stop stop)
    {
        stop.RouteOption = 0;
        if (stop.Via.Count > 0)
            stop.Via = [];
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
            errors.Add("fixedTime", "Indica l’orario nel formato HH:mm.");
    }
}
