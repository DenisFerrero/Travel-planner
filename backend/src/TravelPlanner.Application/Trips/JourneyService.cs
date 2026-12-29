using Microsoft.EntityFrameworkCore;
using NetTopologySuite.Geometries;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Places;
using TravelPlanner.Application.Routing;
using TravelPlanner.Domain.Notifications;
using TravelPlanner.Domain.Trips;
using TravelPlanner.Domain.Users;

namespace TravelPlanner.Application.Trips;

/// <summary>
/// Spostamenti porta a porta: spostamenti, tratte, posizione nella giornata e anticipi del viaggio. Uno spostamento
/// cambia le giornate in cui parte e arriva (partenza, arrivo, orari, avvisi): ogni modifica registra le giornate
/// cambiate e azzera i percorsi scelti delle tratte che ora partono da un altro punto.
/// </summary>
public class JourneyService(IAppDbContext db, TripService trips, TripDtoBuilder dtos, TripMutator mutator)
{
    private static readonly GeometryFactory Geometry = new(new PrecisionModel(), 4326);

    public Task<ServiceResult<TripDto>> CreateAsync(Guid userId, Guid tripId, JourneyInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, m => ChangeAsync(m, async trip =>
        {
            if (input.Id is { } id && await db.Journeys.AsNoTracking().FirstOrDefaultAsync(j => j.Id == id, ct) is { } existing)
            {
                // Stesso spostamento inviato di nuovo (es. richiesta ripetuta): nessuna modifica.
                return existing.TripId == tripId ? ServiceResult<bool>.Ok(true) : ServiceResult<bool>.Conflict("Esiste già uno spostamento con questo identificativo.");
            }
            if (trip.Journeys.Count >= Journey.MaxPerTrip)
                return ServiceResult<bool>.Invalid(new() { ["id"] = [$"Un viaggio può avere al massimo {Journey.MaxPerTrip} spostamenti."] });
            if (input.Legs is { Count: > Journey.MaxLegs })
                return ServiceResult<bool>.Invalid(new() { ["legs"] = [$"Uno spostamento può avere al massimo {Journey.MaxLegs} tratte."] });
            var legIds = (input.Legs ?? []).Select(l => l.Id).OfType<Guid>().ToList();
            if (legIds.Distinct().Count() != legIds.Count || trip.Journeys.SelectMany(j => j.Legs).Any(l => legIds.Contains(l.Id)))
                return ServiceResult<bool>.Conflict("Esiste già una tratta con questo identificativo.");

            var journey = new Journey { Id = input.Id ?? Guid.CreateVersion7(), TripId = tripId };
            var context = await LegContextAsync(m, trip, ct);
            var errors = ApplyJourney(trip, journey, input, creating: true);
            foreach (var (legInput, i) in (input.Legs ?? []).Select((l, i) => (l, i)))
            {
                var leg = NewLeg(journey, legInput.Id);
                var legErrors = ApplyLeg(trip, leg, legInput, context);
                foreach (var (field, messages) in legErrors.ToDictionary())
                    foreach (var message in messages)
                        errors.Add($"legs[{i}].{field}", message);
                leg.SortOrder = i;
                journey.Legs.Add(leg);
            }
            if (!errors.Any)
                DeriveDate(journey, trip, errors);
            if (errors.Any)
                return ServiceResult<bool>.Invalid(errors.ToDictionary());
            db.Journeys.Add(journey);
            trip.Journeys.Add(journey);
            m.Upsert("journeyadd", journey.Id);
            return ServiceResult<bool>.Ok(true);
        }, ct), ct);

    public Task<ServiceResult<TripDto>> UpdateAsync(Guid userId, Guid tripId, Guid journeyId, JourneyInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, m => ChangeAsync(m, async trip =>
        {
            if (trip.Journeys.FirstOrDefault(j => j.Id == journeyId) is not { } journey)
                return ServiceResult<bool>.NotFound();
            if (await mutator.ConflictAsync(m, input.BaseVersion, "journeysettings", journeyId, "questo spostamento", ct) is { } conflict)
                return ServiceResult<bool>.Conflict(conflict);
            var errors = ApplyJourney(trip, journey, input, creating: false);
            if (!errors.Any)
                DeriveDate(journey, trip, errors);
            return errors.Any ? ServiceResult<bool>.Invalid(errors.ToDictionary()) : ServiceResult<bool>.Ok(true);
        }, ct, details: journeyId), ct);

    public Task<ServiceResult<TripDto>> DeleteAsync(Guid userId, Guid tripId, Guid journeyId, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, m => ChangeAsync(m, trip =>
        {
            if (trip.Journeys.FirstOrDefault(j => j.Id == journeyId) is not { } journey)
                return Task.FromResult(ServiceResult<bool>.NotFound());
            trip.Journeys.Remove(journey);
            db.Journeys.Remove(journey);
            Unpair(trip, journey.Legs.Select(l => l.Id).ToHashSet());
            m.Delete("journey", journeyId);
            // Dati generali e tratte: eliminando non si perde ciò che un altro ha appena cambiato lì dentro.
            m.Delete("journeysettings", journeyId);
            foreach (var leg in journey.Legs)
                m.Delete("journeyleg", leg.Id);
            return Task.FromResult(ServiceResult<bool>.Ok(true));
        }, ct), ct);

    public Task<ServiceResult<TripDto>> AddLegAsync(Guid userId, Guid tripId, Guid journeyId, JourneyLegInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, m => ChangeAsync(m, async trip =>
        {
            if (trip.Journeys.FirstOrDefault(j => j.Id == journeyId) is not { } journey)
                return ServiceResult<bool>.NotFound();
            if (input.Id is { } id && await db.JourneyLegs.AsNoTracking().FirstOrDefaultAsync(l => l.Id == id, ct) is { } existing)
                return existing.JourneyId == journeyId ? ServiceResult<bool>.Ok(true) : ServiceResult<bool>.Conflict("Esiste già una tratta con questo identificativo.");
            if (journey.Legs.Count >= Journey.MaxLegs)
                return ServiceResult<bool>.Invalid(new() { ["legs"] = [$"Uno spostamento può avere al massimo {Journey.MaxLegs} tratte."] });
            var leg = NewLeg(journey, input.Id);
            var errors = ApplyLeg(trip, leg, input, await LegContextAsync(m, trip, ct));
            if (errors.Any)
                return ServiceResult<bool>.Invalid(errors.ToDictionary());
            var ordered = journey.Legs.OrderBy(l => l.SortOrder).ToList();
            ordered.Insert(Math.Clamp(input.Position ?? ordered.Count, 0, ordered.Count), leg);
            Renumber(ordered);
            db.JourneyLegs.Add(leg);
            journey.Legs.Add(leg);
            m.Upsert("legadd", leg.Id);
            DeriveDate(journey, trip, errors);
            return ServiceResult<bool>.Ok(true);
        }, ct), ct);

    public Task<ServiceResult<TripDto>> UpdateLegAsync(Guid userId, Guid tripId, Guid journeyId, Guid legId, JourneyLegInput input, CancellationToken ct = default)
    {
        JourneyLeg? delayed = null;
        return trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, m => ChangeAsync(m, async trip =>
        {
            if (trip.Journeys.FirstOrDefault(j => j.Id == journeyId)?.Legs.FirstOrDefault(l => l.Id == legId) is not { } leg)
                return ServiceResult<bool>.NotFound();
            if (await mutator.ConflictAsync(m, input.BaseVersion, "journeyleg", legId, "questa tratta", ct) is { } conflict)
                return ServiceResult<bool>.Conflict(conflict);
            var delay = leg.DelayMinutes;
            var kind = leg.Kind;
            var errors = ApplyLeg(trip, leg, input, await LegContextAsync(m, trip, ct));
            if (errors.Any)
                return ServiceResult<bool>.Invalid(errors.ToDictionary());
            DeriveDate(trip.Journeys.First(j => j.Id == journeyId), trip, errors);
            if (leg.Kind != kind)
                Unpair(trip, [legId]);
            m.Upsert("journeyleg", legId);
            delayed = leg.IsTicketed && leg.DelayMinutes != delay ? leg : null;
            return ServiceResult<bool>.Ok(true);
        }, ct, after: plan => delayed is { } d ? NotifyDelayAsync(m, journeyId, d, plan, ct) : Task.CompletedTask), ct);
    }

    /// <summary>
    /// Ritardo annunciato di una tratta con biglietto (anche dall'app in viaggio): ricalcola il resto dello spostamento e
    /// le tappe dopo nella giornata, e avvisa chi fa la tratta con l'ora d'arrivo a destinazione, al posto della
    /// notifica "ha modificato il programma".
    /// </summary>
    public Task<ServiceResult<TripDto>> SetDelayAsync(Guid userId, Guid tripId, Guid journeyId, Guid legId, LegDelayInput input, CancellationToken ct = default)
    {
        JourneyLeg? delayed = null;
        return trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, m => ChangeAsync(m, trip =>
        {
            if (trip.Journeys.FirstOrDefault(j => j.Id == journeyId)?.Legs.FirstOrDefault(l => l.Id == legId) is not { } leg)
                return Task.FromResult(ServiceResult<bool>.NotFound());
            var errors = new ValidationErrors();
            errors.Require(input.Minutes is >= -120 and <= 1440, "minutes", "Il ritardo deve essere tra -120 e 1440 minuti.");
            errors.Require(leg.IsTicketed && !leg.NeedsTimes, "minutes", "Il ritardo si indica su una tratta con biglietto e orari.");
            if (errors.Any)
                return Task.FromResult(ServiceResult<bool>.Invalid(errors.ToDictionary()));
            if (leg.DelayMinutes == input.Minutes)
                return Task.FromResult(ServiceResult<bool>.Ok(true));
            leg.DelayMinutes = input.Minutes!.Value;
            m.Upsert("journeyleg", legId);
            m.QuietPlan = true;
            delayed = leg;
            return Task.FromResult(ServiceResult<bool>.Ok(true));
        }, ct, after: plan => delayed is { } d ? NotifyDelayAsync(m, journeyId, d, plan, ct) : Task.CompletedTask), ct);
    }

    /// <summary>
    /// Passo segnato come fatto (o tolto) in Oggi da chi lo fa: è suo, quindi basta poter vedere il viaggio. Aggiorna lo
    /// spostamento per tutti (stato del ritrovo) senza la notifica "ha modificato il programma".
    /// </summary>
    public Task<ServiceResult<TripDto>> SetProgressAsync(Guid userId, Guid tripId, Guid journeyId, Guid legId, LegProgressInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Viewer, m => ChangeAsync(m, trip =>
        {
            if (trip.Journeys.FirstOrDefault(j => j.Id == journeyId)?.Legs.FirstOrDefault(l => l.Id == legId) is not { } leg)
                return Task.FromResult(ServiceResult<bool>.NotFound());
            var errors = new ValidationErrors();
            errors.Require(input.Done is not null, "done", "Indica se il passo è fatto.");
            errors.Require(leg.PassengerIds.Count == 0 || leg.PassengerIds.Contains(userId), "legId", "Puoi segnare solo i passi che fai tu.");
            if (errors.Any)
                return Task.FromResult(ServiceResult<bool>.Invalid(errors.ToDictionary()));
            var now = m.Now;
            var at = input.At is { } chosen && chosen <= now && chosen >= now.AddDays(-2) ? chosen : now;
            var mine = leg.Progress.FirstOrDefault(p => p.UserId == userId);
            if (input.Done == true && mine is null)
                leg.Progress.Add(new JourneyLegProgress { LegId = leg.Id, UserId = userId, DoneAt = at });
            else if (input.Done == false && mine is not null)
                leg.Progress.Remove(mine);
            m.Upsert(TripMutation.LegStep, legId);
            m.QuietPlan = true;
            return Task.FromResult(ServiceResult<bool>.Ok(true));
        }, ct), ct);

    /// <summary>
    /// Bozza del ritorno di uno spostamento: tratte in ordine inverso con partenza e arrivo scambiati (la Casa di chi
    /// partiva da casa diventa la sua destinazione), biglietti senza orari, numero né prenotazione da completare, chi
    /// viaggia e i percorsi per persona conservati. Lasciare l'auto diventa riprenderla (rimandando al parcheggio
    /// dell'andata), il ritiro dell'auto a noleggio la riconsegna, i controlli il ritiro bagagli e viceversa. Con un
    /// solo biglietto se ne possono dare già orari e numero.
    /// </summary>
    public Task<ServiceResult<TripDto>> ReverseAsync(Guid userId, Guid tripId, Guid journeyId, JourneyReverseInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, m => ChangeAsync(m, async trip =>
        {
            if (trip.Journeys.FirstOrDefault(j => j.Id == journeyId) is not { } source)
                return ServiceResult<bool>.NotFound();
            if (input.Id is { } id && await db.Journeys.AsNoTracking().FirstOrDefaultAsync(j => j.Id == id, ct) is { } existing)
                return existing.TripId == tripId ? ServiceResult<bool>.Ok(true) : ServiceResult<bool>.Conflict("Esiste già uno spostamento con questo identificativo.");
            if (trip.Journeys.Count >= Journey.MaxPerTrip)
                return ServiceResult<bool>.Invalid(new() { ["id"] = [$"Un viaggio può avere al massimo {Journey.MaxPerTrip} spostamenti."] });
            var errors = new ValidationErrors();
            errors.Require(source.Legs.Count > 0, "journeyId", "Lo spostamento non ha tratte da rovesciare.");
            errors.Require(input.Title is not { Length: > 120 }, "title", "Il titolo può avere al massimo 120 caratteri.");
            var date = input.Date ?? trip.EndDate;
            errors.Require(date >= trip.StartDate.AddDays(-1) && date <= trip.EndDate, "date",
                $"Il giorno dello spostamento deve essere tra il {trip.StartDate.AddDays(-1):dd/MM} e il {trip.EndDate:dd/MM}.");
            if (errors.Any)
                return ServiceResult<bool>.Invalid(errors.ToDictionary());

            var journey = new Journey { Id = input.Id ?? Guid.CreateVersion7(), TripId = tripId, Title = Text.Clean(input.Title), Date = date };
            foreach (var (l, i) in source.Legs.OrderByDescending(l => l.SortOrder).Select((l, i) => (l, i)))
            {
                var kind = l.Kind.Reversed();
                var family = kind.Family();
                var desk = kind.IsParking() || kind.IsRental();
                journey.Legs.Add(new JourneyLeg
                {
                    JourneyId = journey.Id,
                    SortOrder = i,
                    Kind = kind,
                    FromName = l.ToName,
                    FromLocation = (Point?)l.ToLocation?.Copy(),
                    FromAddress = l.ToAddress,
                    FromTimeZone = l.ToTimeZone,
                    FromHomeUserId = l.ToHomeUserId,
                    ToName = l.FromName,
                    ToLocation = (Point?)l.FromLocation?.Copy(),
                    ToAddress = l.FromAddress,
                    ToTimeZone = l.FromTimeZone,
                    ToHomeUserId = l.FromHomeUserId,
                    PassengerIds = [.. l.PassengerIds],
                    DriverId = l.DriverId,
                    Carrier = family == JourneyLegFamily.Free ? null : l.Carrier,
                    BookingCode = desk ? l.BookingCode : null,
                    CheckedBaggage = family == JourneyLegFamily.Ticketed && l.CheckedBaggage,
                    DurationMinutes = family == JourneyLegFamily.Ticketed ? null : l.DurationMinutes,
                    Shuttle = kind.IsParking() && l.Shuttle,
                    ShuttleMinutes = kind.IsParking() && l.Shuttle ? l.ShuttleMinutes : null,
                    Rate = desk ? l.Rate : null,
                    OpeningHours = desk ? l.OpeningHours : null,
                    PairedLegId = kind.PairedKind() == l.Kind ? l.Id : null,
                    CheckInHours = l.CheckInHours,
                    CheckInUrl = l.CheckInUrl,
                    BaggageAllowance = l.BaggageAllowance,
                });
            }
            if (ApplyReturnTicket(journey, input, date, trip) is { Any: true } ticketErrors)
                return ServiceResult<bool>.Invalid(ticketErrors.ToDictionary());
            DeriveDate(journey, trip, errors);
            db.Journeys.Add(journey);
            trip.Journeys.Add(journey);
            m.Upsert("journeyadd", journey.Id);
            return ServiceResult<bool>.Ok(true);
        }, ct), ct);

    /// <summary>Orari e numero dati alla creazione del ritorno, sull'unico biglietto; senza, resta da completare.</summary>
    private static ValidationErrors ApplyReturnTicket(Journey journey, JourneyReverseInput input, DateOnly date, Trip trip)
    {
        var errors = new ValidationErrors();
        var timed = !string.IsNullOrWhiteSpace(input.DepartureTime) || !string.IsNullOrWhiteSpace(input.ArrivalTime) || input.ArrivalDate is not null;
        var number = Text.Clean(input.Number);
        if (!timed && number is null)
            return errors;
        var tickets = journey.Legs.Where(l => l.IsTicketed).ToList();
        errors.Require(tickets.Count == 1, "departureTime", "Orari e numero si indicano qui solo per un ritorno con un biglietto: completali nella tratta.");
        errors.Require(number is not { Length: > 30 }, "number", "Il numero può avere al massimo 30 caratteri.");
        TimeOnly departureTime = default, arrivalTime = default;
        var arrivalDate = input.ArrivalDate ?? date;
        if (timed)
        {
            errors.Require(Times.TryParse(input.DepartureTime, out departureTime), "departureTime", "Indica l’ora di partenza nel formato HH:mm.");
            errors.Require(Times.TryParse(input.ArrivalTime, out arrivalTime), "arrivalTime", "Indica l’ora di arrivo nel formato HH:mm.");
            // Il giorno prima attraversando la linea del cambio di data verso est (es. Auckland → Honolulu).
            errors.Require(arrivalDate >= date.AddDays(-1) && arrivalDate <= trip.EndDate.AddDays(1), "arrivalDate",
                $"L’arrivo deve essere tra il giorno del ritorno e il {trip.EndDate.AddDays(1):dd/MM}.");
        }
        if (errors.Any)
            return errors;
        var ticket = tickets[0];
        ticket.Number = number;
        if (!timed)
            return errors;
        (ticket.DepartureDate, ticket.DepartureTime, ticket.ArrivalDate, ticket.ArrivalTime) = (date, departureTime, arrivalDate, arrivalTime);
        if (ticket.FixedArrival <= ticket.FixedDeparture)
            errors.Add("arrivalTime", "L’arrivo deve essere dopo la partenza (gli orari sono quelli locali di ciascun luogo).");
        else if (ticket.FixedArrival - ticket.FixedDeparture > TimeSpan.FromHours(JourneyLeg.MaxHours))
            errors.Add("arrivalDate", $"Uno spostamento può durare al massimo {JourneyLeg.MaxHours} ore.");
        return errors;
    }

    public Task<ServiceResult<TripDto>> MoveLegAsync(Guid userId, Guid tripId, Guid journeyId, Guid legId, JourneyLegMoveInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, m => ChangeAsync(m, trip =>
        {
            if (trip.Journeys.FirstOrDefault(j => j.Id == journeyId) is not { } journey || journey.Legs.FirstOrDefault(l => l.Id == legId) is not { } leg)
                return Task.FromResult(ServiceResult<bool>.NotFound());
            var ordered = journey.Legs.OrderBy(l => l.SortOrder).Where(l => l != leg).ToList();
            ordered.Insert(Math.Clamp(input.Position ?? ordered.Count, 0, ordered.Count), leg);
            Renumber(ordered);
            return Task.FromResult(ServiceResult<bool>.Ok(true));
        }, ct), ct);

    public Task<ServiceResult<TripDto>> DeleteLegAsync(Guid userId, Guid tripId, Guid journeyId, Guid legId, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, m => ChangeAsync(m, trip =>
        {
            if (trip.Journeys.FirstOrDefault(j => j.Id == journeyId) is not { } journey || journey.Legs.FirstOrDefault(l => l.Id == legId) is not { } leg)
                return Task.FromResult(ServiceResult<bool>.NotFound());
            journey.Legs.Remove(leg);
            db.JourneyLegs.Remove(leg);
            Unpair(trip, [legId]);
            Renumber(journey.Legs.OrderBy(l => l.SortOrder).ToList());
            DeriveDate(journey, trip, new ValidationErrors());
            m.Delete("journeyleg", legId);
            return Task.FromResult(ServiceResult<bool>.Ok(true));
        }, ct), ct);

    /// <summary>
    /// Chi esce dal viaggio sparisce dagli spostamenti: via le tratte che faceva da solo (e gli spostamenti che restano
    /// vuoti), i passi segnati e il posto tra passeggeri e guidatori. Un elenco di passeggeri non resta mai vuoto, perché
    /// vorrebbe dire "tutti". Va chiamata nella stessa modifica che toglie il partecipante.
    /// </summary>
    internal async Task ForgetPersonAsync(TripMutation m, Guid personId, CancellationToken ct) =>
        await ChangeAsync(m, trip =>
        {
            foreach (var journey in trip.Journeys.Where(j => j.Legs.Count > 0).ToList())
            {
                foreach (var leg in journey.Legs.ToList())
                {
                    if (leg.PassengerIds is [var only] && only == personId)
                    {
                        journey.Legs.Remove(leg);
                        db.JourneyLegs.Remove(leg);
                        Unpair(trip, [leg.Id]);
                        m.Delete("journeyleg", leg.Id);
                        continue;
                    }
                    if (leg.PassengerIds.Contains(personId))
                        leg.PassengerIds = [.. leg.PassengerIds.Where(p => p != personId)];
                    if (leg.DriverId == personId)
                        leg.DriverId = null;
                    if (leg.Progress.FirstOrDefault(p => p.UserId == personId) is { } done)
                        leg.Progress.Remove(done);
                }
                if (journey.Legs.Count > 0)
                {
                    Renumber(journey.Legs.OrderBy(l => l.SortOrder).ToList());
                    DeriveDate(journey, trip, new ValidationErrors());
                    continue;
                }
                trip.Journeys.Remove(journey);
                db.Journeys.Remove(journey);
                m.Delete("journey", journey.Id);
                m.Delete("journeysettings", journey.Id);
            }
            m.QuietPlan = true;
            return Task.FromResult(ServiceResult<bool>.Ok(true));
        }, ct);

    /// <summary>
    /// Posizione del blocco nella giornata in cui parte: dopo una tappa o prima di tutte. Senza giornata torna alla
    /// posizione predefinita.
    /// </summary>
    public Task<ServiceResult<TripDto>> PlaceAsync(Guid userId, Guid tripId, Guid journeyId, JourneyPlacementInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, m => ChangeAsync(m, async trip =>
        {
            if (trip.Journeys.FirstOrDefault(j => j.Id == journeyId) is not { } journey)
                return ServiceResult<bool>.NotFound();
            if (input.DayId is not { } dayId)
            {
                journey.Placement = null;
                return ServiceResult<bool>.Ok(true);
            }
            if (trip.Days.FirstOrDefault(d => d.Id == dayId) is not { } day)
                return ServiceResult<bool>.Invalid(new() { ["dayId"] = ["La giornata non appartiene a questo viaggio."] });
            if (input.AfterStopId is { } after && day.Stops.All(s => s.Id != after))
                return ServiceResult<bool>.Invalid(new() { ["afterStopId"] = ["La tappa non è in questa giornata."] });
            var before = await dtos.SnapshotAsync(trip, ct);
            if (before.Plan.Days.FirstOrDefault(d => d.Id == dayId)?.Journeys?.Any(j => j.JourneyId == journeyId && !j.Inbound) != true)
                return ServiceResult<bool>.Invalid(new() { ["dayId"] = ["Lo spostamento si può mettere tra le tappe solo nella giornata in cui parte."] });
            journey.Placement = new JourneyPlacement(dayId, input.AfterStopId);
            return ServiceResult<bool>.Ok(true);
        }, ct, details: journeyId), ct);

    /// <summary>Anticipi degli spostamenti del viaggio (valori assenti = predefiniti).</summary>
    public Task<ServiceResult<TripDto>> SetDefaultsAsync(Guid userId, Guid tripId, JourneyDefaultsInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, m => ChangeAsync(m, trip =>
        {
            var defaults = input.ToDefaults();
            if (!defaults.IsValid())
                return Task.FromResult(ServiceResult<bool>.Invalid(new() { ["defaults"] = [$"Gli anticipi devono essere tra 0 e {JourneyDefaults.MaxMinutes} minuti."] }));
            trip.JourneyDefaults = defaults == JourneyDefaults.Standard ? null : defaults;
            m.Upsert("journeydefaults", tripId);
            return Task.FromResult(ServiceResult<bool>.Ok(true));
        }, ct), ct);

    /// <summary>
    /// Esegue la modifica e registra le giornate cambiate e gli spostamenti (con gli orari ricalcolati). Dove una tappa
    /// ora arriva da un altro punto, il percorso scelto per la sua tratta non vale più.
    /// </summary>
    /// <param name="details">Spostamento di cui si sono cambiati i dati generali (per riconoscere i conflitti).</param>
    /// <param name="after">Chiamata con il viaggio ricalcolato dopo la modifica (es. per le notifiche).</param>
    private async Task<ServiceResult<bool>> ChangeAsync(TripMutation m, Func<Trip, Task<ServiceResult<bool>>> change, CancellationToken ct, Guid? details = null,
        Func<TripPlanResult, Task>? after = null)
    {
        var trip = await db.Trips
            .Include(t => t.Lodgings)
            .Include(t => t.Journeys).ThenInclude(j => j.Legs)
            .Include(t => t.Days).ThenInclude(d => d.Stops)
            .FirstAsync(t => t.Id == m.TripId, ct);
        var before = await dtos.SnapshotAsync(trip, ct);

        var result = await change(trip);
        if (result.Error is not null)
            return result;

        var plan = await dtos.RecordChangesAsync(m, trip, before, ct, details);
        if (after is not null)
            await after(plan);
        return result;
    }

    /// <summary>
    /// Avvisa chi fa la tratta in ritardo (tutti, se è di tutti): numero del volo o del treno, minuti e l'ora d'arrivo
    /// a destinazione di ciascuno, con il proprio percorso ("IB 1234 in ritardo di 50 min: arrivo a Hotel Prado alle
    /// 21:50"). Un nuovo ritardo sulla stessa tratta sostituisce l'avviso non ancora letto.
    /// </summary>
    private async Task NotifyDelayAsync(TripMutation m, Guid journeyId, JourneyLeg leg, TripPlanResult plan, CancellationToken ct)
    {
        if (plan.Journeys.FirstOrDefault(j => j.Id == journeyId) is not { } journey)
            return;
        var members = await db.TripMembers.Where(tm => tm.TripId == m.TripId).Select(tm => tm.UserId).ToListAsync(ct);
        var recipients = leg.PassengerIds.Count == 0 ? members : leg.PassengerIds.Where(members.Contains).ToList();
        foreach (var recipient in recipients)
        {
            if ((journey.People.FirstOrDefault(p => p.UserId == recipient) ?? journey.People.FirstOrDefault(p => p.UserId == null)) is not { } person)
                continue;
            var last = journey.Legs.First(l => l.Id == person.LastLegId);
            m.Notify(recipient, NotificationKind.JourneyDelayed, leg.Number ?? leg.Carrier, leg.DelayMinutes, detail: person.Arrival.Time,
                place: last.To.HomeUserId is null ? last.To.Name : null, replaceFor: leg.Id);
        }
    }

    /// <summary>Le soste di ritorno che rimandavano a tratte eliminate non rimandano più a niente.</summary>
    internal static void Unpair(Trip trip, HashSet<Guid> removed)
    {
        foreach (var leg in trip.Journeys.SelectMany(j => j.Legs))
            if (leg.PairedLegId is { } paired && removed.Contains(paired))
                leg.PairedLegId = null;
    }

    /// <summary>Chi modifica e i partecipanti, per i controlli su Case, passeggeri e guidatore.</summary>
    private sealed record LegContext(Guid UserId, UserHome? Home, List<Guid> Members);

    private async Task<LegContext> LegContextAsync(TripMutation m, Trip trip, CancellationToken ct)
    {
        var home = await db.Users.AsNoTracking().Where(u => u.Id == m.UserId).Select(u => u.Home).FirstOrDefaultAsync(ct);
        var members = await db.TripMembers.Where(tm => tm.TripId == trip.Id).Select(tm => tm.UserId).ToListAsync(ct);
        return new LegContext(m.UserId, home, members);
    }

    private static JourneyLeg NewLeg(Journey journey, Guid? id) => new()
    {
        Id = id ?? Guid.CreateVersion7(),
        JourneyId = journey.Id,
        FromName = "",
        ToName = "",
    };

    private static void Renumber(List<JourneyLeg> ordered)
    {
        for (var i = 0; i < ordered.Count; i++)
            ordered[i].SortOrder = i;
    }

    private static ValidationErrors ApplyJourney(Trip trip, Journey journey, JourneyInput input, bool creating)
    {
        var errors = new ValidationErrors();
        errors.Require(input.Title is not { Length: > 120 }, "title", "Il titolo può avere al massimo 120 caratteri.");
        errors.Require(input.Notes is not { Length: > 4000 }, "notes", "Le note possono avere al massimo 4000 caratteri.");
        errors.Require(input.MeetingNote is not { Length: > 300 }, "meetingNote", "Le indicazioni per il ritrovo possono avere al massimo 300 caratteri.");
        TimeOnly meeting = default;
        errors.Require(string.IsNullOrWhiteSpace(input.MeetingTime) || Times.TryParse(input.MeetingTime, out meeting), "meetingTime",
            "Indica l’ora del ritrovo nel formato HH:mm.");
        if (input.Date is { } date)
            errors.Require(date >= trip.StartDate.AddDays(-1) && date <= trip.EndDate, "date",
                $"Il giorno dello spostamento deve essere tra il {trip.StartDate.AddDays(-1):dd/MM} e il {trip.EndDate:dd/MM}.");
        if (errors.Any)
            return errors;
        journey.Title = Text.Clean(input.Title);
        journey.Notes = Text.Clean(input.Notes);
        journey.MeetingNote = Text.Clean(input.MeetingNote);
        journey.MeetingTime = string.IsNullOrWhiteSpace(input.MeetingTime) ? null : meeting;
        if (input.Date is { } chosen)
            journey.Date = chosen;
        else if (creating)
            journey.Date = default;
        return errors;
    }

    /// <summary>
    /// Giorno dello spostamento: con biglietti o partenze fisse quello della prima, altrimenti quello scelto (che serve).
    /// </summary>
    private static void DeriveDate(Journey journey, Trip trip, ValidationErrors errors)
    {
        var first = journey.Legs.Where(l => l.FixedDeparture is not null).MinBy(l => l.FixedDeparture);
        if (first is not null)
            journey.Date = first.DepartureDate!.Value;
        else if (journey.Date == default)
            errors.Add("date", "Senza biglietti né un’ora di partenza indica il giorno dello spostamento.");
    }


    private ValidationErrors ApplyLeg(Trip trip, JourneyLeg leg, JourneyLegInput input, LegContext context)
    {
        var errors = new ValidationErrors();
        errors.Require(input.Kind is not null, "kind", "Scegli il tipo di tratta.");
        if (errors.Any)
            return errors;
        var kind = input.Kind!.Value;
        var family = kind.Family();
        var from = Point("from", input.From, leg.FromHomeUserId, family, context, errors, "Indica da dove si parte.");
        var to = family == JourneyLegFamily.Stop ? from : Point("to", input.To, leg.ToHomeUserId, family, context, errors, "Indica dove si arriva.");

        // La durata dice quanto dista la Casa: provando altre destinazioni o altri mezzi se ne ricava la posizione. Li
        // cambia solo chi ci abita, finché partecipa al viaggio (dopo la posizione non si usa più).
        if (!errors.Any && new[] { leg.FromHomeUserId, leg.ToHomeUserId }.Any(h => h is { } owner && owner != context.UserId && context.Members.Contains(owner))
            && (kind != leg.Kind || !Same(from!.Value, leg.FromHomeUserId, leg.FromLocation) || !Same(to!.Value, leg.ToHomeUserId, leg.ToLocation)))
            errors.Add("from", "Partenza, arrivo e mezzo di questa tratta li può cambiare solo la persona dalla cui Casa passa.");

        errors.Require(input.Carrier is not { Length: > 100 }, "carrier", "La compagnia può avere al massimo 100 caratteri.");
        errors.Require(input.Number is not { Length: > 30 }, "number", "Il numero può avere al massimo 30 caratteri.");
        errors.Require(input.BookingCode is not { Length: > 50 }, "bookingCode", "Il codice di prenotazione può avere al massimo 50 caratteri.");
        errors.Require(input.Seats is not { Length: > 100 }, "seats", "I posti possono avere al massimo 100 caratteri.");
        errors.Require(input.Terminal is not { Length: > 50 }, "terminal", "Il terminal può avere al massimo 50 caratteri.");
        errors.Require(input.Notes is not { Length: > 4000 }, "notes", "Le note possono avere al massimo 4000 caratteri.");
        errors.Require(input.AdvanceMinutes is null or (>= 0 and <= JourneyDefaults.MaxMinutes), "advanceMinutes",
            $"L’anticipo deve essere tra 0 e {JourneyDefaults.MaxMinutes} minuti.");
        errors.Require(input.ExitMinutes is null or (>= 0 and <= JourneyDefaults.MaxMinutes), "exitMinutes",
            $"Il tempo per uscire deve essere tra 0 e {JourneyDefaults.MaxMinutes} minuti.");
        errors.Require(input.MinConnectionMinutes is null or (>= 0 and <= JourneyDefaults.MaxMinutes), "minConnectionMinutes",
            $"La coincidenza minima deve essere tra 0 e {JourneyDefaults.MaxMinutes} minuti.");
        errors.Require(input.DelayMinutes is null or (>= -120 and <= 1440), "delayMinutes", "Il ritardo deve essere tra -120 e 1440 minuti.");
        errors.Require(input.DurationMinutes is null or (>= 0 and <= 1440), "durationMinutes", "La durata deve essere tra 0 e 1440 minuti.");
        errors.Require(input.ShuttleMinutes is null or (>= 0 and <= 180), "shuttleMinutes", "La navetta deve durare tra 0 e 180 minuti.");
        errors.Require(input.Rate is not { Length: > 200 }, "rate", "La tariffa può avere al massimo 200 caratteri.");
        errors.Require(input.OpeningHours is not { Length: > 200 }, "openingHours", "Gli orari possono avere al massimo 200 caratteri.");
        errors.Require(input.ParkingLevel is not { Length: > 30 }, "parkingLevel", "Il piano può avere al massimo 30 caratteri.");
        errors.Require(input.ParkingSpot is not { Length: > 30 }, "parkingSpot", "Il posto può avere al massimo 30 caratteri.");
        errors.Require(input.ParkingTicket is not { Length: > 50 }, "parkingTicket", "Il numero del ticket può avere al massimo 50 caratteri.");
        errors.Require(input.ParkingNote is not { Length: > 500 }, "parkingNote", "Le indicazioni per ritrovare l’auto possono avere al massimo 500 caratteri.");
        errors.Require(input.CheckInHours is null or (>= 1 and <= 720), "checkInHours", "Il check-in online deve aprire tra 1 e 720 ore prima.");
        errors.Require(input.CheckInUrl is null || input.CheckInUrl.Length <= 500 && Uri.TryCreate(input.CheckInUrl.Trim(), UriKind.Absolute, out var checkIn)
            && checkIn.Scheme == Uri.UriSchemeHttps, "checkInUrl", "Il link del check-in deve essere un indirizzo web (https://...).");
        errors.Require(input.BaggageAllowance is not { Length: > 200 }, "baggageAllowance", "La franchigia bagagli può avere al massimo 200 caratteri.");
        var paired = kind.PairedKind() is not null ? input.PairedLegId : null;
        if (paired is { } pairedId)
            errors.Require(pairedId != leg.Id && trip.Journeys.SelectMany(j => j.Legs).Any(l => l.Id == pairedId && l.Kind == kind.PairedKind()), "pairedLegId",
                kind == JourneyLegKind.ParkingPickup ? "Il parcheggio dell’andata non è in questo viaggio." : "Il ritiro dell’auto a noleggio non è in questo viaggio.");

        var passengers = (input.PassengerIds ?? []).Distinct().ToList();
        errors.Require(passengers.All(context.Members.Contains), "passengerIds", "Chi viaggia deve partecipare al viaggio.");
        var driver = kind == JourneyLegKind.Car ? input.DriverId : null;
        errors.Require(driver is null || context.Members.Contains(driver.Value), "driverId", "Chi guida deve partecipare al viaggio.");

        TimeOnly departureTime = default, arrivalTime = default;
        DateOnly? departureDate = null, arrivalDate = null;
        var firstDay = trip.StartDate.AddDays(-1);
        // Un biglietto senza nessun orario resta da completare (es. il ritorno appena creato).
        var draftTicket = family == JourneyLegFamily.Ticketed && input.DepartureDate is null && input.ArrivalDate is null
            && string.IsNullOrWhiteSpace(input.DepartureTime) && string.IsNullOrWhiteSpace(input.ArrivalTime);
        if (family == JourneyLegFamily.Ticketed && !draftTicket)
        {
            errors.Require(input.DepartureDate is not null, "departureDate", "Indica il giorno di partenza.");
            errors.Require(input.ArrivalDate is not null, "arrivalDate", "Indica il giorno di arrivo.");
            errors.Require(Times.TryParse(input.DepartureTime, out departureTime), "departureTime", "Indica l’ora di partenza nel formato HH:mm.");
            errors.Require(Times.TryParse(input.ArrivalTime, out arrivalTime), "arrivalTime", "Indica l’ora di arrivo nel formato HH:mm.");
            (departureDate, arrivalDate) = (input.DepartureDate, input.ArrivalDate);
        }
        else if (family == JourneyLegFamily.Free && (input.DepartureDate is not null || !string.IsNullOrWhiteSpace(input.DepartureTime)))
        {
            errors.Require(input.DepartureDate is not null, "departureDate", "Indica il giorno della partenza fissa.");
            errors.Require(Times.TryParse(input.DepartureTime, out departureTime), "departureTime", "Indica l’ora di partenza nel formato HH:mm.");
            departureDate = input.DepartureDate;
        }
        if (departureDate is { } dd && (dd < firstDay || dd > trip.EndDate))
            errors.Add("departureDate", $"La partenza deve essere tra il {firstDay:dd/MM} e il {trip.EndDate:dd/MM}.");
        if (arrivalDate is { } ad && ad > trip.EndDate.AddDays(1))
            errors.Add("arrivalDate", $"L’arrivo deve essere entro il {trip.EndDate.AddDays(1):dd/MM}.");
        if (errors.Any)
            return errors;

        var fromZone = from!.Value.HomeUserId is { } fromHome ? HomeZone(fromHome, context, leg.FromHomeUserId == fromHome ? leg.FromTimeZone : trip.TimeZone) : TimeZones.At(from.Value.Latitude, from.Value.Longitude, trip.TimeZone);
        var toZone = to!.Value.HomeUserId is { } toHome ? HomeZone(toHome, context, leg.ToHomeUserId == toHome ? leg.ToTimeZone : trip.TimeZone) : TimeZones.At(to.Value.Latitude, to.Value.Longitude, trip.TimeZone);
        if (family == JourneyLegFamily.Ticketed && !draftTicket)
        {
            var departure = JourneyLeg.Zoned(departureDate!.Value, departureTime, fromZone);
            var arrival = JourneyLeg.Zoned(arrivalDate!.Value, arrivalTime, toZone);
            if (arrival <= departure)
                errors.Add("arrivalTime", "L’arrivo deve essere dopo la partenza (gli orari sono quelli locali di ciascun luogo).");
            else if (arrival - departure > TimeSpan.FromHours(JourneyLeg.MaxHours))
                errors.Add("arrivalDate", $"Uno spostamento può durare al massimo {JourneyLeg.MaxHours} ore.");
            if (errors.Any)
                return errors;
        }

        // Il ritardo annunciato era quello degli orari di prima: riprogrammato il biglietto non vale più, a meno che non se ne
        // indichi uno diverso nella stessa modifica (l'app rimanda quello che aveva).
        var rescheduled = leg.DepartureDate is not null
            && (leg.DepartureDate, leg.DepartureTime, leg.ArrivalDate, leg.ArrivalTime) != (departureDate, departureTime, arrivalDate, arrivalTime);
        var announced = rescheduled && (input.DelayMinutes ?? leg.DelayMinutes) == leg.DelayMinutes ? 0 : input.DelayMinutes ?? leg.DelayMinutes;

        leg.Kind = kind;
        (leg.FromName, leg.FromLocation, leg.FromAddress, leg.FromHomeUserId) = Store(from.Value);
        leg.FromTimeZone = fromZone;
        (leg.ToName, leg.ToLocation, leg.ToAddress, leg.ToHomeUserId) = Store(to.Value);
        leg.ToTimeZone = toZone;
        // Tutti i partecipanti = nessuno indicato: chi si aggiunge dopo viaggia anche lui.
        leg.PassengerIds = context.Members.All(passengers.Contains) ? [] : passengers;
        leg.DriverId = driver;
        leg.DepartureDate = departureDate;
        leg.DepartureTime = departureDate is null ? null : departureTime;
        leg.ArrivalDate = arrivalDate;
        leg.ArrivalTime = arrivalDate is null ? null : arrivalTime;
        leg.Carrier = Text.Clean(input.Carrier);
        leg.Number = family == JourneyLegFamily.Ticketed ? Text.Clean(input.Number) : null;
        leg.BookingCode = Text.Clean(input.BookingCode);
        leg.Seats = family == JourneyLegFamily.Ticketed ? Text.Clean(input.Seats) : null;
        leg.Terminal = family == JourneyLegFamily.Ticketed ? Text.Clean(input.Terminal) : null;
        leg.Notes = Text.Clean(input.Notes);
        leg.AdvanceMinutes = family == JourneyLegFamily.Ticketed ? input.AdvanceMinutes : null;
        leg.ExitMinutes = family == JourneyLegFamily.Ticketed ? input.ExitMinutes : null;
        leg.MinConnectionMinutes = family == JourneyLegFamily.Ticketed ? input.MinConnectionMinutes : null;
        leg.CheckedBaggage = family == JourneyLegFamily.Ticketed && input.CheckedBaggage == true;
        leg.DelayMinutes = family == JourneyLegFamily.Ticketed && !draftTicket ? announced : 0;
        leg.DurationMinutes = family == JourneyLegFamily.Ticketed ? null : input.DurationMinutes;
        leg.Shuttle = kind.IsParking() && input.Shuttle == true;
        leg.ShuttleMinutes = leg.Shuttle ? input.ShuttleMinutes : null;
        var desk = kind.IsParking() || kind.IsRental();
        leg.Rate = desk ? Text.Clean(input.Rate) : null;
        leg.OpeningHours = desk ? Text.Clean(input.OpeningHours) : null;
        var parked = kind == JourneyLegKind.ParkingDrop;
        leg.ParkingLevel = parked ? Text.Clean(input.ParkingLevel) : null;
        leg.ParkingSpot = parked ? Text.Clean(input.ParkingSpot) : null;
        leg.ParkingTicket = parked ? Text.Clean(input.ParkingTicket) : null;
        leg.ParkingNote = parked ? Text.Clean(input.ParkingNote) : null;
        leg.PairedLegId = paired;
        leg.CheckInHours = family == JourneyLegFamily.Ticketed ? input.CheckInHours : null;
        leg.CheckInUrl = family == JourneyLegFamily.Ticketed ? Text.Clean(input.CheckInUrl) : null;
        leg.BaggageAllowance = family == JourneyLegFamily.Ticketed ? Text.Clean(input.BaggageAllowance) : null;
        return errors;
    }

    private readonly record struct PointValue(string Name, double Latitude, double Longitude, string? Address, Guid? HomeUserId);

    /// <summary>
    /// Luogo della tratta. La Casa si può scegliere solo come la propria (e se è impostata); quella di un altro resta solo
    /// se c'era già.
    /// </summary>
    private static PointValue? Point(string field, JourneyPointInput? point, Guid? current, JourneyLegFamily family, LegContext context, ValidationErrors errors,
        string missing)
    {
        if (point?.HomeUserId is { } home)
        {
            if (family == JourneyLegFamily.Ticketed)
                errors.Add(field, "Una tratta con biglietto parte e arriva in una stazione, un porto o un aeroporto, non da casa.");
            else if (home == context.UserId && context.Home is null)
                errors.Add(field, "Imposta prima la tua Casa nell’account.");
            else if (home != context.UserId && home != current)
                errors.Add(field, "Puoi scegliere solo la tua Casa.");
            return errors.Any ? null : new PointValue(JourneyLeg.HomeName, 0, 0, null, home);
        }
        var name = point?.Name?.Trim();
        errors.Require(!string.IsNullOrEmpty(name) && name.Length <= 200, $"{field}.name", missing);
        errors.Require(point?.Latitude is >= -90 and <= 90 && point.Longitude is >= -180 and <= 180, $"{field}.latitude", missing);
        errors.Require(point?.Address is not { Length: > 300 }, $"{field}.address", "L’indirizzo può avere al massimo 300 caratteri.");
        return errors.Any ? null : new PointValue(name!, Math.Round(point!.Latitude!.Value, 6), Math.Round(point.Longitude!.Value, 6), Text.Clean(point.Address), null);
    }

    private static (string, Point?, string?, Guid?) Store(PointValue p) => p.HomeUserId is { } home
        ? (JourneyLeg.HomeName, null, null, home)
        : (p.Name, Geometry.CreatePoint(new Coordinate(p.Longitude, p.Latitude)), p.Address, null);

    /// <summary>Fuso della Casa: di quella di un altro resta quello già salvato, chiunque salvi la tratta.</summary>
    private static string HomeZone(Guid userId, LegContext context, string saved) =>
        userId == context.UserId && context.Home is { } home ? home.TimeZone : saved;

    private static bool Same(PointValue point, Guid? home, Point? location) => point.HomeUserId is { } id
        ? id == home
        : home is null && location is not null && Math.Abs(location.Y - point.Latitude) < 1e-6 && Math.Abs(location.X - point.Longitude) < 1e-6;
}
