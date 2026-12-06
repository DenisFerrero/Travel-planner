using Microsoft.EntityFrameworkCore;
using NetTopologySuite.Geometries;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Trips;

/// <summary>Nuovo viaggio con lo stesso programma, a partire da un'altra data. Nome vuoto = "Copia di …".</summary>
public record TripCopyInput(string? Name, DateOnly? StartDate);

/// <summary>Giornata (di questo o di un altro viaggio) in cui aggiungere le tappe copiate.</summary>
public record DayCopyInput(Guid? TargetTripId, Guid? TargetDayId);

/// <summary>
/// Copie di viaggi e giornate da usare come modello. Si copia il programma (giornate, tappe, tratte scelte,
/// pernottamenti, spostamenti con le tratte di tutti e gli anticipi) e le voci delle liste ancora da fare, senza
/// incaricati né spunte; partecipanti, spese e documenti no. Il legame con un luogo salvato resta solo se il luogo è di chi
/// copia: i luoghi sono personali.
/// </summary>
public class TripCopyService(IAppDbContext db, TripService trips, TripMutator mutator, TripDtoBuilder dtos, TimeProvider clock)
{
    public async Task<ServiceResult<TripDto>> CopyTripAsync(Guid userId, Guid tripId, TripCopyInput input, CancellationToken ct = default)
    {
        if (await mutator.GetRoleAsync(tripId, userId, ct) is null)
            return ServiceResult<TripDto>.NotFound();

        var source = await db.Trips.AsNoTracking()
            .Include(t => t.Days).ThenInclude(d => d.Stops)
            .Include(t => t.Lodgings)
            .Include(t => t.Journeys).ThenInclude(j => j.Legs)
            .Include(t => t.Checklist)
            .FirstAsync(t => t.Id == tripId, ct);

        var name = input.Name?.Trim() is { Length: > 0 } n ? n : $"Copia di {source.Name}";
        var errors = new ValidationErrors();
        errors.Require(name.Length <= 120, "name", "Il nome è obbligatorio (massimo 120 caratteri).");
        errors.Require(input.StartDate is not null, "startDate", "Indica la data di inizio.");
        if (errors.Any)
            return ServiceResult<TripDto>.Invalid(errors.ToDictionary());

        var offset = input.StartDate!.Value.DayNumber - source.StartDate.DayNumber;
        var ownPlaces = await OwnPlacesAsync(userId, source.Days.SelectMany(d => d.Stops).Select(s => s.PlaceId).Concat(source.Lodgings.Select(l => l.PlaceId)), ct);
        var now = clock.GetUtcNow();
        var trip = new Trip
        {
            Name = name,
            Description = source.Description,
            StartDate = source.StartDate.AddDays(offset),
            EndDate = source.EndDate.AddDays(offset),
            TimeZone = source.TimeZone,
            Currency = source.Currency,
            Budget = source.Budget is { } budget ? budget with { Categories = [.. budget.Categories] } : null,
            JourneyDefaults = source.JourneyDefaults,
            CreatedAt = now,
            UpdatedAt = now,
        };
        trip.Members.Add(new TripMember { UserId = userId, Role = TripRole.Owner, AddedAt = now });

        var lodgings = new Dictionary<Guid, Guid>();
        var days = new Dictionary<Guid, Guid>();
        var stops = new Dictionary<Guid, Guid>();
        foreach (var l in source.Lodgings.OrderBy(l => l.CheckIn))
        {
            var copy = new Lodging
            {
                PlaceId = Own(l.PlaceId, ownPlaces),
                Name = l.Name,
                Location = (Point)l.Location.Copy(),
                Address = l.Address,
                CheckIn = l.CheckIn.AddDays(offset),
                Nights = l.Nights,
                Notes = l.Notes,
            };
            lodgings[l.Id] = copy.Id;
            trip.Lodgings.Add(copy);
        }

        foreach (var d in source.Days.OrderBy(d => d.Date))
        {
            var day = new TripDay
            {
                Date = d.Date.AddDays(offset),
                Title = d.Title,
                Notes = d.Notes,
                StartTime = d.StartTime,
                DefaultMode = d.DefaultMode,
                StartAnchor = Anchor(d.StartAnchor, lodgings),
                EndAnchor = Anchor(d.EndAnchor, lodgings),
            };
            foreach (var s in d.Stops.OrderBy(s => s.SortOrder))
            {
                var stop = CopyStop(s, ownPlaces);
                stops[s.Id] = stop.Id;
                day.Stops.Add(stop);
            }
            days[d.Id] = day.Id;
            trip.Days.Add(day);
        }

        // Gli spostamenti restano agli stessi orari locali, con le sole tratte di tutti: quelle personali, le Case,
        // prenotazioni, posti, guidatore e ritardi sono di quel viaggio e di quei partecipanti.
        // Le soste di ritorno rimandano alla copia della sosta dell'andata (se è stata copiata anche lei).
        var copiedLegs = new Dictionary<Guid, JourneyLeg>();
        foreach (var j in source.Journeys.OrderBy(j => j.Date))
        {
            var legs = j.Legs.Where(l => l.PassengerIds.Count == 0 && l.FromHomeUserId is null && l.ToHomeUserId is null).OrderBy(l => l.SortOrder).ToList();
            if (legs.Count == 0)
                continue;
            var journey = new Journey
            {
                Title = j.Title,
                Notes = j.Notes,
                Date = j.Date.AddDays(offset),
                Placement = j.Placement is { } placement && days.TryGetValue(placement.DayId, out var placedDay)
                    && (placement.AfterStopId is null || stops.ContainsKey(placement.AfterStopId.Value))
                        ? new JourneyPlacement(placedDay, placement.AfterStopId is { } after ? stops[after] : null)
                        : null,
            };
            foreach (var (l, i) in legs.Select((l, i) => (l, i)))
                journey.Legs.Add(copiedLegs[l.Id] = new JourneyLeg
                {
                    SortOrder = i,
                    Kind = l.Kind,
                    FromName = l.FromName,
                    FromLocation = (Point?)l.FromLocation?.Copy(),
                    FromAddress = l.FromAddress,
                    FromTimeZone = l.FromTimeZone,
                    ToName = l.ToName,
                    ToLocation = (Point?)l.ToLocation?.Copy(),
                    ToAddress = l.ToAddress,
                    ToTimeZone = l.ToTimeZone,
                    DepartureDate = l.DepartureDate?.AddDays(offset),
                    DepartureTime = l.DepartureTime,
                    ArrivalDate = l.ArrivalDate?.AddDays(offset),
                    ArrivalTime = l.ArrivalTime,
                    Carrier = l.Carrier,
                    Number = l.Number,
                    Terminal = l.Terminal,
                    Notes = l.Notes,
                    AdvanceMinutes = l.AdvanceMinutes,
                    ExitMinutes = l.ExitMinutes,
                    MinConnectionMinutes = l.MinConnectionMinutes,
                    CheckedBaggage = l.CheckedBaggage,
                    DurationMinutes = l.DurationMinutes,
                    Shuttle = l.Shuttle,
                    ShuttleMinutes = l.ShuttleMinutes,
                    Rate = l.Rate,
                    OpeningHours = l.OpeningHours,
                    PairedLegId = l.PairedLegId,
                    CheckInHours = l.CheckInHours,
                    CheckInUrl = l.CheckInUrl,
                    BaggageAllowance = l.BaggageAllowance,
                });
            trip.Journeys.Add(journey);
        }
        foreach (var leg in copiedLegs.Values)
            leg.PairedLegId = leg.PairedLegId is { } paired && copiedLegs.TryGetValue(paired, out var copy) ? copy.Id : null;

        // Le voci del gruppo già fatte non servono più; quelle "per ognuno" ripartono senza spunte.
        foreach (var kind in source.Checklist.GroupBy(i => i.Kind))
        {
            var position = 0;
            foreach (var i in kind.Where(i => i.PerPerson || i.DoneByUserId is null).OrderBy(i => i.SortOrder))
                trip.Checklist.Add(new ChecklistItem
                {
                    Kind = i.Kind,
                    Text = i.Text,
                    Notes = i.Notes,
                    DueDate = i.DueDate?.AddDays(offset),
                    PerPerson = i.PerPerson,
                    SortOrder = position++,
                    CreatedByUserId = userId,
                    CreatedAt = now,
                });
        }

        db.Trips.Add(trip);
        await db.SaveChangesAsync(ct);
        return ServiceResult<TripDto>.Ok(await dtos.BuildAsync((await trips.LoadAsync(trip.Id, ct))!, TripRole.Owner, callProviders: true, ct, userId));
    }

    /// <summary>
    /// Aggiunge in fondo alla giornata di destinazione le tappe di una giornata. Se la destinazione è vuota prende anche
    /// titolo, note, ora di partenza e mezzo predefinito.
    /// </summary>
    public async Task<ServiceResult<TripDto>> CopyDayAsync(Guid userId, Guid tripId, Guid dayId, DayCopyInput input, CancellationToken ct = default)
    {
        if (await mutator.GetRoleAsync(tripId, userId, ct) is null)
            return ServiceResult<TripDto>.NotFound();
        var source = await db.TripDays.AsNoTracking().Include(d => d.Stops).FirstOrDefaultAsync(d => d.Id == dayId && d.TripId == tripId, ct);
        if (source is null)
            return ServiceResult<TripDto>.NotFound();
        if (input.TargetTripId is not { } targetTripId || input.TargetDayId is not { } targetDayId)
            return ServiceResult<TripDto>.Invalid(new() { ["targetDayId"] = ["Scegli la giornata in cui copiare le tappe."] });

        var ownPlaces = await OwnPlacesAsync(userId, source.Stops.Select(s => s.PlaceId), ct);
        return await trips.MutateAndLoadAsync(userId, targetTripId, TripRole.Editor, async m =>
        {
            var target = await db.TripDays.Include(d => d.Stops).FirstOrDefaultAsync(d => d.Id == targetDayId && d.TripId == targetTripId, ct);
            if (target is null)
                return ServiceResult<bool>.NotFound();
            if (target.Stops.Count + source.Stops.Count > TripPlanService.MaxStopsPerDay)
                return ServiceResult<bool>.Invalid(new() { ["targetDayId"] = [$"Una giornata può avere al massimo {TripPlanService.MaxStopsPerDay} tappe."] });

            if (target.Stops.Count == 0)
            {
                target.Title ??= source.Title;
                target.Notes ??= source.Notes;
                target.StartTime = source.StartTime;
                target.DefaultMode = source.DefaultMode;
                m.Upsert("daysettings", target.Id, new { target.Title, target.Notes, StartTime = Times.Format(target.StartTime), target.DefaultMode, target.StartAnchor, target.EndAnchor });
            }

            // Tra le tappe copiate le tratte scelte restano; la prima segue ora l'ultima tappa della destinazione.
            var ordered = target.Stops.OrderBy(s => s.SortOrder).ToList();
            var before = ordered.Select((s, i) => (s.Id, Previous: i == 0 ? (Guid?)null : ordered[i - 1].Id)).ToDictionary(x => x.Id, x => x.Previous);
            Guid? previous = null;
            foreach (var s in source.Stops.OrderBy(s => s.SortOrder))
            {
                var stop = CopyStop(s, ownPlaces);
                stop.DayId = target.Id;
                before[stop.Id] = previous;
                previous = stop.Id;
                ordered.Add(stop);
                db.Stops.Add(stop);
                target.Stops.Add(stop);
            }
            TripPlanService.Renumber(ordered, before);

            var lodgings = await db.Lodgings.AsNoTracking().Where(l => l.TripId == targetTripId).ToListAsync(ct);
            m.Upsert("day", target.Id, await dtos.DayAsync(target, lodgings, await JourneyContext.LoadAsync(db, targetTripId, ct), m.TimeZone, callProviders: false, ct));
            return ServiceResult<bool>.Ok(true);
        }, ct);
    }

    private static Stop CopyStop(Stop s, HashSet<Guid> ownPlaces) => new()
    {
        PlaceId = Own(s.PlaceId, ownPlaces),
        Name = s.Name,
        Location = (Point)s.Location.Copy(),
        Address = s.Address,
        Category = s.Category,
        OpeningHours = s.OpeningHours,
        Outdoor = s.Outdoor,
        SortOrder = s.SortOrder,
        DurationMinutes = s.DurationMinutes,
        FixedTime = s.FixedTime,
        ArrivalMode = s.ArrivalMode,
        RouteOption = s.RouteOption,
        Via = [.. s.Via],
        Notes = s.Notes,
    };

    /// <summary>Un pernottamento scelto punta alla sua copia.</summary>
    private static DayAnchor Anchor(DayAnchor anchor, Dictionary<Guid, Guid> lodgings) =>
        anchor.Kind == AnchorKind.Lodging
            ? anchor.LodgingId is { } id && lodgings.TryGetValue(id, out var copy) ? anchor with { LodgingId = copy } : DayAnchor.Auto
            : anchor;

    private static Guid? Own(Guid? placeId, HashSet<Guid> ownPlaces) => placeId is { } id && ownPlaces.Contains(id) ? id : null;

    private async Task<HashSet<Guid>> OwnPlacesAsync(Guid userId, IEnumerable<Guid?> placeIds, CancellationToken ct)
    {
        var ids = placeIds.OfType<Guid>().Distinct().ToList();
        return ids.Count == 0 ? [] : [.. await db.Places.Where(p => p.OwnerId == userId && ids.Contains(p.Id)).Select(p => p.Id).ToListAsync(ct)];
    }
}
