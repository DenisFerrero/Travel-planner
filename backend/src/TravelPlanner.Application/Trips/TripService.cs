using System.Text.RegularExpressions;
using Microsoft.EntityFrameworkCore;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Notifications;
using TravelPlanner.Application.Realtime;
using TravelPlanner.Application.Places;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Trips;

/// <summary>Viaggi dell'utente: creazione, dati generali, date e registro modifiche.</summary>
public partial class TripService(IAppDbContext db, TripMutator mutator, TripDtoBuilder dtos, TimeProvider clock, ITripNotifier notifier, IFileStorage storage, NotificationWriter notifications,
    EditContext edit)
{
    public const int MaxChangesPerPage = 500;

    public async Task<List<TripSummaryDto>> ListAsync(Guid userId, CancellationToken ct = default) =>
        await db.Trips
            .Where(t => t.Members.Any(m => m.UserId == userId))
            .OrderBy(t => t.StartDate)
            .ThenBy(t => t.Name)
            .Select(t => new TripSummaryDto(
                t.Id,
                t.Name,
                t.StartDate,
                t.EndDate,
                t.Members.First(m => m.UserId == userId).Role,
                t.Members.Count,
                t.Days.SelectMany(d => d.Stops).Count(),
                t.Version,
                t.UpdatedAt))
            .ToListAsync(ct);

    public async Task<TripDto?> GetAsync(Guid userId, Guid tripId, CancellationToken ct = default)
    {
        if (await mutator.GetRoleAsync(tripId, userId, ct) is not { } role)
            return null;
        var trip = await LoadAsync(tripId, ct);
        return trip is null ? null : await dtos.BuildAsync(trip, role, callProviders: true, ct, userId);
    }

    public async Task<ServiceResult<TripDto>> CreateAsync(Guid userId, TripInput input, CancellationToken ct = default)
    {
        var errors = Validate(input);
        if (errors.Any)
            return ServiceResult<TripDto>.Invalid(errors.ToDictionary());

        if (await AlreadyCreatedAsync(userId, ct) is { } created)
            return created;

        var now = clock.GetUtcNow();
        var trip = new Trip
        {
            Id = NewTripId(),
            Name = input.Name!.Trim(),
            Description = Text.Clean(input.Description),
            StartDate = input.StartDate!.Value,
            EndDate = input.EndDate!.Value,
            TimeZone = input.TimeZone?.Trim() is { Length: > 0 } tz ? tz : "Europe/Rome",
            Currency = input.Currency?.Trim().ToUpperInvariant() is { Length: > 0 } currency ? currency : "EUR",
            CreatedAt = now,
            UpdatedAt = now,
        };
        trip.Members.Add(new TripMember { UserId = userId, Role = TripRole.Owner, AddedAt = now });
        for (var date = trip.StartDate; date <= trip.EndDate; date = date.AddDays(1))
            trip.Days.Add(new TripDay { Date = date });

        db.Trips.Add(trip);
        await db.SaveChangesAsync(ct);
        return ServiceResult<TripDto>.Ok(await dtos.BuildAsync((await LoadAsync(trip.Id, ct))!, TripRole.Owner, callProviders: true, ct, userId));
    }

    /// <summary>
    /// Aggiorna i dati generali. Se cambia la data di inizio le giornate si spostano insieme (il giorno 1 resta il giorno 1);
    /// le giornate in eccesso si eliminano solo senza tappe e, se hanno altro (diario, note, collegamenti, pernottamenti
    /// o spostamenti che si tolgono), solo con <see cref="TripInput.ConfirmRemovedDays"/>: mai in silenzio.
    /// </summary>
    public Task<ServiceResult<TripDto>> UpdateAsync(Guid userId, Guid tripId, TripInput input, CancellationToken ct = default) =>
        MutateAndLoadAsync(userId, tripId, TripRole.Editor, async m =>
        {
            var errors = Validate(input);
            if (errors.Any)
                return ServiceResult<bool>.Invalid(errors.ToDictionary());

            var trip = await db.Trips.Include(t => t.Lodgings).Include(t => t.Journeys).ThenInclude(j => j.Legs).Include(t => t.Days).ThenInclude(d => d.Stops)
                .FirstAsync(t => t.Id == tripId, ct);
            if (await mutator.ConflictAsync(m, input.BaseVersion, "tripsettings", tripId, "i dati del viaggio", ct) is { } conflict)
                return ServiceResult<bool>.Conflict(conflict);
            // Spese (con il loro cambio) e budget sono nella valuta del viaggio: cambiarla senza riconvertirli
            // sbaglierebbe tutti i conti. Si cambia solo finché non ci sono.
            var currency = input.Currency?.Trim().ToUpperInvariant() is { Length: > 0 } c ? c : trip.Currency;
            if (currency != trip.Currency && (trip.Budget is not null || await db.Expenses.AnyAsync(e => e.TripId == tripId, ct)))
                return ServiceResult<bool>.Invalid(new()
                {
                    ["currency"] = ["La valuta non si può cambiare in un viaggio con spese o budget: resterebbero nella valuta di prima."],
                });
            var startDate = input.StartDate!.Value;
            var endDate = input.EndDate!.Value;

            var offset = startDate.DayNumber - trip.StartDate.DayNumber;
            var shifted = trip.Days.Select(d => (Day: d, Date: d.Date.AddDays(offset))).ToList();
            var outside = shifted.Where(x => x.Date > endDate).ToList();
            if (outside.Any(x => x.Day.Stops.Count > 0))
            {
                var dates = string.Join(", ", outside.Where(x => x.Day.Stops.Count > 0).Select(x => x.Day.Date.ToString("dd/MM")));
                return ServiceResult<bool>.Invalid(new() { ["endDate"] = [$"Le giornate del {dates} hanno delle tappe: spostale o eliminale prima di accorciare il viaggio."] });
            }
            var removedIds = outside.Select(x => x.Day.Id).ToList();
            var diary = removedIds.Count == 0 ? [] : await db.DiaryEntries.Where(e => removedIds.Contains(e.DayId)).ToListAsync(ct);
            var linkedExpenses = removedIds.Count == 0 ? [] : await db.Expenses.Where(e => e.DayId != null && removedIds.Contains(e.DayId.Value)).ToListAsync(ct);
            if (removedIds.Count > 0 && input.ConfirmRemovedDays != true)
            {
                var content = diary.Count > 0 || linkedExpenses.Count > 0
                    || outside.Any(x => x.Day.Title is not null || x.Day.Notes is not null)
                    // Anche le notti tagliate: la prenotazione dell'alloggio dice altro.
                    || trip.Lodgings.Any(l => l.CheckIn.AddDays(offset + l.Nights) > endDate.AddDays(1))
                    || trip.Journeys.Any(j => j.Date.AddDays(offset) > endDate)
                    || await db.Attachments.AnyAsync(a => a.DayId != null && removedIds.Contains(a.DayId.Value), ct)
                    || await db.Proposals.AnyAsync(p => p.DayId != null && removedIds.Contains(p.DayId.Value), ct)
                    || await db.TripPhotos.AnyAsync(p => p.DayId != null && removedIds.Contains(p.DayId.Value), ct);
                if (content)
                {
                    var dates = string.Join(", ", outside.Select(x => x.Day.Date.ToString("dd/MM")));
                    return ServiceResult<bool>.Invalid(new()
                    {
                        ["confirmRemovedDays"] = [$"Le giornate del {dates} hanno diario, note, spese o altro: conferma per eliminarle accorciando il viaggio."],
                    });
                }
            }

            trip.Name = input.Name!.Trim();
            trip.Description = Text.Clean(input.Description);
            trip.TimeZone = input.TimeZone?.Trim() is { Length: > 0 } tz ? tz : trip.TimeZone;
            trip.Currency = currency;

            // Confermato: il diario se ne va con la giornata; le spese restano con la loro data.
            foreach (var entry in diary)
            {
                db.DiaryEntries.Remove(entry);
                m.Delete("diary", entry.Id);
            }
            foreach (var expense in linkedExpenses)
            {
                expense.Date ??= outside.First(x => x.Day.Id == expense.DayId).Date;
                expense.DayId = null;
                expense.StopId = null;
            }
            foreach (var (day, _) in outside)
            {
                db.TripDays.Remove(day);
                m.Delete("day", day.Id);
            }
            foreach (var (day, date) in shifted.Except(outside))
                day.Date = date;
            var existing = shifted.Except(outside).Select(x => x.Date).ToHashSet();
            for (var date = startDate; date <= endDate; date = date.AddDays(1))
                if (!existing.Contains(date))
                {
                    // Add esplicito: con l'Id già valorizzato EF tratterebbe la giornata come esistente.
                    var day = new TripDay { TripId = trip.Id, Date = date };
                    db.TripDays.Add(day);
                    trip.Days.Add(day);
                }

            trip.StartDate = startDate;
            trip.EndDate = endDate;

            // I pernottamenti seguono le giornate; quelli rimasti oltre la fine si tolgono o si accorciano.
            foreach (var lodging in trip.Lodgings.ToList())
            {
                lodging.CheckIn = lodging.CheckIn.AddDays(offset);
                if (lodging.CheckIn > endDate)
                {
                    db.Lodgings.Remove(lodging);
                    trip.Lodgings.Remove(lodging);
                    m.Delete("lodging", lodging.Id);
                    continue;
                }
                var nights = Math.Min(lodging.Nights, endDate.AddDays(1).DayNumber - lodging.CheckIn.DayNumber);
                if (offset != 0 || nights != lodging.Nights)
                {
                    lodging.Nights = nights;
                    m.Upsert("lodging", lodging.Id);
                }
            }

            // Anche gli spostamenti seguono le giornate (stessi orari locali); quelli che partirebbero oltre la fine si tolgono.
            foreach (var journey in trip.Journeys.ToList())
            {
                journey.Date = journey.Date.AddDays(offset);
                if (journey.Date > endDate)
                {
                    db.Journeys.Remove(journey);
                    trip.Journeys.Remove(journey);
                    JourneyService.Unpair(trip, journey.Legs.Select(l => l.Id).ToHashSet());
                    m.Delete("journey", journey.Id);
                    continue;
                }
                foreach (var leg in journey.Legs)
                {
                    leg.DepartureDate = leg.DepartureDate?.AddDays(offset);
                    leg.ArrivalDate = leg.ArrivalDate?.AddDays(offset);
                }
            }

            m.Upsert("trip", trip.Id);
            m.Upsert("tripsettings", trip.Id);
            var plan = await dtos.PlanAsync(trip.Days.Where(d => d.Date >= startDate && d.Date <= endDate), trip.Lodgings,
                await JourneyContext.ForTripAsync(db, trip, ct), trip.TimeZone, callProviders: false, ct);
            foreach (var day in plan.Days)
                m.Upsert("day", day.Id);
            if (offset != 0)
                foreach (var journey in plan.Journeys)
                    m.Upsert("journey", journey.Id);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    /// <summary>
    /// Elimina il viaggio, se si è proprietari. Con <paramref name="onlyIfAlone"/> solo se non partecipa nessun altro
    /// (conflitto se nel frattempo è entrato qualcuno).
    /// </summary>
    public async Task<ServiceResult<bool>> DeleteAsync(Guid userId, Guid tripId, CancellationToken ct = default, bool onlyIfAlone = false)
    {
        var role = await mutator.GetRoleAsync(tripId, userId, ct);
        if (role is null)
            return ServiceResult<bool>.NotFound();
        if (role < TripRole.Owner)
            return ServiceResult<bool>.Forbidden();
        List<Guid> recipients;
        // I file possono stare ancora nella cartella con il nome di prima (spostamento non ancora fatto).
        var folder = await db.Trips.Where(t => t.Id == tripId).Select(t => new { t.Number, t.Name }).FirstAsync(ct);
        var keys = await db.Attachments.Where(a => a.TripId == tripId).Select(a => a.StorageKey).ToListAsync(ct);
        await using (var transaction = await db.Database.BeginTransactionAsync(ct))
        {
            // Il ruolo si rilegge quando è il proprio turno: chi ha appena ceduto il viaggio non lo elimina più.
            if (await db.IncrementTripVersionAsync(tripId, clock.GetUtcNow(), ct) == 0 || await mutator.GetRoleAsync(tripId, userId, ct) is not { } current)
                return ServiceResult<bool>.NotFound();
            if (current < TripRole.Owner)
                return ServiceResult<bool>.Forbidden();
            if (onlyIfAlone && await db.TripMembers.AnyAsync(x => x.TripId == tripId && x.UserId != userId, ct))
                return ServiceResult<bool>.Conflict("Il viaggio ha altri partecipanti.");
            recipients = await notifications.TripDeletedAsync(tripId, userId, clock.GetUtcNow(), ct);
            await db.SaveChangesAsync(ct);
            await db.Trips.Where(t => t.Id == tripId).ExecuteDeleteAsync(ct);
            await transaction.CommitAsync(ct);
        }
        // Il viaggio non c'è più: file e avvisi non dipendono da chi ha smesso di aspettare la risposta.
        foreach (var key in keys)
            await storage.DeleteAsync(key, CancellationToken.None);
        await storage.DeletePrefixAsync(TripFolders.FolderName(folder.Number, folder.Name) + "/", CancellationToken.None);
        await notifier.TripDeletedAsync(tripId, userId, CancellationToken.None);
        if (recipients.Count > 0)
            await notifier.NotificationsChangedAsync(recipients, CancellationToken.None);
        return ServiceResult<bool>.Ok(true);
    }

    /// <summary>Modifiche successive alla versione <paramref name="since"/>, in ordine di applicazione.</summary>
    public async Task<ServiceResult<TripChangesDto>> GetChangesAsync(Guid userId, Guid tripId, long since, CancellationToken ct = default)
    {
        if (await mutator.GetRoleAsync(tripId, userId, ct) is null)
            return ServiceResult<TripChangesDto>.NotFound();

        var version = await db.Trips.Where(t => t.Id == tripId).Select(t => t.Version).FirstAsync(ct);
        var changes = await db.TripChanges
            .Where(c => c.TripId == tripId && c.Version > since)
            .OrderBy(c => c.Id)
            .Take(MaxChangesPerPage + 1)
            .ToListAsync(ct);
        var hasMore = changes.Count > MaxChangesPerPage;
        if (hasMore)
        {
            // Non si spezza una versione a metà: la pagina finisce con l'ultima versione completa, o ne contiene una sola
            // se è più lunga di una pagina.
            var lastVersion = changes[MaxChangesPerPage].Version;
            var first = changes[0].Version;
            changes = lastVersion == first
                ? await db.TripChanges.Where(c => c.TripId == tripId && c.Version == first).OrderBy(c => c.Id).ToListAsync(ct)
                : changes.Take(MaxChangesPerPage).Where(c => c.Version < lastVersion).ToList();
            hasMore = version > changes[^1].Version;
        }

        var dtos = changes.Select(c => new TripChangeDto(c.Version, c.Entity, c.EntityId, c.Op, c.UserId, c.CreatedAt)).ToList();
        return ServiceResult<TripChangesDto>.Ok(new TripChangesDto(version, dtos, hasMore));
    }

    internal async Task<ServiceResult<TripDto>> MutateAndLoadAsync(
        Guid userId,
        Guid tripId,
        TripRole requiredRole,
        Func<TripMutation, Task<ServiceResult<bool>>> action,
        CancellationToken ct)
    {
        TripRole? role = null;
        var result = await mutator.RunAsync(tripId, userId, requiredRole, m =>
        {
            role = m.Role;
            return action(m);
        }, ct);
        if (result.Error is not null)
            return new ServiceResult<TripDto>(null, result.Error, result.ValidationErrors, result.Message);

        db.ChangeTracker.Clear();
        // Richiesta ripetuta: la modifica non si è rifatta e il ruolo va letto.
        role ??= await mutator.GetRoleAsync(tripId, userId, ct);
        var trip = await LoadAsync(tripId, ct);
        return trip is null || role is not { } current
            ? ServiceResult<TripDto>.NotFound()
            : ServiceResult<TripDto>.Ok(await dtos.BuildAsync(trip, current, callProviders: true, ct, userId));
    }

    /// <summary>
    /// Viaggio già creato dalla stessa richiesta (risposta persa e richiesta ripetuta): i viaggi nuovi hanno come
    /// identificativo quello della richiesta. Null se non c'è ancora.
    /// </summary>
    internal async Task<ServiceResult<TripDto>?> AlreadyCreatedAsync(Guid userId, CancellationToken ct)
    {
        if (edit.RequestKey is not { } key || !await db.Trips.AnyAsync(t => t.Id == key, ct))
            return null;
        return await GetAsync(userId, key, ct) is { } trip
            ? ServiceResult<TripDto>.Ok(trip)
            : ServiceResult<TripDto>.Conflict("Esiste già un elemento con questo identificativo.");
    }

    internal Guid NewTripId() => edit.RequestKey ?? Guid.CreateVersion7();

    internal Task<Trip?> LoadAsync(Guid tripId, CancellationToken ct) =>
        db.Trips
            .AsNoTracking()
            .Include(t => t.Members).ThenInclude(m => m.User)
            .Include(t => t.Days).ThenInclude(d => d.Stops)
            .Include(t => t.Lodgings)
            .Include(t => t.Journeys).ThenInclude(j => j.Legs)
            .Include(t => t.Expenses)
            .Include(t => t.Attachments)
            .Include(t => t.Checklist)
            .Include(t => t.Proposals).ThenInclude(p => p.Options)
            .Include(t => t.Reviews)
            .Include(t => t.Diary)
            .FirstOrDefaultAsync(t => t.Id == tripId, ct);

    /// <summary>Divide la galleria delle foto per chi le ha caricate, oppure per giornata (scelta di tutto il gruppo).</summary>
    public Task<ServiceResult<TripDto>> SetPhotoGroupingAsync(Guid userId, Guid tripId, PhotoGroupingInput input, CancellationToken ct = default) =>
        MutateAndLoadAsync(userId, tripId, TripRole.Editor, async m =>
        {
            var trip = await db.Trips.FirstAsync(t => t.Id == tripId, ct);
            trip.PhotosByPerson = input.ByPerson;
            m.Upsert("trip", trip.Id);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    /// <summary>
    /// Promemoria dei conti aperti a viaggio finito: scelta personale di ogni partecipante, anche di chi può solo
    /// vedere. Non cambia il viaggio per gli altri, quindi niente versione nuova né avvisi al gruppo.
    /// </summary>
    public async Task<ServiceResult<TripDto>> SetDebtRemindersAsync(Guid userId, Guid tripId, DebtRemindersInput input, CancellationToken ct = default)
    {
        if (input.Days is not { } days || !TripMember.DebtReminderIntervals.Contains(days))
            return ServiceResult<TripDto>.Invalid(new() { ["days"] = ["I promemoria dei conti si possono avere ogni 3, 7 o 14 giorni, oppure mai."] });
        if (await db.TripMembers.FirstOrDefaultAsync(m => m.TripId == tripId && m.UserId == userId, ct) is not { } member)
            return ServiceResult<TripDto>.NotFound();

        member.DebtReminderDays = days;
        await db.SaveChangesAsync(ct);
        db.ChangeTracker.Clear();
        return await GetAsync(userId, tripId, ct) is { } trip ? ServiceResult<TripDto>.Ok(trip) : ServiceResult<TripDto>.NotFound();
    }

    /// <summary>Imposta (o toglie) il budget previsto del viaggio.</summary>
    public Task<ServiceResult<TripDto>> SetBudgetAsync(Guid userId, Guid tripId, BudgetInput input, CancellationToken ct = default) =>
        MutateAndLoadAsync(userId, tripId, TripRole.Editor, async m =>
        {
            if (await mutator.ConflictAsync(m, input.BaseVersion, "budget", tripId, "il budget", ct) is { } conflict)
                return ServiceResult<bool>.Conflict(conflict);

            static bool Valid(decimal amount) => amount > 0 && decimal.Round(amount, 2) == amount;
            var categories = input.Categories ?? [];
            var errors = new ValidationErrors();
            errors.Require(input.Total is null || Valid(input.Total.Value), "total", "Il budget deve essere maggiore di zero, con al massimo due decimali.");
            errors.Require(categories.All(c => c.Category != ExpenseCategory.Settlement) && categories.Select(c => c.Category).Distinct().Count() == categories.Count,
                "categories", "Indica al massimo un budget per ogni categoria di spesa (i rimborsi non ne hanno).");
            errors.Require(categories.All(c => Valid(c.Amount)), "categories", "Il budget deve essere maggiore di zero, con al massimo due decimali.");
            errors.Require(input.Total is not > TripBudget.MaxAmount, "total", "L'importo è troppo alto (al massimo un miliardo).");
            errors.Require(categories.All(c => c.Amount <= TripBudget.MaxAmount), "categories", "L'importo è troppo alto (al massimo un miliardo).");
            if (errors.Any)
                return ServiceResult<bool>.Invalid(errors.ToDictionary());

            var trip = await db.Trips.FirstAsync(t => t.Id == tripId, ct);
            trip.Budget = input.Total is null && categories.Count == 0
                ? null
                : new TripBudget(input.Total, input.PerPerson ?? false, [.. categories.OrderBy(c => c.Category)]);
            if (trip.Budget is null)
                m.Delete("budget", tripId);
            else
                m.Upsert("budget", tripId);
            await BudgetAlerts.CheckAsync(db, m, await BudgetAlerts.SpentAsync(db, tripId, ct), budgetChanged: true, ct);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    private static ValidationErrors Validate(TripInput input)
    {
        var errors = new ValidationErrors();
        var name = input.Name?.Trim();
        errors.Require(!string.IsNullOrEmpty(name) && name.Length <= 120, "name", "Il nome è obbligatorio (massimo 120 caratteri).");
        errors.Require(input.Description is not { Length: > 4000 }, "description", "La descrizione può avere al massimo 4000 caratteri.");
        errors.Require(input.StartDate is not null, "startDate", "Indica la data di inizio.");
        errors.Require(input.EndDate is not null, "endDate", "Indica la data di fine.");
        if (input is { StartDate: { } start, EndDate: { } end })
        {
            errors.Require(end >= start, "endDate", "La data di fine non può precedere quella di inizio.");
            errors.Require(Trip.AllowsDates(start, end), "startDate", "Le date del viaggio devono essere tra il 1950 e il 2100.");
            errors.Require(end.DayNumber - start.DayNumber < Trip.MaxDays, "endDate", $"Un viaggio può durare al massimo {Trip.MaxDays} giorni.");
        }
        errors.Require(string.IsNullOrWhiteSpace(input.TimeZone) || TimeZoneInfo.TryFindSystemTimeZoneById(input.TimeZone.Trim(), out _),
            "timeZone", "Fuso orario non riconosciuto (usa il nome IANA, ad esempio Europe/Rome).");
        errors.Require(string.IsNullOrWhiteSpace(input.Currency) || CurrencyCode().IsMatch(input.Currency.Trim()),
            "currency", "La valuta deve essere un codice di tre lettere, ad esempio EUR.");
        return errors;
    }

    [GeneratedRegex("^[A-Za-z]{3}$")]
    private static partial Regex CurrencyCode();
}
