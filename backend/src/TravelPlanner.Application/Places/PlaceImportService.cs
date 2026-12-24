using Microsoft.EntityFrameworkCore;
using NetTopologySuite.Geometries;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Places;

namespace TravelPlanner.Application.Places;

public enum PlaceImportStatus
{
    /// <summary>Con posizione, non ancora tra i luoghi salvati.</summary>
    New,

    /// <summary>Già salvato (stesso nome a meno di 100 m, o stesso indirizzo) o ripetuto nel file.</summary>
    Duplicate,

    /// <summary>Posizione trovata cercando il nome: da controllare.</summary>
    ToCheck,

    /// <summary>Senza posizione: non si può importare.</summary>
    NoLocation,
}

public record PlaceImportItem(
    string Name,
    double? Latitude,
    double? Longitude,
    string? Address,
    string? Notes,
    string? Group,
    PlaceCategory Category,
    PlaceImportStatus Status,
    Guid? ExistingPlaceId);

/// <summary>Anteprima: nulla è salvato. <see cref="GeocodingUnavailable"/>: la ricerca dei nomi non ha risposto.</summary>
public record PlaceImportPreview(
    string Format,
    string SuggestedCollection,
    List<PlaceImportItem> Places,
    int Skipped,
    bool GeocodingUnavailable,
    bool GeocodingLimitReached);

public record PlaceImportEntry(string? Name, double? Latitude, double? Longitude, string? Address, string? Notes, string? Group, PlaceCategory? Category);

/// <summary>Luoghi scelti dall'anteprima. Collezione esistente oppure nuova (con lo stesso nome di una esistente si usa quella).</summary>
public record PlaceImportInput(List<PlaceImportEntry>? Places, Guid? CollectionId, string? NewCollectionName, string[]? Tags);

public record PlaceImportResult(int Imported, Guid? CollectionId);

/// <summary>
/// Importazione dei luoghi da file in due passi: l'anteprima legge il file, cerca per nome i luoghi senza
/// posizione e segna quelli già salvati; l'importazione salva solo i luoghi che l'app rimanda indietro. Il server
/// non tiene nulla tra i due passi.
/// </summary>
public class PlaceImportService(IAppDbContext db, IGeocodingService geocoder, TimeProvider clock, EditContext edit)
{
    /// <summary>Ricerche per nome in una sola anteprima: l'istanza pubblica di Photon va usata con misura.</summary>
    public const int MaxGeocoded = 50;

    /// <summary>Distanza entro cui due luoghi con lo stesso nome sono lo stesso luogo.</summary>
    public const double DuplicateMeters = 100;

    private static readonly SemaphoreSlim Reading = new(2);

    private static readonly GeometryFactory Geometry = new(new PrecisionModel(), 4326);

    /// <summary>Anteprima dal file caricato: lo stream deve poter tornare all'inizio (quello di un modulo lo è).</summary>
    public async Task<ServiceResult<PlaceImportPreview>> PreviewAsync(Guid ownerId, Stream content, string fileName, string? language, CancellationToken ct = default)
    {
        if (content.Length > PlaceFileReader.MaxFileBytes)
            return Invalid<PlaceImportPreview>("file", "Il file è troppo grande (massimo 10 MB).");
        ImportedFile file;
        // Leggere un file grande occupa un processore e decine di MB: pochi insieme, gli altri aspettano il turno.
        await Reading.WaitAsync(ct);
        try
        {
            file = PlaceFileReader.Read(content, fileName, ct);
        }
        catch (PlaceImportException e)
        {
            return Invalid<PlaceImportPreview>("file", e.Message);
        }
        finally
        {
            Reading.Release();
        }

        var saved = await db.Places.Where(p => p.OwnerId == ownerId)
            .Select(p => new { p.Id, p.Name, p.Address, p.Location })
            .ToListAsync(ct);
        var savedByName = saved.ToLookup(s => Normalize(s.Name));
        var savedByAddress = saved.Where(s => s.Address is not null).ToLookup(s => Normalize(s.Address!));
        var seen = new Dictionary<string, List<(double Lat, double Lon)>>();

        var items = new List<PlaceImportItem>();
        var geocoded = 0;
        var unavailable = false;
        var limitReached = false;
        foreach (var place in file.Places)
        {
            var (lat, lon, address, category) = (place.Latitude, place.Longitude, place.Address, place.Category);
            var status = PlaceImportStatus.New;
            if (lat is null || lon is null)
            {
                status = PlaceImportStatus.NoLocation;
                if (!unavailable && geocoded >= MaxGeocoded)
                    limitReached = true;
                else if (!unavailable)
                {
                    geocoded++;
                    try
                    {
                        var query = address is null ? place.Name : $"{place.Name}, {address}";
                        if ((await geocoder.SearchAsync(query, null, null, 1, language, ct)).FirstOrDefault() is { } found)
                        {
                            (lat, lon, status) = (found.Latitude, found.Longitude, PlaceImportStatus.ToCheck);
                            address ??= found.Address;
                            if (category == PlaceCategory.Other)
                                category = found.Category;
                        }
                    }
                    catch (GeocodingUnavailableException)
                    {
                        unavailable = true;
                    }
                }
            }

            Guid? existing = null;
            if (lat is { } la && lon is { } lo)
            {
                var name = Normalize(place.Name);
                var match = savedByName[name].FirstOrDefault(s => GeoMath.DistanceMeters(la, lo, s.Location.Y, s.Location.X) <= DuplicateMeters)
                    ?? (address is null ? null : savedByAddress[Normalize(address)].FirstOrDefault());
                if (!seen.TryGetValue(name, out var others))
                    seen[name] = others = [];
                if (match is not null)
                    (existing, status) = (match.Id, PlaceImportStatus.Duplicate);
                else if (others.Any(o => GeoMath.DistanceMeters(la, lo, o.Lat, o.Lon) <= DuplicateMeters))
                    status = PlaceImportStatus.Duplicate;
                others.Add((la, lo));
            }
            items.Add(new PlaceImportItem(place.Name, lat, lon, address, place.Notes, place.Group, category, status, existing));
        }

        var suggested = Truncate(file.ListName ?? Path.GetFileNameWithoutExtension(fileName), 100);
        return ServiceResult<PlaceImportPreview>.Ok(new PlaceImportPreview(file.Format, string.IsNullOrWhiteSpace(suggested) ? "Importati" : suggested,
            items, file.Skipped, unavailable, limitReached));
    }

    public async Task<ServiceResult<PlaceImportResult>> ImportAsync(Guid ownerId, PlaceImportInput input, CancellationToken ct = default)
    {
        var entries = input.Places ?? [];
        var errors = new ValidationErrors();
        errors.Require(entries.Count > 0, "places", "Scegli i luoghi da importare.");
        errors.Require(entries.Count <= PlaceFileReader.MaxPlaces, "places", $"Puoi importare al massimo {PlaceFileReader.MaxPlaces} luoghi alla volta.");
        errors.Require(entries.All(e => !string.IsNullOrWhiteSpace(e.Name) && e.Latitude is >= -90 and <= 90 && e.Longitude is >= -180 and <= 180),
            "places", "Ogni luogo deve avere un nome e una posizione valida.");
        var newName = Text.Clean(input.NewCollectionName);
        errors.Require(input.CollectionId is null || newName is null, "collection", "Scegli una collezione esistente oppure il nome di una nuova, non entrambi.");
        errors.Require(newName is not { Length: > 100 }, "collection", "Il nome è obbligatorio (massimo 100 caratteri).");
        var tags = input.Tags ?? [];
        errors.Require(tags.Length <= PlaceService.MaxTags, "tags", $"Puoi assegnare al massimo {PlaceService.MaxTags} tag.");
        errors.Require(tags.All(t => t is null || t.Trim().Length <= TagNames.MaxLength), "tags", $"Ogni tag può avere al massimo {TagNames.MaxLength} caratteri.");
        if (errors.Any)
            return ServiceResult<PlaceImportResult>.Invalid(errors.ToDictionary());

        // Richiesta ripetuta dopo una risposta persa: il primo luogo ha l'identificativo della richiesta.
        if (edit.RequestKey is { } key && await db.Places.AsNoTracking().Include(p => p.Collections).FirstOrDefaultAsync(p => p.Id == key, ct) is { } done)
            return done.OwnerId == ownerId
                ? ServiceResult<PlaceImportResult>.Ok(new PlaceImportResult(entries.Count, done.Collections.FirstOrDefault()?.Id))
                : ServiceResult<PlaceImportResult>.Conflict("Esiste già un elemento con questo identificativo.");

        var now = clock.GetUtcNow();
        Collection? collection = null;
        if (input.CollectionId is { } collectionId)
        {
            collection = await db.Collections.FirstOrDefaultAsync(c => c.OwnerId == ownerId && c.Id == collectionId, ct);
            if (collection is null)
                return Invalid<PlaceImportResult>("collection", "Una o più collezioni non esistono.");
        }
        else if (newName is not null)
        {
            var lowered = newName.ToLower();
            collection = await db.Collections.FirstOrDefaultAsync(c => c.OwnerId == ownerId && c.Name.ToLower() == lowered, ct);
            if (collection is null)
                db.Collections.Add(collection = new Collection { OwnerId = ownerId, Name = newName, CreatedAt = now });
        }

        // Tag comuni più la cartella o il tipo del file; un solo Tag per nome, anche se nuovo.
        var common = tags.Select(TagNames.Normalize).OfType<string>().Distinct().ToList();
        string? GroupTag(PlaceImportEntry e) => TagNames.Normalize(e.Group) is { } g ? Truncate(g, TagNames.MaxLength) : null;
        var allNames = common.Concat(entries.Select(GroupTag).OfType<string>()).Distinct().ToList();
        var known = await db.Tags.Where(t => t.OwnerId == ownerId && allNames.Contains(t.Name)).ToDictionaryAsync(t => t.Name, ct);
        Tag TagFor(string name) => known.TryGetValue(name, out var tag) ? tag : known[name] = new Tag { OwnerId = ownerId, Name = name };

        foreach (var (entry, i) in entries.Select((e, i) => (e, i)))
        {
            var place = new Place
            {
                Id = i == 0 && edit.RequestKey is { } id ? id : Guid.CreateVersion7(),
                OwnerId = ownerId,
                Name = Truncate(entry.Name!.Trim(), 200),
                Location = Geometry.CreatePoint(new Coordinate(entry.Longitude!.Value, entry.Latitude!.Value)),
                Address = Text.Clean(entry.Address) is { } address ? Truncate(address, 300) : null,
                Notes = Text.Clean(entry.Notes) is { } notes ? Truncate(notes, 4000) : null,
                Category = entry.Category ?? PlaceCategory.Other,
                CreatedAt = now,
                UpdatedAt = now,
                Tags = [.. common.Concat(GroupTag(entry) is { } g ? [g] : []).Distinct().Take(PlaceService.MaxTags).Select(TagFor)],
                Collections = collection is null ? [] : [collection],
            };
            db.Places.Add(place);
        }
        await db.SaveChangesAsync(ct);
        return ServiceResult<PlaceImportResult>.Ok(new PlaceImportResult(entries.Count, collection?.Id));
    }

    private static ServiceResult<T> Invalid<T>(string field, string message) => ServiceResult<T>.Invalid(new() { [field] = [message] });

    private static string Normalize(string value) => string.Join(' ', value.Trim().ToLowerInvariant().Split(' ', StringSplitOptions.RemoveEmptyEntries));

    private static string Truncate(string value, int max) => Text.Truncate(value, max);
}
