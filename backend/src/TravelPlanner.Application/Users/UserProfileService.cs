using Microsoft.EntityFrameworkCore;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Auth;

namespace TravelPlanner.Application.Users;

public record UpdateProfileRequest(string? DisplayName, string? Locale);

public class UserProfileService(IAppDbContext db)
{
    private static readonly string[] SupportedLocales = ["it", "en", "es"];

    public async Task<UserDto?> GetAsync(Guid userId, CancellationToken ct = default) =>
        await db.Users
            .Where(u => u.Id == userId && u.DeletedAt == null)
            .Select(u => new UserDto(u.Id, u.Email, u.DisplayName, u.Locale, u.Role.ToString()))
            .FirstOrDefaultAsync(ct);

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
        return (user.ToDto(), null);
    }
}
