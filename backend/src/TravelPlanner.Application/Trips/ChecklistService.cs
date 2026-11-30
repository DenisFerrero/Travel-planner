using Microsoft.EntityFrameworkCore;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Places;
using TravelPlanner.Domain.Notifications;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Trips;

/// <summary>Voce nuova o modificata. Kind assente in modifica = lista attuale.</summary>
public record ChecklistItemInput(
    Guid? Id,
    ChecklistKind? Kind,
    string? Text,
    string? Notes,
    Guid? AssigneeUserId,
    DateOnly? DueDate,
    bool? PerPerson,
    long? BaseVersion = null);

/// <summary>Nuovo ordine di tutte le voci di una lista.</summary>
public record ChecklistOrderInput(ChecklistKind? Kind, List<Guid>? ItemIds);

/// <summary>
/// Liste condivise del viaggio: da fare e bagagli. Chi può modificare il viaggio aggiunge, cambia, ordina ed elimina le
/// voci e le spunta tutte; chi è in sola lettura spunta le proprie voci "per ognuno" e quelle di cui è incaricato.
/// </summary>
public class ChecklistService(IAppDbContext db, TripService trips, TripMutator mutator)
{
    public Task<ServiceResult<TripDto>> CreateAsync(Guid userId, Guid tripId, ChecklistItemInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, async m =>
        {
            if (input.Id is { } id && await db.ChecklistItems.AsNoTracking().FirstOrDefaultAsync(i => i.Id == id, ct) is { } existing)
            {
                // Stessa voce inviata di nuovo (es. coda offline ripetuta): nessuna modifica.
                return existing.TripId == tripId ? ServiceResult<bool>.Ok(true) : ServiceResult<bool>.Conflict("Esiste già una voce con questo identificativo.");
            }
            if (await db.ChecklistItems.CountAsync(i => i.TripId == tripId, ct) >= ChecklistItem.MaxItemsPerTrip)
                return ServiceResult<bool>.Invalid(new() { ["text"] = [$"Le liste di un viaggio possono avere al massimo {ChecklistItem.MaxItemsPerTrip} voci."] });

            var item = new ChecklistItem { Id = input.Id ?? Guid.CreateVersion7(), TripId = tripId, Text = "", CreatedByUserId = userId, CreatedAt = m.Now };
            var errors = await ApplyAsync(tripId, item, input, isNew: true, ct);
            if (errors.Any)
                return ServiceResult<bool>.Invalid(errors.ToDictionary());
            db.ChecklistItems.Add(item);
            Record(m, item);
            if (item.AssigneeUserId is { } assignee)
                m.Notify(assignee, NotificationKind.ChecklistAssigned, item.Text);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    public Task<ServiceResult<TripDto>> UpdateAsync(Guid userId, Guid tripId, Guid itemId, ChecklistItemInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, async m =>
        {
            var item = await db.ChecklistItems.FirstOrDefaultAsync(i => i.Id == itemId && i.TripId == tripId, ct);
            if (item is null)
                return ServiceResult<bool>.NotFound();
            if (await mutator.ConflictAsync(m, input.BaseVersion, "checklist", itemId, "questa voce", ct) is { } conflict)
                return ServiceResult<bool>.Conflict(conflict);
            var assigneeBefore = item.AssigneeUserId;
            var errors = await ApplyAsync(tripId, item, input, isNew: false, ct);
            if (errors.Any)
                return ServiceResult<bool>.Invalid(errors.ToDictionary());
            Record(m, item);
            if (item.AssigneeUserId is { } assignee && assignee != assigneeBefore)
                m.Notify(assignee, NotificationKind.ChecklistAssigned, item.Text);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    public Task<ServiceResult<TripDto>> DeleteAsync(Guid userId, Guid tripId, Guid itemId, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, async m =>
        {
            var item = await db.ChecklistItems.FirstOrDefaultAsync(i => i.Id == itemId && i.TripId == tripId, ct);
            if (item is null)
                return ServiceResult<bool>.NotFound();
            db.ChecklistItems.Remove(item);
            m.Delete("checklist", itemId);
            var after = await db.ChecklistItems.Where(i => i.TripId == tripId && i.Kind == item.Kind && i.Id != itemId).OrderBy(i => i.SortOrder).ToListAsync(ct);
            Renumber(after);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    /// <summary>
    /// Spunta (o toglie la spunta di) <paramref name="forUserId"/>, che deve essere chi fa la richiesta: per una voce
    /// "per ognuno" vale solo per lui, per una del gruppo segna la voce come fatta.
    /// </summary>
    public Task<ServiceResult<TripDto>> SetDoneAsync(Guid userId, Guid tripId, Guid itemId, Guid forUserId, bool done, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Viewer, async m =>
        {
            var item = await db.ChecklistItems.FirstOrDefaultAsync(i => i.Id == itemId && i.TripId == tripId, ct);
            if (item is null)
                return ServiceResult<bool>.NotFound();
            if (forUserId != userId || !item.PerPerson && m.Role < TripRole.Editor && item.AssigneeUserId != userId)
                return ServiceResult<bool>.Forbidden();

            if (item.PerPerson)
            {
                // Lista nuova: EF riconosce la modifica di una colonna array solo se cambia il riferimento.
                item.CheckedBy = done ? [.. item.CheckedBy.Where(id => id != userId), userId] : [.. item.CheckedBy.Where(id => id != userId)];
            }
            else if (done)
            {
                item.DoneByUserId ??= userId;
                item.DoneAt ??= m.Now;
            }
            else
            {
                item.DoneByUserId = null;
                item.DoneAt = null;
            }
            Record(m, item);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    public Task<ServiceResult<TripDto>> ReorderAsync(Guid userId, Guid tripId, ChecklistOrderInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Editor, async m =>
        {
            var kind = input.Kind ?? ChecklistKind.Todo;
            var items = await db.ChecklistItems.Where(i => i.TripId == tripId && i.Kind == kind).ToListAsync(ct);
            var ids = input.ItemIds ?? [];
            if (ids.Count != items.Count || ids.Distinct().Count() != ids.Count || !items.All(i => ids.Contains(i.Id)))
                return ServiceResult<bool>.Invalid(new() { ["itemIds"] = ["L'ordine deve contenere una volta ciascuna voce della lista."] });
            var ordered = ids.Select(id => items.First(i => i.Id == id)).ToList();
            Renumber(ordered);
            foreach (var item in ordered)
                Record(m, item);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    private static void Renumber(List<ChecklistItem> ordered)
    {
        for (var i = 0; i < ordered.Count; i++)
            ordered[i].SortOrder = i;
    }

    private static void Record(TripMutation m, ChecklistItem i) => m.Upsert("checklist", i.Id, new
    {
        i.Kind,
        i.Text,
        i.Notes,
        i.AssigneeUserId,
        i.DueDate,
        i.PerPerson,
        i.SortOrder,
        i.DoneByUserId,
        i.CheckedBy,
    });

    private async Task<ValidationErrors> ApplyAsync(Guid tripId, ChecklistItem item, ChecklistItemInput input, bool isNew, CancellationToken ct)
    {
        var errors = new ValidationErrors();
        var trip = await db.Trips.AsNoTracking().FirstAsync(t => t.Id == tripId, ct);
        var members = await db.TripMembers.Where(x => x.TripId == tripId).Select(x => x.UserId).ToListAsync(ct);

        var kind = input.Kind ?? (isNew ? null : item.Kind);
        errors.Require(kind is not null, "kind", "Scegli la lista: da fare o bagagli.");
        var text = input.Text?.Trim();
        errors.Require(!string.IsNullOrEmpty(text) && text.Length <= ChecklistItem.MaxTextLength, "text", "Scrivi la voce (massimo 200 caratteri).");
        errors.Require(input.Notes is not { Length: > ChecklistItem.MaxNotesLength }, "notes", "Le note della voce possono avere al massimo 500 caratteri.");
        // Chi non partecipa più resta valido solo se era già incaricato.
        errors.Require(input.AssigneeUserId is not { } assignee || members.Contains(assignee) || assignee == item.AssigneeUserId, "assigneeUserId",
            "La persona incaricata deve partecipare al viaggio.");
        errors.Require(input.DueDate is null || kind == ChecklistKind.Todo, "dueDate", "La scadenza si indica solo per le cose da fare.");
        errors.Require(input.DueDate is null || input.DueDate >= trip.StartDate.AddDays(-365) && input.DueDate <= trip.EndDate.AddDays(60), "dueDate",
            "La data è troppo lontana da quelle del viaggio.");
        errors.Require(input.PerPerson != true || kind == ChecklistKind.Packing, "perPerson", "Una voce per ognuno si usa solo nei bagagli.");
        if (errors.Any)
            return errors;

        if (isNew || item.Kind != kind)
        {
            item.SortOrder = await db.ChecklistItems.Where(i => i.TripId == tripId && i.Kind == kind && i.Id != item.Id).CountAsync(ct);
            if (!isNew)
            {
                var left = await db.ChecklistItems.Where(i => i.TripId == tripId && i.Kind == item.Kind && i.Id != item.Id).OrderBy(i => i.SortOrder).ToListAsync(ct);
                Renumber(left);
            }
        }
        var perPerson = input.PerPerson == true;
        if (perPerson != item.PerPerson)
        {
            // Cambia il modo di spuntare: si riparte da zero.
            item.DoneByUserId = null;
            item.DoneAt = null;
            item.CheckedBy = [];
        }

        item.Kind = kind!.Value;
        item.Text = text!;
        item.Notes = Text.Clean(input.Notes);
        item.AssigneeUserId = input.AssigneeUserId;
        item.DueDate = input.DueDate;
        item.PerPerson = perPerson;
        return errors;
    }
}
