using Microsoft.EntityFrameworkCore;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Auth;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Realtime;
using TravelPlanner.Domain.Notifications;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Trips;

/// <summary>
/// Partecipanti di un viaggio. Si possono aggiungere solo persone che hanno già un account
/// (gli account li crea l'amministratore). Il viaggio deve avere sempre almeno un proprietario.
/// </summary>
public class TripMemberService(IAppDbContext db, TripService trips, JourneyService journeys, ITripNotifier notifier)
{
    public Task<ServiceResult<TripDto>> AddAsync(Guid userId, Guid tripId, MemberInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Owner, async m =>
        {
            if (!EmailAddress.TryNormalize(input.Email, out var email))
                return ServiceResult<bool>.Invalid(new() { ["email"] = ["Inserisci un indirizzo email valido."] });

            var user = await db.Users.FirstOrDefaultAsync(u => u.Email == email && u.IsActive, ct);
            if (user is null)
                return ServiceResult<bool>.Invalid(new() { ["email"] = ["Nessun account attivo con questa email: la persona deve entrare almeno una volta in Travel Planner."] });
            if (await db.TripMembers.AnyAsync(x => x.TripId == tripId && x.UserId == user.Id, ct))
                return ServiceResult<bool>.Conflict("Questa persona partecipa già al viaggio.");

            var member = new TripMember { TripId = tripId, UserId = user.Id, User = user, Role = input.Role ?? TripRole.Editor, AddedAt = m.Now };
            db.TripMembers.Add(member);
            m.Upsert("member", user.Id);
            m.Notify(user.Id, NotificationKind.MemberAdded, role: member.Role);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    public Task<ServiceResult<TripDto>> ChangeRoleAsync(Guid userId, Guid tripId, Guid memberId, MemberRoleInput input, CancellationToken ct = default) =>
        trips.MutateAndLoadAsync(userId, tripId, TripRole.Owner, async m =>
        {
            if (input.Role is not { } role)
                return ServiceResult<bool>.Invalid(new() { ["role"] = ["Indica il ruolo."] });

            var member = await db.TripMembers.Include(x => x.User).FirstOrDefaultAsync(x => x.TripId == tripId && x.UserId == memberId, ct);
            if (member is null)
                return ServiceResult<bool>.NotFound();
            if (member.Role == TripRole.Owner && role != TripRole.Owner && await IsLastOwnerAsync(tripId, ct))
                return ServiceResult<bool>.Conflict("Il viaggio deve avere almeno un proprietario.");

            var changed = member.Role != role;
            member.Role = role;
            m.Upsert("member", member.UserId);
            if (changed)
                m.Notify(member.UserId, NotificationKind.RoleChanged, role: role);
            return ServiceResult<bool>.Ok(true);
        }, ct);

    /// <summary>Il proprietario può rimuovere chiunque; ogni partecipante può uscire dal viaggio.</summary>
    public async Task<ServiceResult<bool>> RemoveAsync(Guid userId, Guid tripId, Guid memberId, CancellationToken ct = default)
    {
        var result = await trips.MutateAndLoadAsync(userId, tripId, TripRole.Viewer, async m =>
        {
            if (memberId != userId && m.Role < TripRole.Owner)
                return ServiceResult<bool>.Forbidden();

            var member = await db.TripMembers.FirstOrDefaultAsync(x => x.TripId == tripId && x.UserId == memberId, ct);
            if (member is null)
                return ServiceResult<bool>.NotFound();
            if (member.Role == TripRole.Owner && await IsLastOwnerAsync(tripId, ct))
                return ServiceResult<bool>.Conflict("Il viaggio deve avere almeno un proprietario: nomina un altro proprietario prima di uscire.");

            await journeys.ForgetPersonAsync(m, memberId, ct);
            db.TripMembers.Remove(member);
            m.Delete("member", memberId);
            m.Notify(memberId, NotificationKind.MemberRemoved);
            m.WhenSaved(() => notifier.AccessRevokedAsync(tripId, memberId, CancellationToken.None));
            return ServiceResult<bool>.Ok(true);
        }, ct);
        return result.Error is not null
            ? new(false, result.Error, result.ValidationErrors, result.Message)
            : ServiceResult<bool>.Ok(true);
    }

    private async Task<bool> IsLastOwnerAsync(Guid tripId, CancellationToken ct) =>
        await db.TripMembers.CountAsync(x => x.TripId == tripId && x.Role == TripRole.Owner, ct) <= 1;
}
