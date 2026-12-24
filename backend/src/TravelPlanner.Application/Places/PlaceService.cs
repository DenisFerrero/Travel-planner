using Microsoft.EntityFrameworkCore;
using NetTopologySuite.Geometries;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Places;

namespace TravelPlanner.Application.Places;

/// <summary>Punti di interesse dell'utente. Ogni operazione è limitata ai luoghi di cui l'utente è proprietario.</summary>
public class PlaceService(IAppDbContext db, TimeProvider clock, EditContext edit)
{
    public const int DefaultLimit = 200;
    public const int MaxLimit = 1000;
    public const int MaxTags = 20;

    private static readonly GeometryFactory Geometry = new(new PrecisionModel(), 4326);

    public async Task<ServiceResult<List<PlaceDto>>> ListAsync(Guid ownerId, PlaceQuery query, CancellationToken ct = default)
    {
        var errors = ValidateQuery(query);
        if (errors.Any)
            return ServiceResult<List<PlaceDto>>.Invalid(errors.ToDictionary());

        var places = db.Places.Where(p => p.OwnerId == ownerId);

        if (!string.IsNullOrWhiteSpace(query.Search))
        {
            var term = query.Search.Trim().ToLower();
            places = places.Where(p => p.Name.ToLower().Contains(term) || (p.Address != null && p.Address.ToLower().Contains(term)));
        }
        if (query.Category is { } category)
            places = places.Where(p => p.Category == category);
        if (TagNames.Normalize(query.Tag) is { } tag)
            places = places.Where(p => p.Tags.Any(t => t.Name == tag));
        if (query.CollectionId is { } collectionId)
            places = places.Where(p => p.Collections.Any(c => c.Id == collectionId));
        if (query is { MinLon: { } minLon, MinLat: { } minLat, MaxLon: { } maxLon, MaxLat: { } maxLat })
        {
            var box = Geometry.ToGeometry(new Envelope(minLon, maxLon, minLat, maxLat));
            places = places.Where(p => p.Location.Intersects(box));
        }

        Point? near = query is { NearLat: { } lat, NearLon: { } lon } ? Geometry.CreatePoint(new Coordinate(lon, lat)) : null;
        if (near is not null)
        {
            if (query.RadiusKm is { } radiusKm)
                places = places.Where(p => p.Location.IsWithinDistance(near, radiusKm * 1000));
            places = places.OrderBy(p => p.Location.Distance(near));
        }
        else
        {
            places = places.OrderBy(p => p.Name);
        }

        var limit = Math.Clamp(query.Limit ?? DefaultLimit, 1, MaxLimit);
        var result = await places
            .Include(p => p.Tags)
            .Include(p => p.Collections)
            .Take(limit)
            .ToListAsync(ct);

        return ServiceResult<List<PlaceDto>>.Ok(result.Select(p => ToDto(p, near)).ToList());
    }

    /// <summary>Tutti i luoghi della persona, senza limite (esportazione dei dati).</summary>
    public async Task<List<PlaceDto>> AllAsync(Guid ownerId, CancellationToken ct = default) =>
        (await db.Places.AsNoTracking().Where(p => p.OwnerId == ownerId).OrderBy(p => p.Name)
            .Include(p => p.Tags).Include(p => p.Collections).ToListAsync(ct)).Select(p => ToDto(p)).ToList();

    public async Task<PlaceDto?> GetAsync(Guid ownerId, Guid id, CancellationToken ct = default) =>
        await LoadAsync(ownerId, id, ct) is { } place ? ToDto(place) : null;

    public async Task<ServiceResult<PlaceDto>> CreateAsync(Guid ownerId, PlaceInput input, CancellationToken ct = default)
    {
        var errors = Validate(input);
        if (errors.Any)
            return ServiceResult<PlaceDto>.Invalid(errors.ToDictionary());

        // Richiesta ripetuta dopo una risposta persa: il luogo c'è già, con l'identificativo della richiesta.
        if (edit.RequestKey is { } key && await db.Places.AsNoTracking().Where(p => p.Id == key).Select(p => (Guid?)p.OwnerId).FirstOrDefaultAsync(ct) is { } owner)
            return owner == ownerId && await GetAsync(ownerId, key, ct) is { } created
                ? ServiceResult<PlaceDto>.Ok(created)
                : ServiceResult<PlaceDto>.Conflict("Esiste già un elemento con questo identificativo.");

        var now = clock.GetUtcNow();
        var place = new Place
        {
            Id = edit.RequestKey ?? Guid.CreateVersion7(),
            OwnerId = ownerId,
            Name = input.Name!.Trim(),
            Location = Geometry.CreatePoint(new Coordinate(input.Longitude!.Value, input.Latitude!.Value)),
            CreatedAt = now,
        };
        var applied = await ApplyAsync(ownerId, place, input, now, ct);
        if (applied is not null)
            return ServiceResult<PlaceDto>.Invalid(applied);

        db.Places.Add(place);
        await db.SaveChangesAsync(ct);
        return ServiceResult<PlaceDto>.Ok(ToDto(place));
    }

    public async Task<ServiceResult<PlaceDto>> UpdateAsync(Guid ownerId, Guid id, PlaceInput input, CancellationToken ct = default)
    {
        var errors = Validate(input);
        if (errors.Any)
            return ServiceResult<PlaceDto>.Invalid(errors.ToDictionary());

        var place = await LoadAsync(ownerId, id, ct);
        if (place is null)
            return ServiceResult<PlaceDto>.NotFound();

        place.Name = input.Name!.Trim();
        place.Location = Geometry.CreatePoint(new Coordinate(input.Longitude!.Value, input.Latitude!.Value));
        var applied = await ApplyAsync(ownerId, place, input, clock.GetUtcNow(), ct);
        if (applied is not null)
            return ServiceResult<PlaceDto>.Invalid(applied);

        await db.SaveChangesAsync(ct);
        return ServiceResult<PlaceDto>.Ok(ToDto(place));
    }

    public async Task<bool> DeleteAsync(Guid ownerId, Guid id, CancellationToken ct = default) =>
        await db.Places.Where(p => p.OwnerId == ownerId && p.Id == id).ExecuteDeleteAsync(ct) > 0;

    private Task<Place?> LoadAsync(Guid ownerId, Guid id, CancellationToken ct) =>
        db.Places
            .Include(p => p.Tags)
            .Include(p => p.Collections)
            .FirstOrDefaultAsync(p => p.OwnerId == ownerId && p.Id == id, ct);

    /// <summary>Copia i campi facoltativi e risolve tag e collezioni. Restituisce errori se una collezione non è dell'utente.</summary>
    private async Task<Dictionary<string, string[]>?> ApplyAsync(Guid ownerId, Place place, PlaceInput input, DateTimeOffset now, CancellationToken ct)
    {
        place.Address = Text.Clean(input.Address);
        place.Category = input.Category ?? PlaceCategory.Other;
        place.OsmRef = Text.Clean(input.OsmRef);
        place.OpeningHours = Text.Clean(input.OpeningHours);
        place.Website = Text.Clean(input.Website);
        place.Phone = Text.Clean(input.Phone);
        place.Notes = Text.Clean(input.Notes);
        place.DefaultVisitMinutes = input.DefaultVisitMinutes;
        place.UpdatedAt = now;

        var tagNames = (input.Tags ?? []).Select(TagNames.Normalize).OfType<string>().Distinct().ToList();
        var existingTags = await db.Tags.Where(t => t.OwnerId == ownerId && tagNames.Contains(t.Name)).ToListAsync(ct);
        place.Tags = tagNames
            .Select(name => existingTags.FirstOrDefault(t => t.Name == name) ?? new Tag { OwnerId = ownerId, Name = name })
            .ToList();

        var collectionIds = (input.CollectionIds ?? []).Distinct().ToList();
        var collections = await db.Collections.Where(c => c.OwnerId == ownerId && collectionIds.Contains(c.Id)).ToListAsync(ct);
        if (collections.Count != collectionIds.Count)
            return new() { ["collectionIds"] = ["Una o più collezioni non esistono."] };
        place.Collections = collections;

        return null;
    }

    private static ValidationErrors Validate(PlaceInput input)
    {
        var errors = new ValidationErrors();
        var name = input.Name?.Trim();
        errors.Require(!string.IsNullOrEmpty(name) && name.Length <= 200, "name", "Il nome è obbligatorio (massimo 200 caratteri).");
        errors.Require(input.Latitude is >= -90 and <= 90, "latitude", "La latitudine deve essere compresa tra -90 e 90.");
        errors.Require(input.Longitude is >= -180 and <= 180, "longitude", "La longitudine deve essere compresa tra -180 e 180.");
        errors.Require(input.Address is not { Length: > 300 }, "address", "L'indirizzo può avere al massimo 300 caratteri.");
        errors.Require(input.OsmRef is not { Length: > 50 }, "osmRef", "Riferimento OpenStreetMap non valido.");
        errors.Require(input.OpeningHours is not { Length: > 255 }, "openingHours", "Gli orari possono avere al massimo 255 caratteri.");
        errors.Require(input.Website is null || Uri.TryCreate(input.Website.Trim(), UriKind.Absolute, out var uri) && uri.Scheme is "http" or "https" && input.Website.Length <= 500,
            "website", "Il sito deve essere un indirizzo web completo, ad esempio https://esempio.it.");
        errors.Require(input.Phone is not { Length: > 40 }, "phone", "Il telefono può avere al massimo 40 caratteri.");
        errors.Require(input.Notes is not { Length: > 4000 }, "notes", "Le note possono avere al massimo 4000 caratteri.");
        errors.Require(input.DefaultVisitMinutes is null or (>= 0 and <= 1440), "defaultVisitMinutes", "La durata della visita deve essere tra 0 e 1440 minuti.");
        var tags = input.Tags ?? [];
        errors.Require(tags.Length <= MaxTags, "tags", $"Puoi assegnare al massimo {MaxTags} tag.");
        errors.Require(tags.All(t => t is null || t.Trim().Length <= TagNames.MaxLength), "tags", $"Ogni tag può avere al massimo {TagNames.MaxLength} caratteri.");
        return errors;
    }

    private static ValidationErrors ValidateQuery(PlaceQuery query)
    {
        var errors = new ValidationErrors();
        var bbox = new[] { query.MinLon, query.MinLat, query.MaxLon, query.MaxLat };
        if (bbox.Any(v => v is not null))
        {
            errors.Require(bbox.All(v => v is not null), "bbox", "Specifica tutti e quattro i limiti dell'area (minLon, minLat, maxLon, maxLat).");
            errors.Require(query.MinLon <= query.MaxLon && query.MinLat <= query.MaxLat, "bbox", "I limiti minimi dell'area devono essere minori dei massimi.");
        }
        errors.Require((query.NearLat is null) == (query.NearLon is null), "near", "Specifica sia nearLat sia nearLon.");
        errors.Require(query.RadiusKm is null || query.NearLat is not null, "radiusKm", "Il raggio richiede un punto di riferimento (nearLat, nearLon).");
        errors.Require(query.RadiusKm is null or (> 0 and <= 20000), "radiusKm", "Il raggio deve essere tra 0 e 20000 km.");
        return errors;
    }

    private static PlaceDto ToDto(Place p, Point? near = null) => new(
        p.Id,
        p.Name,
        p.Location.Y,
        p.Location.X,
        p.Address,
        p.Category,
        p.OsmRef,
        p.OpeningHours,
        p.Website,
        p.Phone,
        p.Notes,
        p.DefaultVisitMinutes,
        p.Tags.Select(t => t.Name).Order().ToArray(),
        p.Collections.Select(c => c.Id).ToArray(),
        p.CreatedAt,
        p.UpdatedAt,
        near is null ? null : GeoMath.DistanceMeters(near.Y, near.X, p.Location.Y, p.Location.X));
}

public static class TagNames
{
    public const int MaxLength = 40;

    public static string? Normalize(string? name) =>
        string.IsNullOrWhiteSpace(name) ? null : name.Trim().ToLowerInvariant();
}

internal static class Text
{
    public static string? Clean(string? value) => string.IsNullOrWhiteSpace(value) ? null : value.Trim();
}

public static class GeoMath
{
    private const double EarthRadiusMeters = 6_371_008.8;

    /// <summary>Distanza ortodromica (formula dell'emisenoverso) in metri.</summary>
    public static double DistanceMeters(double lat1, double lon1, double lat2, double lon2)
    {
        static double Rad(double deg) => deg * Math.PI / 180;
        var dLat = Rad(lat2 - lat1);
        var dLon = Rad(lon2 - lon1);
        var a = Math.Pow(Math.Sin(dLat / 2), 2) + Math.Cos(Rad(lat1)) * Math.Cos(Rad(lat2)) * Math.Pow(Math.Sin(dLon / 2), 2);
        return 2 * EarthRadiusMeters * Math.Asin(Math.Sqrt(a));
    }
}
