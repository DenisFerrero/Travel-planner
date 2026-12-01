using GeoTimeZone;
using Microsoft.EntityFrameworkCore;
using NetTopologySuite.Geometries;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Places;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Trips;

/// <summary>
/// Spostamenti lunghi del viaggio (voli, treni, traghetti, bus). Compaiono nelle giornate in cui si parte e si
/// arriva e ne spostano partenza, arrivo e ora d'inizio: ogni modifica registra anche quelle giornate.
/// </summary>
public class TransferService(IAppDbContext db, TripService trips, TripDtoBuilder dtos, TripMutator mutator)
{
    private static readonly GeometryFactory Geometry = new(new PrecisionModel(), 4326);

    public Task<ServiceResult<TripDto>> CreateAsync(Guid userId, Guid tripId, TransferInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, m => ChangeAsync(m, async trip =>
        {
            if (input.Id is { } id && await db.Transfers.AsNoTracking().FirstOrDefaultAsync(t => t.Id == id, ct) is { } existing)
            {
                // Stesso spostamento inviato di nuovo (es. coda offline ripetuta): nessuna modifica.
                return existing.TripId == tripId ? ServiceResult<bool>.Ok(true) : ServiceResult<bool>.Conflict("Esiste già uno spostamento con questo identificativo.");
            }
            if (trip.Transfers.Count >= Transfer.MaxPerTrip)
                return ServiceResult<bool>.Invalid(new() { ["kind"] = [$"Un viaggio può avere al massimo {Transfer.MaxPerTrip} spostamenti."] });
            var transfer = new Transfer
            {
                Id = input.Id ?? Guid.CreateVersion7(),
                TripId = tripId,
                FromName = "",
                FromLocation = Geometry.CreatePoint(new Coordinate(0, 0)),
                ToName = "",
                ToLocation = Geometry.CreatePoint(new Coordinate(0, 0)),
            };
            var errors = await ApplyAsync(trip, transfer, input, ct);
            if (errors.Any)
                return ServiceResult<bool>.Invalid(errors.ToDictionary());
            db.Transfers.Add(transfer);
            trip.Transfers.Add(transfer);
            m.Upsert("transfer", transfer.Id, transfer.ToDto());
            return ServiceResult<bool>.Ok(true);
        }, ct), ct);

    public Task<ServiceResult<TripDto>> UpdateAsync(Guid userId, Guid tripId, Guid transferId, TransferInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, m => ChangeAsync(m, async trip =>
        {
            if (trip.Transfers.FirstOrDefault(t => t.Id == transferId) is not { } transfer)
                return ServiceResult<bool>.NotFound();
            if (await mutator.ConflictAsync(m, input.BaseVersion, "transfer", transferId, "questo spostamento", ct) is { } conflict)
                return ServiceResult<bool>.Conflict(conflict);
            var errors = await ApplyAsync(trip, transfer, input, ct);
            if (errors.Any)
                return ServiceResult<bool>.Invalid(errors.ToDictionary());
            m.Upsert("transfer", transfer.Id, transfer.ToDto());
            return ServiceResult<bool>.Ok(true);
        }, ct), ct);

    public Task<ServiceResult<TripDto>> DeleteAsync(Guid userId, Guid tripId, Guid transferId, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, m => ChangeAsync(m, trip =>
        {
            if (trip.Transfers.FirstOrDefault(t => t.Id == transferId) is not { } transfer)
                return Task.FromResult(ServiceResult<bool>.NotFound());
            trip.Transfers.Remove(transfer);
            db.Transfers.Remove(transfer);
            m.Delete("transfer", transferId);
            return Task.FromResult(ServiceResult<bool>.Ok(true));
        }, ct), ct);

    /// <summary>Fuso IANA del punto (anche in mare); quello del viaggio se non si riconosce.</summary>
    public static string TimeZoneAt(double latitude, double longitude, string fallback)
    {
        var id = TimeZoneLookup.GetTimeZone(latitude, longitude).Result;
        return TimeZoneInfo.TryFindSystemTimeZoneById(id, out _) ? id : fallback;
    }

    /// <summary>
    /// Esegue la modifica e registra le giornate in cui lo spostamento partiva o arrivava, prima o dopo: lì cambiano
    /// partenza, arrivo e orari. Se la partenza di una giornata si sposta, il percorso verso la prima tappa non vale più.
    /// </summary>
    private async Task<ServiceResult<bool>> ChangeAsync(TripMutation m, Func<Trip, Task<ServiceResult<bool>>> change, CancellationToken ct)
    {
        var trip = await db.Trips.Include(t => t.Lodgings).Include(t => t.Transfers).Include(t => t.Days).ThenInclude(d => d.Stops)
            .FirstAsync(t => t.Id == m.TripId, ct);
        var before = trip.Days.ToDictionary(d => d.Id, d => DayAnchors.Start(d, trip.Lodgings, DayTransfers.For(d, trip.Transfers)));
        var dates = Dates(trip.Transfers);

        var result = await change(trip);
        if (result.Error is not null)
            return result;

        dates.UnionWith(Dates(trip.Transfers));
        foreach (var day in trip.Days.Where(d => dates.Contains(d.Date)).OrderBy(d => d.Date))
        {
            TripPlanService.ResetFirstLegIfStartMoved(day, before[day.Id], trip.Lodgings, DayTransfers.For(day, trip.Transfers));
            m.Upsert("day", day.Id, await dtos.DayAsync(day, trip.Lodgings, trip.Transfers, trip.TimeZone, callProviders: false, ct));
        }
        return result;
    }

    private static HashSet<DateOnly> Dates(IEnumerable<Transfer> transfers) =>
        transfers.SelectMany(t => new[] { t.DepartureDate, t.ArrivalDate }).ToHashSet();

    private async Task<ValidationErrors> ApplyAsync(Trip trip, Transfer transfer, TransferInput input, CancellationToken ct)
    {
        var errors = new ValidationErrors();
        errors.Require(input.Kind is not null, "kind", "Scegli il mezzo.");
        Point("from", input.From, errors, "Indica da dove si parte.");
        Point("to", input.To, errors, "Indica dove si arriva.");
        errors.Require(input.DepartureDate is not null, "departureDate", "Indica il giorno di partenza.");
        errors.Require(input.ArrivalDate is not null, "arrivalDate", "Indica il giorno di arrivo.");
        errors.Require(Times.TryParse(input.DepartureTime, out var departureTime), "departureTime", "Indica l'ora di partenza nel formato HH:mm.");
        errors.Require(Times.TryParse(input.ArrivalTime, out var arrivalTime), "arrivalTime", "Indica l'ora di arrivo nel formato HH:mm.");
        errors.Require(input.Carrier is not { Length: > 100 }, "carrier", "La compagnia può avere al massimo 100 caratteri.");
        errors.Require(input.Number is not { Length: > 30 }, "number", "Il numero può avere al massimo 30 caratteri.");
        errors.Require(input.BookingCode is not { Length: > 50 }, "bookingCode", "Il codice di prenotazione può avere al massimo 50 caratteri.");
        errors.Require(input.Seats is not { Length: > 100 }, "seats", "I posti possono avere al massimo 100 caratteri.");
        errors.Require(input.Notes is not { Length: > 4000 }, "notes", "Le note possono avere al massimo 4000 caratteri.");

        var members = await db.TripMembers.Where(tm => tm.TripId == trip.Id).Select(tm => tm.UserId).ToListAsync(ct);
        var passengers = (input.PassengerIds ?? []).Distinct().ToList();
        errors.Require(passengers.All(members.Contains), "passengerIds", "Chi viaggia deve partecipare al viaggio.");
        if (errors.Any)
            return errors;

        var (from, to) = (input.From!, input.To!);
        var departureZone = TimeZoneAt(from.Latitude!.Value, from.Longitude!.Value, trip.TimeZone);
        var arrivalZone = TimeZoneAt(to.Latitude!.Value, to.Longitude!.Value, trip.TimeZone);
        var departure = Transfer.Zoned(input.DepartureDate!.Value, departureTime, departureZone);
        var arrival = Transfer.Zoned(input.ArrivalDate!.Value, arrivalTime, arrivalZone);
        if (arrival <= departure)
            errors.Add("arrivalTime", "L'arrivo deve essere dopo la partenza (gli orari sono quelli locali di ciascun luogo).");
        else if (arrival - departure > TimeSpan.FromHours(Transfer.MaxHours))
            errors.Add("arrivalDate", $"Uno spostamento può durare al massimo {Transfer.MaxHours} ore.");
        // Si può partire la sera prima del primo giorno e arrivare il giorno dopo l'ultimo (es. il volo di ritorno).
        var first = trip.StartDate.AddDays(-1);
        if (input.DepartureDate < first || input.DepartureDate > trip.EndDate)
            errors.Add("departureDate", $"La partenza deve essere tra il {first:dd/MM} e il {trip.EndDate:dd/MM}.");
        if (input.ArrivalDate > trip.EndDate.AddDays(1))
            errors.Add("arrivalDate", $"L'arrivo deve essere entro il {trip.EndDate.AddDays(1):dd/MM}.");
        if (errors.Any)
            return errors;

        transfer.Kind = input.Kind!.Value;
        transfer.FromName = from.Name!.Trim();
        transfer.FromLocation = Geometry.CreatePoint(new Coordinate(Math.Round(from.Longitude!.Value, 6), Math.Round(from.Latitude!.Value, 6)));
        transfer.FromAddress = Text.Clean(from.Address);
        transfer.ToName = to.Name!.Trim();
        transfer.ToLocation = Geometry.CreatePoint(new Coordinate(Math.Round(to.Longitude!.Value, 6), Math.Round(to.Latitude!.Value, 6)));
        transfer.ToAddress = Text.Clean(to.Address);
        transfer.DepartureDate = input.DepartureDate!.Value;
        transfer.DepartureTime = departureTime;
        transfer.DepartureTimeZone = departureZone;
        transfer.ArrivalDate = input.ArrivalDate!.Value;
        transfer.ArrivalTime = arrivalTime;
        transfer.ArrivalTimeZone = arrivalZone;
        transfer.Carrier = Text.Clean(input.Carrier);
        transfer.Number = Text.Clean(input.Number);
        transfer.BookingCode = Text.Clean(input.BookingCode);
        transfer.Seats = Text.Clean(input.Seats);
        transfer.Notes = Text.Clean(input.Notes);
        // Tutti i partecipanti = nessuno indicato: chi si aggiunge dopo viaggia anche lui.
        transfer.PassengerIds = members.All(passengers.Contains) ? [] : passengers;
        return errors;
    }

    private static void Point(string field, TransferPointInput? point, ValidationErrors errors, string missing)
    {
        var name = point?.Name?.Trim();
        errors.Require(!string.IsNullOrEmpty(name) && name.Length <= 200, $"{field}.name", missing);
        errors.Require(point?.Latitude is >= -90 and <= 90 && point.Longitude is >= -180 and <= 180, $"{field}.latitude", missing);
        errors.Require(point?.Address is not { Length: > 300 }, $"{field}.address", "L'indirizzo può avere al massimo 300 caratteri.");
    }
}
