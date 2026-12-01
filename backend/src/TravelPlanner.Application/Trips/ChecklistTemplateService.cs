using Microsoft.EntityFrameworkCore;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Places;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Trips;

public record ChecklistTemplateItemInput(ChecklistKind? Kind, string? Text, string? Notes, bool? PerPerson, int? DueDaysBefore);

/// <summary>Lista modello nuova o modificata: le voci sostituiscono tutte quelle di prima.</summary>
public record ChecklistTemplateInput(string? Name, List<ChecklistTemplateItemInput>? Items);

public record ChecklistTemplateDto(Guid Id, string Name, List<ChecklistTemplateItem> Items, DateTimeOffset UpdatedAt);

/// <summary>
/// Liste modello personali. Si applicano a un viaggio dall'app, che aggiunge le voci con
/// <see cref="ChecklistService.CreateManyAsync"/> (anche offline): il server non deve sapere da quale modello vengono.
/// </summary>
public class ChecklistTemplateService(IAppDbContext db, TimeProvider clock)
{
    /// <summary>Scadenze relative ammesse: da un anno prima della partenza a 60 giorni dopo.</summary>
    public const int MaxDueDaysBefore = 365;
    public const int MinDueDaysBefore = -60;

    public async Task<List<ChecklistTemplateDto>> ListAsync(Guid ownerId, CancellationToken ct = default) =>
        (await db.ChecklistTemplates.AsNoTracking().Where(t => t.OwnerId == ownerId).OrderBy(t => t.Name).ToListAsync(ct)).Select(ToDto).ToList();

    public async Task<ServiceResult<ChecklistTemplateDto>> CreateAsync(Guid ownerId, ChecklistTemplateInput input, CancellationToken ct = default)
    {
        var (name, items, errors) = Validate(input);
        if (errors.Any)
            return ServiceResult<ChecklistTemplateDto>.Invalid(errors.ToDictionary());
        if (await db.ChecklistTemplates.CountAsync(t => t.OwnerId == ownerId, ct) >= ChecklistTemplate.MaxPerUser)
            return ServiceResult<ChecklistTemplateDto>.Invalid(new() { ["name"] = [$"Puoi avere al massimo {ChecklistTemplate.MaxPerUser} liste modello."] });
        if (await NameTakenAsync(ownerId, name, null, ct))
            return ServiceResult<ChecklistTemplateDto>.Conflict("Hai già una lista modello con questo nome.");

        var now = clock.GetUtcNow();
        var template = new ChecklistTemplate { OwnerId = ownerId, Name = name, Items = items, CreatedAt = now, UpdatedAt = now };
        db.ChecklistTemplates.Add(template);
        await db.SaveChangesAsync(ct);
        return ServiceResult<ChecklistTemplateDto>.Ok(ToDto(template));
    }

    public async Task<ServiceResult<ChecklistTemplateDto>> UpdateAsync(Guid ownerId, Guid id, ChecklistTemplateInput input, CancellationToken ct = default)
    {
        var (name, items, errors) = Validate(input);
        if (errors.Any)
            return ServiceResult<ChecklistTemplateDto>.Invalid(errors.ToDictionary());
        var template = await db.ChecklistTemplates.FirstOrDefaultAsync(t => t.OwnerId == ownerId && t.Id == id, ct);
        if (template is null)
            return ServiceResult<ChecklistTemplateDto>.NotFound();
        if (await NameTakenAsync(ownerId, name, id, ct))
            return ServiceResult<ChecklistTemplateDto>.Conflict("Hai già una lista modello con questo nome.");

        template.Name = name;
        template.Items = items;
        template.UpdatedAt = clock.GetUtcNow();
        await db.SaveChangesAsync(ct);
        return ServiceResult<ChecklistTemplateDto>.Ok(ToDto(template));
    }

    public async Task<bool> DeleteAsync(Guid ownerId, Guid id, CancellationToken ct = default) =>
        await db.ChecklistTemplates.Where(t => t.OwnerId == ownerId && t.Id == id).ExecuteDeleteAsync(ct) > 0;

    private static ChecklistTemplateDto ToDto(ChecklistTemplate t) => new(t.Id, t.Name, t.Items, t.UpdatedAt);

    private Task<bool> NameTakenAsync(Guid ownerId, string name, Guid? exceptId, CancellationToken ct)
    {
        var lowered = name.ToLower();
        return db.ChecklistTemplates.AnyAsync(t => t.OwnerId == ownerId && t.Name.ToLower() == lowered && t.Id != exceptId, ct);
    }

    /// <summary>Controlla nome e voci; le voci ripetute (stessa lista e stesso testo) restano una sola.</summary>
    private static (string Name, List<ChecklistTemplateItem> Items, ValidationErrors Errors) Validate(ChecklistTemplateInput input)
    {
        var errors = new ValidationErrors();
        var name = input.Name?.Trim() ?? "";
        errors.Require(name.Length is > 0 and <= ChecklistTemplate.MaxNameLength, "name", "Il nome è obbligatorio (massimo 80 caratteri).");
        var inputs = input.Items ?? [];
        errors.Require(inputs.Count > 0, "items", "Aggiungi almeno una voce al modello.");
        errors.Require(inputs.Count <= ChecklistTemplate.MaxItems, "items", $"Una lista modello può avere al massimo {ChecklistTemplate.MaxItems} voci.");
        if (errors.Any)
            return (name, [], errors);

        var items = new List<ChecklistTemplateItem>();
        var seen = new HashSet<(ChecklistKind, string)>();
        // Ogni errore una volta sola, anche se riguarda più voci.
        var failed = new HashSet<string>();
        void Fail(string message)
        {
            if (failed.Add(message))
                errors.Add("items", message);
        }
        foreach (var item in inputs)
        {
            var text = item.Text?.Trim();
            var notes = Text.Clean(item.Notes);
            if (item.Kind is not { } kind)
            {
                Fail("Scegli la lista: da fare o bagagli.");
                continue;
            }
            if (string.IsNullOrEmpty(text) || text.Length > ChecklistItem.MaxTextLength)
                Fail("Scrivi la voce (massimo 200 caratteri).");
            if (notes is { Length: > ChecklistItem.MaxNotesLength })
                Fail("Le note della voce possono avere al massimo 500 caratteri.");
            if (item.PerPerson == true && kind != ChecklistKind.Packing)
                Fail("Una voce per ognuno si usa solo nei bagagli.");
            if (item.DueDaysBefore is { } days && (kind != ChecklistKind.Todo || days is < MinDueDaysBefore or > MaxDueDaysBefore))
                Fail("La scadenza si indica solo per le cose da fare, da un anno prima della partenza a 60 giorni dopo.");
            if (errors.Any || !seen.Add((kind, text!.ToLowerInvariant())))
                continue;
            items.Add(new ChecklistTemplateItem(kind, text, notes, item.PerPerson == true, item.DueDaysBefore));
        }
        // Prima le cose da fare, poi i bagagli, ognuna nel suo ordine.
        return (name, [.. items.OrderBy(i => i.Kind)], errors);
    }
}
