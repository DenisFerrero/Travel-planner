using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Auth;
using TravelPlanner.Application.Realtime;
using TravelPlanner.Application.Trips;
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

/// <param name="ManageUrl">Pagina di lldap in cui si creano gli utenti e si assegnano i gruppi.</param>
public record AdminUserListDto(IReadOnlyList<AdminUserDto> Users, string? ManageUrl, string AccessGroup, string AdminGroup);

public record UpdateUserRequest(bool? IsActive);

public enum AdminError
{
    NotFound,
    CannotChangeOwnAccess,
}

public record AdminResult(AdminUserDto? User, AdminError? Error = null);

/// <summary>
/// Account di Travel Planner. Utenti e gruppi si gestiscono in lldap: un account nasce al primo accesso con Authelia e
/// il ruolo segue i gruppi. Qui l'amministratore vede chi è entrato e può bloccare subito qualcuno.
/// </summary>
public class UserAdminService(IAppDbContext db, IOptions<OidcOptions> oidcOptions, RevokedUsers revoked, ITripNotifier notifier, TripFolderQueue folders,
    TimeProvider clock)
{
    public async Task<AdminUserListDto> ListAsync(CancellationToken ct = default)
    {
        // Gli account eliminati restano solo come nome nei viaggi condivisi.
        var users = (await db.Users.Where(u => u.DeletedAt == null).OrderBy(u => u.Email).ToListAsync(ct)).Select(ToAdminDto).ToList();
        var oidc = oidcOptions.Value;
        return new AdminUserListDto(users, string.IsNullOrWhiteSpace(oidc.UsersAdminUrl) ? null : oidc.UsersAdminUrl, oidc.AccessGroup, oidc.AdminGroup);
    }

    public async Task<AdminResult> UpdateAsync(Guid adminId, Guid userId, UpdateUserRequest request, CancellationToken ct = default)
    {
        var user = await db.Users.FirstOrDefaultAsync(u => u.Id == userId && u.DeletedAt == null, ct);
        if (user is null)
            return new AdminResult(null, AdminError.NotFound);

        // Un amministratore non può bloccarsi da solo: si eviterebbe di restare senza admin.
        if (userId == adminId && request.IsActive == false)
            return new AdminResult(null, AdminError.CannotChangeOwnAccess);

        if (request.IsActive is { } isActive)
        {
            user.IsActive = isActive;
            if (!isActive)
            {
                var now = clock.GetUtcNow();
                await db.RefreshTokens
                    .Where(t => t.UserId == userId && t.RevokedAt == null)
                    .ExecuteUpdateAsync(s => s.SetProperty(t => t.RevokedAt, now), ct);
                // Niente più notifiche push sui suoi dispositivi.
                await db.PushTargets.Where(t => t.UserId == userId).ExecuteDeleteAsync(ct);
                revoked.Revoke(userId);
                await notifier.UserRevokedAsync(userId, ct);
            }
            else
            {
                revoked.Restore(userId);
            }
        }

        await db.SaveChangesAsync(ct);
        // Gli album di Immich dei suoi viaggi: bloccato non li vede più, sbloccato li ritrova.
        if (request.IsActive is not null)
            foreach (var tripId in await db.TripMembers.Where(m => m.UserId == userId && db.Trips.Any(t => t.Id == m.TripId && t.PhotoAlbumId != null)).Select(m => m.TripId).ToListAsync(ct))
                folders.Enqueue(tripId);
        return new AdminResult(ToAdminDto(user));
    }

    private static AdminUserDto ToAdminDto(User u) =>
        new(u.Id, u.Email, u.DisplayName, u.Locale, u.Role.ToString(), u.IsActive, u.CreatedAt, u.LastLoginAt);
}
