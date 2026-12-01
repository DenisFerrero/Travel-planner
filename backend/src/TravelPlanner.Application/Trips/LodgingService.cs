using Microsoft.EntityFrameworkCore;
using NetTopologySuite.Geometries;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Places;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Trips;

/// <summary>
/// Pernottamenti del viaggio. Diventano partenza e arrivo consigliati delle giornate: ogni modifica registra
/// anche le giornate il cui punto di partenza o di arrivo cambia.
/// </summary>
public class LodgingService(IAppDbContext db, TripService trips, TripDtoBuilder dtos, TripMutator mutator)
{
    private static readonly GeometryFactory Geometry = new(new PrecisionModel(), 4326);

    public Task<ServiceResult<TripDto>> CreateAsync(Guid userId, Guid tripId, LodgingInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, m => ChangeAsync(m, async trip =>
        {
            var lodging = new Lodging { TripId = tripId, Name = "", Location = Geometry.CreatePoint(new Coordinate(0, 0)) };
            var errors = await ApplyAsync(userId, trip, lodging, input, ct);
            if (errors.Any)
                return ServiceResult<bool>.Invalid(errors.ToDictionary());
            db.Lodgings.Add(lodging);
            trip.Lodgings.Add(lodging);
            m.Upsert("lodging", lodging.Id, lodging.ToDto());
            return ServiceResult<bool>.Ok(true);
        }, ct), ct);

    public Task<ServiceResult<TripDto>> UpdateAsync(Guid userId, Guid tripId, Guid lodgingId, LodgingInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, m => ChangeAsync(m, async trip =>
        {
            if (trip.Lodgings.FirstOrDefault(l => l.Id == lodgingId) is not { } lodging)
                return ServiceResult<bool>.NotFound();
            if (await mutator.ConflictAsync(m, input.BaseVersion, "lodging", lodgingId, "questo pernottamento", ct) is { } conflict)
                return ServiceResult<bool>.Conflict(conflict);
            var errors = await ApplyAsync(userId, trip, lodging, input, ct);
            if (errors.Any)
                return ServiceResult<bool>.Invalid(errors.ToDictionary());
            m.Upsert("lodging", lodging.Id, lodging.ToDto());
            return ServiceResult<bool>.Ok(true);
        }, ct), ct);

    public Task<ServiceResult<TripDto>> DeleteAsync(Guid userId, Guid tripId, Guid lodgingId, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, m => ChangeAsync(m, trip =>
        {
            if (trip.Lodgings.FirstOrDefault(l => l.Id == lodgingId) is not { } lodging)
                return Task.FromResult(ServiceResult<bool>.NotFound());
            trip.Lodgings.Remove(lodging);
            db.Lodgings.Remove(lodging);
            // Le giornate che lo avevano scelto tornano al punto consigliato.
            foreach (var day in trip.Days)
            {
                if (day.StartAnchor.LodgingId == lodgingId)
                    day.StartAnchor = DayAnchor.Auto;
                if (day.EndAnchor.LodgingId == lodgingId)
                    day.EndAnchor = DayAnchor.Auto;
            }
            m.Delete("lodging", lodgingId);
            return Task.FromResult(ServiceResult<bool>.Ok(true));
        }, ct), ct);

    /// <summary>Esegue la modifica e registra le giornate i cui punti di partenza o arrivo sono cambiati.</summary>
    private async Task<ServiceResult<bool>> ChangeAsync(TripMutation m, Func<Trip, Task<ServiceResult<bool>>> change, CancellationToken ct)
    {
        var trip = await db.Trips.Include(t => t.Lodgings).Include(t => t.Transfers).Include(t => t.Days).ThenInclude(d => d.Stops)
            .FirstAsync(t => t.Id == m.TripId, ct);
        var before = trip.Days.ToDictionary(d => d.Id, d => Anchors(d, trip));

        var result = await change(trip);
        if (result.Error is not null)
            return result;

        foreach (var day in trip.Days.OrderBy(d => d.Date))
        {
            var (start, end) = before[day.Id];
            TripPlanService.ResetFirstLegIfStartMoved(day, start, trip.Lodgings, DayTransfers.For(day, trip.Transfers));
            if ((start, end) != Anchors(day, trip))
                m.Upsert("day", day.Id, await dtos.DayAsync(day, trip.Lodgings, trip.Transfers, trip.TimeZone, callProviders: false, ct));
        }
        return result;
    }

    private static (ResolvedAnchor? Start, ResolvedAnchor? End) Anchors(TripDay day, Trip trip)
    {
        var transfers = DayTransfers.For(day, trip.Transfers);
        return (DayAnchors.Start(day, trip.Lodgings, transfers), DayAnchors.End(day, trip.Lodgings, transfers));
    }

    private async Task<ValidationErrors> ApplyAsync(Guid userId, Trip trip, Lodging lodging, LodgingInput input, CancellationToken ct)
    {
        var errors = new ValidationErrors();
        errors.Require(input.CheckIn is not null, "checkIn", "Indica la data di arrivo.");
        errors.Require(input.Nights is >= 1 and <= Lodging.MaxNights, "nights", $"Le notti devono essere tra 1 e {Lodging.MaxNights}.");
        errors.Require(input.Notes is not { Length: > 4000 }, "notes", "Le note possono avere al massimo 4000 caratteri.");
        if (input is { CheckIn: { } checkIn, Nights: >= 1 and <= Lodging.MaxNights and var nights })
        {
            // Si può arrivare la sera prima del primo giorno; l'ultima notte utile è quella dell'ultimo giorno.
            var first = trip.StartDate.AddDays(-1);
            if (checkIn < first || checkIn > trip.EndDate)
                errors.Add("checkIn", $"L'arrivo deve essere tra il {first:dd/MM} e il {trip.EndDate:dd/MM}.");
            else if (checkIn.AddDays(nights) > trip.EndDate.AddDays(1))
                errors.Add("nights", $"L'ultima notte del viaggio è quella del {trip.EndDate:dd/MM}.");
            else if (trip.Lodgings.FirstOrDefault(l => l.Id != lodging.Id && l.CheckIn < checkIn.AddDays(nights) && checkIn < l.CheckOut) is { } other)
                errors.Add("checkIn", $"Le notti si sovrappongono a “{other.Name}” (dal {other.CheckIn:dd/MM} al {other.CheckOut:dd/MM}).");
        }

        if (input.PlaceId is { } placeId)
        {
            var place = await db.Places.AsNoTracking().FirstOrDefaultAsync(p => p.Id == placeId && p.OwnerId == userId, ct);
            if (place is null)
                errors.Add("placeId", "Luogo non trovato tra i tuoi luoghi salvati.");
            if (errors.Any)
                return errors;
            lodging.PlaceId = place!.Id;
            lodging.Name = Text.Clean(input.Name) ?? place.Name;
            lodging.Location = (Point)place.Location.Copy();
            lodging.Address = place.Address;
        }
        else
        {
            var name = input.Name?.Trim();
            errors.Require(!string.IsNullOrEmpty(name) && name.Length <= 200, "name", "Indica il nome dell'alloggio (massimo 200 caratteri).");
            // In modifica la posizione si può lasciare com'è.
            var keepLocation = input.Latitude is null && input.Longitude is null && lodging.Name.Length > 0;
            if (!keepLocation)
            {
                errors.Require(input.Latitude is >= -90 and <= 90, "latitude", "Scegli dove si trova l'alloggio.");
                errors.Require(input.Longitude is >= -180 and <= 180, "longitude", "Scegli dove si trova l'alloggio.");
            }
            errors.Require(input.Address is not { Length: > 300 }, "address", "L'indirizzo può avere al massimo 300 caratteri.");
            if (errors.Any)
                return errors;
            lodging.Name = name!;
            if (!keepLocation)
            {
                lodging.PlaceId = null;
                lodging.Location = Geometry.CreatePoint(new Coordinate(input.Longitude!.Value, input.Latitude!.Value));
                lodging.Address = Text.Clean(input.Address);
            }
        }
        lodging.CheckIn = input.CheckIn!.Value;
        lodging.Nights = input.Nights!.Value;
        lodging.Notes = Text.Clean(input.Notes);
        return errors;
    }
}
