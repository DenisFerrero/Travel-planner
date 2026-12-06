using Microsoft.EntityFrameworkCore;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Auth;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Places;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Users;

namespace TravelPlanner.Application.Users;

public record UpdateProfileRequest(string? DisplayName, string? Locale);

public class UserProfileService(IAppDbContext db)
{
    private static readonly string[] SupportedLocales = ["it", "en", "es"];

    public async Task<UserDto?> GetAsync(Guid userId, CancellationToken ct = default) =>
        await db.Users.AsNoTracking().FirstOrDefaultAsync(u => u.Id == userId && u.DeletedAt == null, ct) is { } user
            ? user.ToDto(await DocumentsAsync(userId, ct))
            : null;

    private Task<List<TravelDocument>> DocumentsAsync(Guid userId, CancellationToken ct) =>
        db.TravelDocuments.AsNoTracking().Where(d => d.UserId == userId).ToListAsync(ct);

    /// <summary>
    /// Imposta la Casa da un luogo salvato o da nome e coordinate; il fuso si ricava dalla posizione. La posizione resta
    /// alla persona e al server: negli spostamenti gli altri partecipanti vedono solo "Casa".
    /// </summary>
    public async Task<(UserDto? User, Dictionary<string, string[]>? Errors)> SetHomeAsync(Guid userId, HomeInput input, CancellationToken ct = default)
    {
        var user = await db.Users.FirstOrDefaultAsync(u => u.Id == userId && u.DeletedAt == null, ct);
        if (user is null)
            return (null, null);
        string? name;
        double? latitude, longitude;
        string? address;
        if (input.PlaceId is { } placeId)
        {
            var place = await db.Places.AsNoTracking().FirstOrDefaultAsync(p => p.Id == placeId && p.OwnerId == userId, ct);
            if (place is null)
                return (null, new() { ["placeId"] = ["Luogo non trovato tra i tuoi luoghi salvati."] });
            (name, latitude, longitude, address) = (place.Name, place.Location.Y, place.Location.X, place.Address);
        }
        else
            (name, latitude, longitude, address) = (input.Name?.Trim(), input.Latitude, input.Longitude, input.Address);
        var errors = new ValidationErrors();
        errors.Require(!string.IsNullOrEmpty(name) && name.Length <= 200, "name", "Indica nome e posizione della Casa.");
        errors.Require(latitude is >= -90 and <= 90 && longitude is >= -180 and <= 180, "latitude", "Indica nome e posizione della Casa.");
        errors.Require(address is not { Length: > 300 }, "address", "L'indirizzo può avere al massimo 300 caratteri.");
        if (errors.Any)
            return (null, errors.ToDictionary());
        var (lat, lon) = (Math.Round(latitude!.Value, 6), Math.Round(longitude!.Value, 6));
        user.Home = new UserHome(name!, lat, lon, Text.Clean(address), TimeZones.At(lat, lon, "Europe/Rome"));
        await db.SaveChangesAsync(ct);
        return (user.ToDto(await DocumentsAsync(userId, ct)), null);
    }

    /// <summary>Toglie la Casa: le tratte che partivano da lì restano, con la durata scritta a mano o stimata.</summary>
    public async Task<UserDto?> ClearHomeAsync(Guid userId, CancellationToken ct = default)
    {
        var user = await db.Users.FirstOrDefaultAsync(u => u.Id == userId && u.DeletedAt == null, ct);
        if (user is null)
            return null;
        user.Home = null;
        await db.SaveChangesAsync(ct);
        return user.ToDto(await DocumentsAsync(userId, ct));
    }

    /// <summary>Massimo dei documenti per viaggiare di una persona.</summary>
    public const int MaxDocuments = 20;

    /// <summary>
    /// Sostituisce i documenti per viaggiare: tipo, paese che li rilascia e scadenza, senza numeri. Servono solo agli
    /// avvisi nell'app (scadenza prima della fine del viaggio, passaporto dove la carta d'identità non basta).
    /// </summary>
    public async Task<(UserDto? User, Dictionary<string, string[]>? Errors)> SetDocumentsAsync(Guid userId, List<TravelDocumentInput>? input, CancellationToken ct = default)
    {
        var user = await db.Users.FirstOrDefaultAsync(u => u.Id == userId && u.DeletedAt == null, ct);
        if (user is null)
            return (null, null);
        var errors = new ValidationErrors();
        var list = input ?? [];
        errors.Require(list.Count <= MaxDocuments, "documents", $"Puoi salvare al massimo {MaxDocuments} documenti.");
        foreach (var (d, i) in list.Select((d, i) => (d, i)))
        {
            errors.Require(d.Kind is not null && Enum.IsDefined(d.Kind.Value), $"documents[{i}].kind", "Scegli il tipo di documento.");
            errors.Require(d.Country is { Length: 2 } c && c.All(char.IsAsciiLetter), $"documents[{i}].country", "Scegli il paese del documento.");
            errors.Require(d.ExpiresOn is { Year: >= 2000 and <= 2100 }, $"documents[{i}].expiresOn", "Indica la scadenza del documento.");
        }
        if (errors.Any)
            return (null, errors.ToDictionary());
        var saved = list.Select(d => new TravelDocument { UserId = userId, Kind = d.Kind!.Value, Country = d.Country!.ToUpperInvariant(), ExpiresOn = d.ExpiresOn!.Value })
            .ToList();
        db.TravelDocuments.RemoveRange(await db.TravelDocuments.Where(d => d.UserId == userId).ToListAsync(ct));
        db.TravelDocuments.AddRange(saved);
        await db.SaveChangesAsync(ct);
        return (user.ToDto(saved), null);
    }

    /// <returns>Il profilo aggiornato, oppure gli errori di validazione per campo.</returns>
    public async Task<(UserDto? User, Dictionary<string, string[]>? Errors)> UpdateAsync(
        Guid userId, UpdateProfileRequest request, CancellationToken ct = default)
    {
        var errors = new Dictionary<string, string[]>();
        var displayName = request.DisplayName?.Trim();
        if (displayName is not null && displayName.Length is 0 or > 80)
            errors[nameof(request.DisplayName)] = ["Il nome deve avere tra 1 e 80 caratteri."];
        if (request.Locale is not null && !SupportedLocales.Contains(request.Locale))
            errors[nameof(request.Locale)] = [$"Lingua non supportata. Valori ammessi: {string.Join(", ", SupportedLocales)}."];
        if (errors.Count > 0)
            return (null, errors);

        var user = await db.Users.FirstOrDefaultAsync(u => u.Id == userId, ct);
        if (user is null)
            return (null, null);

        if (displayName is not null)
            user.DisplayName = displayName;
        if (request.Locale is not null)
            user.Locale = request.Locale;

        await db.SaveChangesAsync(ct);
        return (user.ToDto(await DocumentsAsync(userId, ct)), null);
    }
}
