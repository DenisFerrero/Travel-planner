using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Auth;
using TravelPlanner.Domain.Users;

namespace TravelPlanner.Application.Users;

public record AdminUserDto(
    Guid Id,
    string Email,
    string DisplayName,
    string Locale,
    string Role,
    bool IsActive,
    DateTimeOffset CreatedAt,
    DateTimeOffset? LastLoginAt);

public record CreateUserRequest(string? Email, string? DisplayName, UserRole? Role);

public record UpdateUserRequest(string? DisplayName, UserRole? Role, bool? IsActive);

public enum AdminError
{
    NotFound,
    EmailAlreadyExists,
    CannotChangeOwnAccess,
}

public record AdminResult(AdminUserDto? User, AdminError? Error = null, Dictionary<string, string[]>? ValidationErrors = null);

/// <summary>Registrazione e gestione degli account: l'accesso all'app è solo su invito dell'amministratore.</summary>
public class UserAdminService(IAppDbContext db, IOptions<AuthOptions> options, TimeProvider clock)
{
    public async Task<List<AdminUserDto>> ListAsync(CancellationToken ct = default) =>
        (await db.Users.OrderBy(u => u.Email).ToListAsync(ct)).Select(ToAdminDto).ToList();

    public async Task<AdminResult> CreateAsync(CreateUserRequest request, CancellationToken ct = default)
    {
        var errors = new Dictionary<string, string[]>();
        if (!EmailAddress.TryNormalize(request.Email, out var email))
            errors["email"] = ["Indirizzo email non valido."];
        var displayName = request.DisplayName?.Trim();
        if (displayName is { Length: > 80 })
            errors["displayName"] = ["Il nome può avere al massimo 80 caratteri."];
        if (errors.Count > 0)
            return new AdminResult(null, ValidationErrors: errors);

        if (await db.Users.AnyAsync(u => u.Email == email, ct))
            return new AdminResult(null, AdminError.EmailAlreadyExists);

        var user = new User
        {
            Email = email!,
            DisplayName = string.IsNullOrEmpty(displayName) ? email!.Split('@')[0] : displayName,
            Role = request.Role ?? UserRole.User,
            CreatedAt = clock.GetUtcNow(),
        };
        db.Users.Add(user);
        await db.SaveChangesAsync(ct);
        return new AdminResult(ToAdminDto(user));
    }

    public async Task<AdminResult> UpdateAsync(Guid adminId, Guid userId, UpdateUserRequest request, CancellationToken ct = default)
    {
        var displayName = request.DisplayName?.Trim();
        if (displayName is not null && displayName.Length is 0 or > 80)
            return new AdminResult(null, ValidationErrors: new() { ["displayName"] = ["Il nome deve avere tra 1 e 80 caratteri."] });

        var user = await db.Users.FirstOrDefaultAsync(u => u.Id == userId, ct);
        if (user is null)
            return new AdminResult(null, AdminError.NotFound);

        // Un amministratore non può togliersi l'accesso da solo: si eviterebbe di restare senza admin.
        if (userId == adminId && (request.IsActive == false || request.Role is UserRole.User))
            return new AdminResult(null, AdminError.CannotChangeOwnAccess);

        if (displayName is not null)
            user.DisplayName = displayName;
        if (request.Role is { } role)
            user.Role = role;
        if (request.IsActive is { } isActive)
        {
            user.IsActive = isActive;
            if (!isActive)
            {
                var now = clock.GetUtcNow();
                await db.RefreshTokens
                    .Where(t => t.UserId == userId && t.RevokedAt == null)
                    .ExecuteUpdateAsync(s => s.SetProperty(t => t.RevokedAt, now), ct);
            }
        }

        await db.SaveChangesAsync(ct);
        return new AdminResult(ToAdminDto(user));
    }

    public async Task EnsureBootstrapAdminsAsync(CancellationToken ct = default)
    {
        foreach (var configured in options.Value.BootstrapAdmins)
        {
            if (!EmailAddress.TryNormalize(configured, out var email))
                throw new InvalidOperationException($"Auth:BootstrapAdmins contiene un'email non valida: '{configured}'.");

            var user = await db.Users.FirstOrDefaultAsync(u => u.Email == email, ct);
            if (user is null)
            {
                db.Users.Add(new User
                {
                    Email = email,
                    DisplayName = email.Split('@')[0],
                    Role = UserRole.Admin,
                    CreatedAt = clock.GetUtcNow(),
                });
            }
            else
            {
                user.Role = UserRole.Admin;
                user.IsActive = true;
            }
        }
        await db.SaveChangesAsync(ct);
    }

    private static AdminUserDto ToAdminDto(User u) =>
        new(u.Id, u.Email, u.DisplayName, u.Locale, u.Role.ToString(), u.IsActive, u.CreatedAt, u.LastLoginAt);
}
