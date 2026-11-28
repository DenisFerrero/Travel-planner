using System.Text.RegularExpressions;
using Microsoft.EntityFrameworkCore;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Domain.Places;

namespace TravelPlanner.Application.Places;

/// <summary>Collezioni di luoghi (es. "Da vedere a Lisbona") e tag dell'utente.</summary>
public partial class CollectionService(IAppDbContext db, TimeProvider clock)
{
    public async Task<List<CollectionDto>> ListAsync(Guid ownerId, CancellationToken ct = default) =>
        await db.Collections
            .Where(c => c.OwnerId == ownerId)
            .OrderBy(c => c.Name)
            .Select(c => new CollectionDto(c.Id, c.Name, c.Description, c.Color, c.Places.Count, c.CreatedAt))
            .ToListAsync(ct);

    public async Task<ServiceResult<CollectionDto>> CreateAsync(Guid ownerId, CollectionInput input, CancellationToken ct = default)
    {
        var errors = Validate(input);
        if (errors.Any)
            return ServiceResult<CollectionDto>.Invalid(errors.ToDictionary());

        var name = input.Name!.Trim();
        if (await NameTakenAsync(ownerId, name, null, ct))
            return ServiceResult<CollectionDto>.Conflict("Hai già una collezione con questo nome.");

        var collection = new Collection
        {
            OwnerId = ownerId,
            Name = name,
            Description = Text.Clean(input.Description),
            Color = input.Color?.ToUpperInvariant() ?? "#2F7F8A",
            CreatedAt = clock.GetUtcNow(),
        };
        db.Collections.Add(collection);
        await db.SaveChangesAsync(ct);
        return ServiceResult<CollectionDto>.Ok(new(collection.Id, collection.Name, collection.Description, collection.Color, 0, collection.CreatedAt));
    }

    public async Task<ServiceResult<CollectionDto>> UpdateAsync(Guid ownerId, Guid id, CollectionInput input, CancellationToken ct = default)
    {
        var errors = Validate(input);
        if (errors.Any)
            return ServiceResult<CollectionDto>.Invalid(errors.ToDictionary());

        var collection = await db.Collections.FirstOrDefaultAsync(c => c.OwnerId == ownerId && c.Id == id, ct);
        if (collection is null)
            return ServiceResult<CollectionDto>.NotFound();

        var name = input.Name!.Trim();
        if (await NameTakenAsync(ownerId, name, id, ct))
            return ServiceResult<CollectionDto>.Conflict("Hai già una collezione con questo nome.");

        collection.Name = name;
        collection.Description = Text.Clean(input.Description);
        if (input.Color is not null)
            collection.Color = input.Color.ToUpperInvariant();
        await db.SaveChangesAsync(ct);

        var count = await db.Places.CountAsync(p => p.Collections.Any(c => c.Id == id), ct);
        return ServiceResult<CollectionDto>.Ok(new(collection.Id, collection.Name, collection.Description, collection.Color, count, collection.CreatedAt));
    }

    /// <summary>Elimina la collezione; i luoghi restano salvati.</summary>
    public async Task<bool> DeleteAsync(Guid ownerId, Guid id, CancellationToken ct = default) =>
        await db.Collections.Where(c => c.OwnerId == ownerId && c.Id == id).ExecuteDeleteAsync(ct) > 0;

    public async Task<bool> AddPlaceAsync(Guid ownerId, Guid collectionId, Guid placeId, CancellationToken ct = default)
    {
        var collection = await db.Collections.Include(c => c.Places.Where(p => p.Id == placeId))
            .FirstOrDefaultAsync(c => c.OwnerId == ownerId && c.Id == collectionId, ct);
        var place = await db.Places.FirstOrDefaultAsync(p => p.OwnerId == ownerId && p.Id == placeId, ct);
        if (collection is null || place is null)
            return false;

        if (collection.Places.Count == 0)
        {
            collection.Places.Add(place);
            await db.SaveChangesAsync(ct);
        }
        return true;
    }

    public async Task<bool> RemovePlaceAsync(Guid ownerId, Guid collectionId, Guid placeId, CancellationToken ct = default)
    {
        var collection = await db.Collections.Include(c => c.Places.Where(p => p.Id == placeId))
            .FirstOrDefaultAsync(c => c.OwnerId == ownerId && c.Id == collectionId, ct);
        if (collection is null)
            return false;

        collection.Places.Clear();
        await db.SaveChangesAsync(ct);
        return true;
    }

    public async Task<List<TagDto>> ListTagsAsync(Guid ownerId, CancellationToken ct = default) =>
        await db.Tags
            .Where(t => t.OwnerId == ownerId)
            .OrderBy(t => t.Name)
            .Select(t => new TagDto(t.Id, t.Name, t.Places.Count))
            .ToListAsync(ct);

    /// <summary>Elimina il tag e lo toglie da tutti i luoghi.</summary>
    public async Task<bool> DeleteTagAsync(Guid ownerId, Guid id, CancellationToken ct = default) =>
        await db.Tags.Where(t => t.OwnerId == ownerId && t.Id == id).ExecuteDeleteAsync(ct) > 0;

    private Task<bool> NameTakenAsync(Guid ownerId, string name, Guid? exceptId, CancellationToken ct)
    {
        var lowered = name.ToLower();
        return db.Collections.AnyAsync(c => c.OwnerId == ownerId && c.Name.ToLower() == lowered && c.Id != exceptId, ct);
    }

    private static ValidationErrors Validate(CollectionInput input)
    {
        var errors = new ValidationErrors();
        var name = input.Name?.Trim();
        errors.Require(!string.IsNullOrEmpty(name) && name.Length <= 100, "name", "Il nome è obbligatorio (massimo 100 caratteri).");
        errors.Require(input.Description is not { Length: > 1000 }, "description", "La descrizione può avere al massimo 1000 caratteri.");
        errors.Require(input.Color is null || HexColor().IsMatch(input.Color), "color", "Il colore deve essere nel formato #RRGGBB.");
        return errors;
    }

    [GeneratedRegex("^#[0-9A-Fa-f]{6}$")]
    private static partial Regex HexColor();
}
