using Microsoft.EntityFrameworkCore;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Places;
using TravelPlanner.Domain.Notifications;
using TravelPlanner.Domain.Places;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Trips;

/// <summary>
/// Nuova proposta (con <see cref="Options"/>) o modifica di domanda, giornata, scadenza e tipo di voto (le opzioni si
/// cambiano a parte).
/// </summary>
public record ProposalInput(
    Guid? Id,
    string? Question,
    Guid? DayId,
    DateOnly? Deadline,
    bool? MultipleChoice,
    List<ProposalOptionInput>? Options = null,
    long? BaseVersion = null);

/// <summary>
/// Opzione: testo libero, un luogo salvato di chi la propone (<see cref="PlaceId"/>, se ne copiano i dati) oppure un
/// luogo con nome e coordinate (es. dalla ricerca).
/// </summary>
public record ProposalOptionInput(
    Guid? Id,
    string? Text,
    Guid? PlaceId = null,
    double? Latitude = null,
    double? Longitude = null,
    string? Address = null,
    PlaceCategory? Category = null,
    string? Note = null);

/// <summary>Opzioni votate da chi fa la richiesta (vuoto = nessun voto).</summary>
public record ProposalVoteInput(List<Guid>? OptionIds);

public record ProposalCloseInput(Guid? OptionId);

/// <summary>Giornata della tappa: assente = quella della proposta.</summary>
public record ProposalStopInput(Guid? DayId);

/// <summary>
/// Proposte da votare. Ogni partecipante, anche in sola lettura, propone, aggiunge opzioni e vota: non cambia il
/// programma. Chi ha creato la proposta, o chi può modificare il viaggio, la modifica, la chiude e la elimina; solo chi
/// può modificare il viaggio trasforma l'opzione scelta in una tappa.
/// </summary>
public class ProposalService(IAppDbContext db, TripService trips, TripPlanService plan, TripMutator mutator)
{
    public Task<ServiceResult<TripDto>> CreateAsync(Guid userId, Guid tripId, ProposalInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Viewer, async m =>
        {
            if (input.Id is { } id && await db.Proposals.AsNoTracking().FirstOrDefaultAsync(p => p.Id == id, ct) is { } existing)
            {
                // Stessa proposta inviata di nuovo (es. coda offline ripetuta): nessuna modifica.
                return existing.TripId == tripId ? ServiceResult<bool>.Ok(true) : ServiceResult<bool>.Conflict("Esiste già una proposta con questo identificativo.");
            }
            if (await db.Proposals.CountAsync(p => p.TripId == tripId, ct) >= Proposal.MaxPerTrip)
                return ServiceResult<bool>.Invalid(new() { ["question"] = [$"Un viaggio può avere al massimo {Proposal.MaxPerTrip} proposte."] });

            var proposal = new Proposal { Id = input.Id ?? Guid.CreateVersion7(), TripId = tripId, Question = "", CreatedByUserId = userId, CreatedAt = m.Now };
            var errors = await ApplyAsync(tripId, proposal, input, ct);
            var options = input.Options ?? [];
            var optionIds = options.Select(o => o.Id).OfType<Guid>().ToList();
            if (optionIds.Distinct().Count() != optionIds.Count)
                return ServiceResult<bool>.Conflict("Esiste già un elemento con questo identificativo.");
            errors.Require(options.Count >= 2, "options", "Una proposta ha almeno due opzioni.");
            errors.Require(options.Count <= Proposal.MaxOptions, "options", $"Una proposta può avere al massimo {Proposal.MaxOptions} opzioni.");
            foreach (var (option, i) in options.Take(Proposal.MaxOptions).Select((o, i) => (o, i)))
            {
                if (await OptionAsync(userId, option, i, errors, ct) is { } created)
                    proposal.Options.Add(created);
            }
            if (errors.Any)
                return ServiceResult<bool>.Invalid(errors.ToDictionary());

            db.Proposals.Add(proposal);
            m.Create("proposal", proposal.Id);
            await NotifyOthersAsync(m, NotificationKind.ProposalAdded, proposal.Question, null, ct);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    public Task<ServiceResult<TripDto>> UpdateAsync(Guid userId, Guid tripId, Guid proposalId, ProposalInput input, CancellationToken ct = default) =>
        WithProposalAsync(userId, tripId, proposalId, TripRole.Viewer, async (m, proposal) =>
        {
            if (!CanManage(m, proposal))
                return ServiceResult<bool>.Forbidden();
            if (!proposal.IsOpen)
                return ServiceResult<bool>.Conflict("La proposta è chiusa.");
            if (await mutator.ConflictAsync(m, input.BaseVersion, "proposal", proposalId, "questa proposta", ct) is { } conflict)
                return ServiceResult<bool>.Conflict(conflict);
            var errors = await ApplyAsync(tripId, proposal, input, ct);
            if (errors.Any)
                return ServiceResult<bool>.Invalid(errors.ToDictionary());
            if (!proposal.MultipleChoice)
            {
                // Da voto multiplo a singolo: chi aveva votato più opzioni tiene solo la prima.
                var seen = new HashSet<Guid>();
                foreach (var option in proposal.Options.OrderBy(o => o.SortOrder))
                {
                    var kept = option.Votes.Where(seen.Add).ToList();
                    if (kept.Count != option.Votes.Count)
                        option.Votes = kept;
                }
            }
            Record(m, proposal);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    public Task<ServiceResult<TripDto>> DeleteAsync(Guid userId, Guid tripId, Guid proposalId, CancellationToken ct = default) =>
        WithProposalAsync(userId, tripId, proposalId, TripRole.Viewer, (m, proposal) =>
        {
            if (!CanManage(m, proposal))
                return Task.FromResult(ServiceResult<bool>.Forbidden());
            db.Proposals.Remove(proposal);
            m.Delete("proposal", proposalId);
            return Task.FromResult(ServiceResult<bool>.Ok(true));
        }, ct);

    public Task<ServiceResult<TripDto>> AddOptionAsync(Guid userId, Guid tripId, Guid proposalId, ProposalOptionInput input, CancellationToken ct = default) =>
        WithProposalAsync(userId, tripId, proposalId, TripRole.Viewer, async (m, proposal) =>
        {
            if (input.Id is { } id && proposal.Options.Any(o => o.Id == id))
                return ServiceResult<bool>.Ok(true);
            if (!proposal.IsOpen)
                return ServiceResult<bool>.Conflict("La proposta è chiusa.");
            var errors = new ValidationErrors();
            errors.Require(proposal.Options.Count < Proposal.MaxOptions, "options", $"Una proposta può avere al massimo {Proposal.MaxOptions} opzioni.");
            var option = await OptionAsync(userId, input, proposal.Options.Count, errors, ct);
            if (errors.Any)
                return ServiceResult<bool>.Invalid(errors.ToDictionary());
            option!.ProposalId = proposal.Id;
            db.ProposalOptions.Add(option);
            proposal.Options.Add(option);
            Record(m, proposal);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    /// <summary>Toglie un'opzione: chi l'ha aggiunta, chi ha creato la proposta o chi può modificare il viaggio.</summary>
    public Task<ServiceResult<TripDto>> DeleteOptionAsync(Guid userId, Guid tripId, Guid proposalId, Guid optionId, CancellationToken ct = default) =>
        WithProposalAsync(userId, tripId, proposalId, TripRole.Viewer, (m, proposal) =>
        {
            var option = proposal.Options.FirstOrDefault(o => o.Id == optionId);
            if (option is null)
                return Task.FromResult(ServiceResult<bool>.NotFound());
            if (option.CreatedByUserId != userId && !CanManage(m, proposal))
                return Task.FromResult(ServiceResult<bool>.Forbidden());
            if (!proposal.IsOpen)
                return Task.FromResult(ServiceResult<bool>.Conflict("La proposta è chiusa."));
            if (proposal.Options.Count <= 2)
                return Task.FromResult(ServiceResult<bool>.Invalid(new() { ["options"] = ["Una proposta deve conservare almeno due opzioni."] }));
            db.ProposalOptions.Remove(option);
            proposal.Options.Remove(option);
            Renumber(proposal);
            Record(m, proposal);
            return Task.FromResult(ServiceResult<bool>.Ok(true));
        }, ct);

    /// <summary>Voti di <paramref name="forUserId"/>, che deve essere chi fa la richiesta: sostituiscono quelli di prima.</summary>
    public Task<ServiceResult<TripDto>> VoteAsync(Guid userId, Guid tripId, Guid proposalId, Guid forUserId, ProposalVoteInput input, CancellationToken ct = default) =>
        WithProposalAsync(userId, tripId, proposalId, TripRole.Viewer, (m, proposal) =>
        {
            if (forUserId != userId)
                return Task.FromResult(ServiceResult<bool>.Forbidden());
            if (!proposal.IsOpen)
                return Task.FromResult(ServiceResult<bool>.Conflict("La proposta è chiusa."));
            var chosen = (input.OptionIds ?? []).Distinct().ToList();
            var errors = new ValidationErrors();
            errors.Require(chosen.All(id => proposal.Options.Any(o => o.Id == id)), "optionIds", "Le opzioni votate non fanno parte della proposta.");
            errors.Require(proposal.MultipleChoice || chosen.Count <= 1, "optionIds", "Scegli una sola opzione.");
            if (errors.Any)
                return Task.FromResult(ServiceResult<bool>.Invalid(errors.ToDictionary()));

            foreach (var option in proposal.Options)
            {
                var voted = chosen.Contains(option.Id);
                if (voted == option.Votes.Contains(userId))
                    continue;
                // Lista nuova: EF riconosce la modifica di una colonna array solo se cambia il riferimento.
                option.Votes = voted ? [.. option.Votes, userId] : [.. option.Votes.Where(v => v != userId)];
            }
            Record(m, proposal);
            m.Upsert(TripMutation.Vote, proposal.Id);
            return Task.FromResult(ServiceResult<bool>.Ok(true));
        }, ct);

    public Task<ServiceResult<TripDto>> CloseAsync(Guid userId, Guid tripId, Guid proposalId, ProposalCloseInput input, CancellationToken ct = default) =>
        WithProposalAsync(userId, tripId, proposalId, TripRole.Viewer, async (m, proposal) =>
        {
            if (!CanManage(m, proposal))
                return ServiceResult<bool>.Forbidden();
            if (!proposal.IsOpen)
                return ServiceResult<bool>.Conflict("La proposta è chiusa.");
            var winner = proposal.Options.FirstOrDefault(o => o.Id == input.OptionId);
            if (winner is null)
                return ServiceResult<bool>.Invalid(new() { ["optionId"] = ["Scegli l’opzione con cui chiudere la proposta."] });
            proposal.ClosedAt = m.Now;
            proposal.ClosedByUserId = userId;
            proposal.WinnerOptionId = winner.Id;
            Record(m, proposal);
            await NotifyOthersAsync(m, NotificationKind.ProposalClosed, proposal.Question, winner.Text, ct);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    /// <summary>Riapre una proposta chiusa: i voti restano, la tappa eventualmente creata resta nel programma.</summary>
    public Task<ServiceResult<TripDto>> ReopenAsync(Guid userId, Guid tripId, Guid proposalId, CancellationToken ct = default) =>
        WithProposalAsync(userId, tripId, proposalId, TripRole.Viewer, (m, proposal) =>
        {
            if (!CanManage(m, proposal))
                return Task.FromResult(ServiceResult<bool>.Forbidden());
            if (proposal.IsOpen)
                return Task.FromResult(ServiceResult<bool>.Ok(true));
            proposal.ClosedAt = null;
            proposal.ClosedByUserId = null;
            proposal.WinnerOptionId = null;
            proposal.StopId = null;
            Record(m, proposal);
            return Task.FromResult(ServiceResult<bool>.Ok(true));
        }, ct);

    /// <summary>L'opzione scelta, se è un luogo, diventa l'ultima tappa della giornata.</summary>
    public Task<ServiceResult<TripDto>> AddStopAsync(Guid userId, Guid tripId, Guid proposalId, ProposalStopInput input, CancellationToken ct = default) =>
        WithProposalAsync(userId, tripId, proposalId, TripRole.Editor, async (m, proposal) =>
        {
            if (proposal.IsOpen)
                return ServiceResult<bool>.Conflict("La proposta non è ancora chiusa.");
            if (proposal.StopId is not null)
                return ServiceResult<bool>.Conflict("La tappa è già stata aggiunta.");
            var winner = proposal.Options.First(o => o.Id == proposal.WinnerOptionId);
            if (!winner.IsPlace)
                return ServiceResult<bool>.Invalid(new() { ["optionId"] = ["L’opzione scelta non è un luogo: aggiungi la tappa a mano."] });
            if ((input.DayId ?? proposal.DayId) is not { } dayId)
                return ServiceResult<bool>.Invalid(new() { ["dayId"] = ["Scegli la giornata in cui aggiungere la tappa."] });

            var (stop, result) = await plan.AddStopAsync(m, dayId,
                new StopCreateInput(null, winner.Text, winner.Latitude, winner.Longitude, winner.Address, winner.Category, null, null, winner.Note, null), ct);
            if (stop is null)
                return result;
            proposal.StopId = stop.Id;
            proposal.DayId = dayId;
            Record(m, proposal);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    private Task<ServiceResult<TripDto>> WithProposalAsync(Guid userId, Guid tripId, Guid proposalId, TripRole role,
        Func<TripMutation, Proposal, Task<ServiceResult<bool>>> action, CancellationToken ct) =>
        trips.MutateAndLoadAsync(userId, tripId, role, async m =>
        {
            var proposal = await db.Proposals.Include(p => p.Options).FirstOrDefaultAsync(p => p.Id == proposalId && p.TripId == tripId, ct);
            return proposal is null ? ServiceResult<bool>.NotFound() : await action(m, proposal);
        }, ct);

    private static bool CanManage(TripMutation m, Proposal proposal) => m.Role >= TripRole.Editor || proposal.CreatedByUserId == m.UserId;

    private static void Renumber(Proposal proposal)
    {
        foreach (var (option, i) in proposal.Options.OrderBy(o => o.SortOrder).Select((o, i) => (o, i)))
            option.SortOrder = i;
    }

    private async Task NotifyOthersAsync(TripMutation m, NotificationKind kind, string subject, string? detail, CancellationToken ct)
    {
        var members = await db.TripMembers.Where(x => x.TripId == m.TripId).Select(x => x.UserId).ToListAsync(ct);
        foreach (var member in members)
            m.Notify(member, kind, subject, detail: detail);
    }

    private static void Record(TripMutation m, Proposal p) => m.Upsert("proposal", p.Id);

    private async Task<ValidationErrors> ApplyAsync(Guid tripId, Proposal proposal, ProposalInput input, CancellationToken ct)
    {
        var errors = new ValidationErrors();
        var trip = await db.Trips.AsNoTracking().FirstAsync(t => t.Id == tripId, ct);
        var question = input.Question?.Trim();
        errors.Require(!string.IsNullOrEmpty(question) && question.Length <= Proposal.MaxQuestionLength, "question",
            "Scrivi la domanda della proposta (massimo 200 caratteri).");
        errors.Require(input.DayId is not { } dayId || await db.TripDays.AnyAsync(d => d.Id == dayId && d.TripId == tripId, ct), "dayId",
            "La giornata non appartiene al viaggio.");
        errors.Require(input.Deadline is null || input.Deadline >= trip.StartDate.AddDays(-365) && input.Deadline <= trip.EndDate.AddDays(60), "deadline",
            "La data è troppo lontana da quelle del viaggio.");
        if (errors.Any)
            return errors;
        proposal.Question = question!;
        proposal.DayId = input.DayId;
        proposal.Deadline = input.Deadline;
        proposal.MultipleChoice = input.MultipleChoice == true;
        return errors;
    }

    /// <summary>Opzione validata (null se non valida: gli errori finiscono in <paramref name="errors"/>).</summary>
    private async Task<ProposalOption?> OptionAsync(Guid userId, ProposalOptionInput input, int position, ValidationErrors errors, CancellationToken ct)
    {
        var option = new ProposalOption { Id = input.Id ?? Guid.CreateVersion7(), Text = "", SortOrder = position, CreatedByUserId = userId };
        if (input.PlaceId is { } placeId)
        {
            // Solo i luoghi salvati da chi propone: i dati copiati diventano visibili a tutto il viaggio.
            var place = await db.Places.AsNoTracking().FirstOrDefaultAsync(p => p.Id == placeId && p.OwnerId == userId, ct);
            if (place is null)
            {
                errors.Add("options", "Luogo non trovato tra i tuoi luoghi salvati.");
                return null;
            }
            option.Text = Text.Truncate(place.Name, ProposalOption.MaxTextLength);
            option.Latitude = place.Location.Y;
            option.Longitude = place.Location.X;
            option.Address = place.Address;
            option.Category = place.Category;
        }
        else
        {
            var text = input.Text?.Trim();
            if (string.IsNullOrEmpty(text) || text.Length > ProposalOption.MaxTextLength)
            {
                errors.Add("options", "Scrivi l’opzione (massimo 200 caratteri).");
                return null;
            }
            if ((input.Latitude is null) != (input.Longitude is null))
            {
                errors.Add("options", "Indica sia la latitudine sia la longitudine del luogo.");
                return null;
            }
            if (input.Latitude is { } lat && lat is < -90 or > 90 || input.Longitude is { } lon && lon is < -180 or > 180)
            {
                errors.Add("options", "Coordinate non valide.");
                return null;
            }
            if (input.Address is { Length: > 300 })
            {
                errors.Add("options", "L’indirizzo può avere al massimo 300 caratteri.");
                return null;
            }
            option.Text = text;
            option.Latitude = input.Latitude;
            option.Longitude = input.Longitude;
            option.Address = input.Latitude is null ? null : Text.Clean(input.Address);
            option.Category = input.Latitude is null ? null : input.Category ?? PlaceCategory.Other;
        }
        if (input.Note is { Length: > ProposalOption.MaxNoteLength })
        {
            errors.Add("options", "La nota dell’opzione può avere al massimo 500 caratteri.");
            return null;
        }
        option.Note = Text.Clean(input.Note);
        return option;
    }
}
