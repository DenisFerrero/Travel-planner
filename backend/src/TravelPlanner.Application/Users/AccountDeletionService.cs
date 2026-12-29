using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Auth;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Photos;
using TravelPlanner.Application.Realtime;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Notifications;
using TravelPlanner.Domain.Trips;
using TravelPlanner.Domain.Users;

namespace TravelPlanner.Application.Users;

public record DeletionTripDto(Guid Id, string Name, DateOnly StartDate);

public record HandOverCandidateDto(Guid UserId, string DisplayName, TripRole Role);

/// <summary>Viaggio condiviso di cui la persona è l'unica proprietaria: passa a un altro partecipante.</summary>
public record HandOverTripDto(Guid Id, string Name, DateOnly StartDate, List<HandOverCandidateDto> Candidates, Guid SuggestedOwnerId);

/// <summary>Saldo non chiuso in un viaggio condiviso (positivo = deve ricevere), nella valuta del viaggio.</summary>
public record OpenBalanceDto(Guid TripId, string TripName, decimal Balance, string Currency);

/// <summary>
/// Cosa succede eliminando l'account: viaggi solo suoi eliminati, viaggi condivisi da cui esce (e quelli che passano a
/// un altro proprietario), saldi ancora aperti, foto caricate nei viaggi condivisi. Blocked: account bloccato, che
/// resta bloccato anche dopo.
/// </summary>
public record AccountDeletionPreviewDto(
    string DisplayName,
    string Email,
    List<DeletionTripDto> TripsToDelete,
    List<HandOverTripDto> TripsToHandOver,
    List<DeletionTripDto> TripsToLeave,
    List<OpenBalanceDto> OpenBalances,
    int SharedPhotos,
    bool PhotosEnabled,
    int Places,
    string? ManageUrl,
    string AccessGroup,
    bool Blocked);

/// <param name="Confirmation">Il nome dell'account, scritto per confermare.</param>
/// <param name="NewOwners">Per i viaggi da passare: viaggio → nuovo proprietario (se manca, quello proposto).</param>
/// <param name="DeletePhotos">Elimina anche le foto caricate nei viaggi condivisi (altrimenti restano nell'album).</param>
public record AccountDeletionInput(string? Confirmation, Dictionary<Guid, Guid>? NewOwners, bool? DeletePhotos);

/// <summary>
/// Eliminazione di un account, chiesta dalla persona (pagina Account) o dall'amministratore (pagina Utenti).
/// I viaggi solo suoi si eliminano; da quelli condivisi esce, e se ne era l'unica proprietaria il viaggio passa a un
/// altro partecipante. Spese, documenti, liste e proposte dei viaggi condivisi restano al gruppo, firmate "Account
/// eliminato"; diario e voti alle tappe, che sono personali, si eliminano. Luoghi, liste modello, notifiche e sessioni
/// spariscono. La riga dell'utente resta, senza email, nome né collegamento ad Authelia, perché quei dati la citano.
/// L'utente in lldap non si tocca: l'API non ha diritti su lldap e l'accesso lo decidono i gruppi.
/// </summary>
public class AccountDeletionService(
    IAppDbContext db,
    TripService trips,
    JourneyService journeys,
    TripMutator mutator,
    TripFolderQueue folders,
    IPhotoLibrary photoLibrary,
    IOptions<PhotosOptions> photoOptions,
    IOptions<OidcOptions> oidcOptions,
    ITripNotifier notifier,
    RevokedUsers revoked,
    TimeProvider clock,
    ILogger<AccountDeletionService> logger)
{
    private const int MaxLeaveRounds = 5;

    private sealed record Membership(Trip Trip, TripRole Role, List<TripMember> Others)
    {
        public bool Shared => Others.Count > 0;

        public bool SoleOwner => Role == TripRole.Owner && Others.All(o => o.Role != TripRole.Owner);
    }

    public async Task<AccountDeletionPreviewDto?> PreviewAsync(Guid userId, CancellationToken ct = default)
    {
        var user = await db.Users.AsNoTracking().FirstOrDefaultAsync(u => u.Id == userId && u.DeletedAt == null, ct);
        if (user is null)
            return null;
        var memberships = await MembershipsAsync(userId, ct);

        var balances = new List<OpenBalanceDto>();
        foreach (var membership in memberships.Where(m => m.Shared))
        {
            var expenses = await db.Expenses.AsNoTracking().Where(e => e.TripId == membership.Trip.Id).ToListAsync(ct);
            var balance = Balance(expenses, userId);
            if (Math.Abs(balance) >= 0.01m)
                balances.Add(new OpenBalanceDto(membership.Trip.Id, membership.Trip.Name, balance, membership.Trip.Currency));
        }
        var sharedTripIds = memberships.Where(m => m.Shared).Select(m => m.Trip.Id).ToList();
        var sharedPhotos = await db.TripPhotos.CountAsync(p => p.UploadedByUserId == userId && sharedTripIds.Contains(p.TripId), ct);
        var oidc = oidcOptions.Value;

        return new AccountDeletionPreviewDto(
            user.DisplayName,
            user.Email,
            [.. memberships.Where(m => !m.Shared).Select(m => Summary(m.Trip))],
            [.. memberships.Where(m => m.Shared && m.SoleOwner).Select(m => new HandOverTripDto(m.Trip.Id, m.Trip.Name, m.Trip.StartDate,
                [.. Candidates(m.Others).Select(o => new HandOverCandidateDto(o.UserId, o.User.DisplayName, o.Role))], Candidates(m.Others)[0].UserId))],
            [.. memberships.Where(m => m.Shared && !m.SoleOwner).Select(m => Summary(m.Trip))],
            balances,
            sharedPhotos,
            photoOptions.Value.Enabled,
            await db.Places.CountAsync(p => p.OwnerId == userId, ct),
            string.IsNullOrWhiteSpace(oidc.UsersAdminUrl) ? null : oidc.UsersAdminUrl,
            oidc.AccessGroup,
            !user.IsActive);
    }

    public async Task<ServiceResult<bool>> DeleteAsync(Guid userId, AccountDeletionInput input, CancellationToken ct = default)
    {
        var user = await db.Users.AsNoTracking().FirstOrDefaultAsync(u => u.Id == userId && u.DeletedAt == null, ct);
        if (user is null)
            return ServiceResult<bool>.NotFound();
        if (!string.Equals(input.Confirmation?.Trim(), user.DisplayName.Trim(), StringComparison.CurrentCultureIgnoreCase))
            return ServiceResult<bool>.Invalid(new() { ["confirmation"] = ["Scrivi il nome dell’account per confermare."] });

        var memberships = await MembershipsAsync(userId, ct);
        var newOwners = new Dictionary<Guid, Guid>();
        foreach (var membership in memberships.Where(m => m.Shared && m.SoleOwner))
        {
            var candidates = Candidates(membership.Others);
            var chosen = input.NewOwners?.GetValueOrDefault(membership.Trip.Id) is { } id && id != Guid.Empty ? id : candidates[0].UserId;
            if (candidates.All(c => c.UserId != chosen))
                return ServiceResult<bool>.Invalid(new() { ["newOwners"] = ["Il nuovo proprietario deve partecipare al viaggio."] });
            newOwners[membership.Trip.Id] = chosen;
        }

        // Prima di tutto le foto: se Immich non risponde non si tocca niente e si può riprovare.
        var deletePhotos = input.DeletePhotos == true;
        var photos = await db.TripPhotos.AsNoTracking().Where(p => p.UploadedByUserId == userId).ToListAsync(ct);
        if (deletePhotos && photos.Count > 0 && photoOptions.Value.Enabled)
        {
            // Quelle che stanno anche in viaggi dove le ha caricate un altro (stesso file, una sola foto in Immich) si
            // tolgono solo dagli album in cui le ha messe questa persona.
            var ids = photos.Select(p => p.AssetId).Distinct().ToList();
            var shared = (await db.TripPhotos.AsNoTracking().Where(p => ids.Contains(p.AssetId) && p.UploadedByUserId != userId).Select(p => p.AssetId).ToListAsync(ct))
                .ToHashSet();
            var tripIds = photos.Select(p => p.TripId).Distinct().ToList();
            var albums = await db.Trips.AsNoTracking().Where(t => tripIds.Contains(t.Id) && t.PhotoAlbumId != null).ToDictionaryAsync(t => t.Id, t => t.PhotoAlbumId!, ct);
            try
            {
                foreach (var kept in photos.Where(p => shared.Contains(p.AssetId) && albums.ContainsKey(p.TripId)).GroupBy(p => albums[p.TripId]))
                    await photoLibrary.RemoveFromAlbumAsync(kept.Key, [.. kept.Select(p => p.AssetId)], ct);
                if (ids.Where(id => !shared.Contains(id)).ToList() is { Count: > 0 } own)
                    await photoLibrary.DeleteAsync(own, ct);
            }
            catch (PhotoLibraryUnavailableException e)
            {
                logger.LogWarning(e, "Foto dell'account {UserId} non eliminate: Immich non risponde", userId);
                return ServiceResult<bool>.Unavailable("Immich non risponde: le foto non si possono eliminare ora. Riprova più tardi, oppure tienile nell’album.");
            }
        }

        // I partecipanti possono cambiare mentre si elimina: ogni viaggio si guarda quando è il suo turno, e si ripassa
        // finché non ne resta nessuno.
        for (var round = 0; await db.TripMembers.Where(m => m.UserId == userId).Select(m => m.TripId).ToListAsync(ct) is { Count: > 0 } tripIds; round++)
        {
            if (round == MaxLeaveRounds)
                return ServiceResult<bool>.Conflict("I tuoi viaggi stanno cambiando proprio adesso: riprova tra poco.");
            foreach (var tripId in tripIds)
                await LeaveTripAsync(userId, tripId, newOwners, deletePhotos, ct);
        }

        if (!deletePhotos && photos.Count > 0)
            await DeleteUploaderTagsAsync(user, ct);

        await EraseAccountAsync(user, ct);
        revoked.Revoke(userId);
        await notifier.UserRevokedAsync(userId, ct);
        logger.LogInformation("Account {UserId} eliminato", userId);
        return ServiceResult<bool>.Ok(true);
    }

    /// <summary>
    /// Toglie la persona dal viaggio: se era l'unico proprietario lo passa a un altro (quello scelto, se partecipa
    /// ancora), se non c'è nessun altro lo elimina.
    /// </summary>
    private async Task LeaveTripAsync(Guid userId, Guid tripId, Dictionary<Guid, Guid> newOwners, bool deletePhotos, CancellationToken ct)
    {
        var alone = false;
        var left = await mutator.RunAsync(tripId, userId, TripRole.Viewer, async m =>
        {
            var others = await db.TripMembers.Include(x => x.User).Where(x => x.TripId == tripId && x.UserId != userId).ToListAsync(ct);
            if (others.Count == 0)
            {
                alone = true;
                return ServiceResult<bool>.Conflict("Il viaggio non ha altri partecipanti.");
            }
            // Diario e voti alle tappe sono personali.
            foreach (var entry in await db.DiaryEntries.Where(e => e.TripId == tripId && e.UserId == userId).ToListAsync(ct))
            {
                db.DiaryEntries.Remove(entry);
                m.Delete("diary", entry.Id);
            }
            foreach (var review in await db.StopReviews.Where(r => r.TripId == tripId && r.UserId == userId).ToListAsync(ct))
            {
                db.StopReviews.Remove(review);
                m.Delete("review", DiaryService.ReviewKey(review.StopId, userId));
            }
            if (m.Role == TripRole.Owner && others.All(o => o.Role != TripRole.Owner))
            {
                var owner = others.FirstOrDefault(o => newOwners.TryGetValue(tripId, out var chosen) && o.UserId == chosen) ?? Candidates(others)[0];
                owner.Role = TripRole.Owner;
                m.Upsert("member", owner.UserId);
                m.Notify(owner.UserId, NotificationKind.RoleChanged, role: TripRole.Owner);
            }
            await journeys.ForgetPersonAsync(m, userId, ct);
            db.TripMembers.Remove(await db.TripMembers.FirstAsync(x => x.TripId == tripId && x.UserId == userId, ct));
            m.Delete("member", userId);

            var own = db.TripPhotos.Where(p => p.TripId == tripId && p.UploadedByUserId == userId);
            if (deletePhotos)
                await own.ExecuteDeleteAsync(ct);
            else
                // Restano al gruppo senza nome: il tag "Caricato da" sparisce al prossimo allineamento.
                await own.ExecuteUpdateAsync(s => s.SetProperty(p => p.UploadedByUserId, (Guid?)null), ct);
            return ServiceResult<bool>.Ok(true);
        }, ct);
        db.ChangeTracker.Clear();
        if (alone)
        {
            // Se intanto è entrato qualcuno il viaggio resta, e al prossimo giro se ne esce soltanto.
            await trips.DeleteAsync(userId, tripId, ct, onlyIfAlone: true);
            return;
        }
        if (left.Error is not null)
        {
            logger.LogWarning("Uscita dell'account {UserId} dal viaggio {TripId} non riuscita: {Error}", userId, tripId, left.Error);
            return;
        }
        await notifier.AccessRevokedAsync(tripId, userId, CancellationToken.None);
        folders.Enqueue(tripId);
    }

    /// <summary>Dati personali e riga dell'utente anonimizzata, in una transazione.</summary>
    private async Task EraseAccountAsync(User user, CancellationToken ct)
    {
        var userId = user.Id;
        var now = clock.GetUtcNow();
        await using var transaction = await db.Database.BeginTransactionAsync(ct);
        await db.Places.Where(p => p.OwnerId == userId).ExecuteDeleteAsync(ct);
        await db.Collections.Where(c => c.OwnerId == userId).ExecuteDeleteAsync(ct);
        await db.Tags.Where(t => t.OwnerId == userId).ExecuteDeleteAsync(ct);
        await db.ChecklistTemplates.Where(t => t.OwnerId == userId).ExecuteDeleteAsync(ct);
        await db.Notifications.Where(n => n.UserId == userId).ExecuteDeleteAsync(ct);
        await db.RefreshTokens.Where(t => t.UserId == userId).ExecuteDeleteAsync(ct);
        await db.PushTargets.Where(t => t.UserId == userId).ExecuteDeleteAsync(ct);
        await db.LoginRequests.Where(r => r.UserId == userId).ExecuteDeleteAsync(ct);
        await db.DiaryEntries.Where(e => e.UserId == userId).ExecuteDeleteAsync(ct);
        await db.StopReviews.Where(r => r.UserId == userId).ExecuteDeleteAsync(ct);
        await DeletedStopService.ForgetReviewsAsync(db, userId, ct);
        // Documenti per viaggiare e passi segnati in Oggi se ne vanno con l'account.
        await db.TravelDocuments.Where(d => d.UserId == userId).ExecuteDeleteAsync(ct);
        await db.JourneyLegProgress.Where(p => p.UserId == userId).ExecuteDeleteAsync(ct);
        // Nelle notifiche degli altri il nome copiato sparisce: l'app scrive "Account eliminato".
        await db.Notifications.Where(n => n.ActorId == userId).ExecuteUpdateAsync(s => s.SetProperty(n => n.ActorName, ""), ct);
        // I promemoria dei conti dicono solo il nome dell'altra persona: si tolgono, il prossimo la chiama "Account eliminato".
        await db.Notifications.Where(n => n.Kind == NotificationKind.DebtReminder && n.Subject == user.DisplayName
                && db.Expenses.Any(e => e.TripId == n.TripId && (e.PaidByUserId == userId || e.SplitBetween.Contains(userId))))
            .ExecuteDeleteAsync(ct);
        await db.Users.Where(u => u.Id == userId).ExecuteUpdateAsync(s => s
            .SetProperty(u => u.Email, $"eliminato-{userId:N}@account.invalid")
            .SetProperty(u => u.DisplayName, User.DeletedName)
            // Se era bloccato resta legato all'utente di Authelia, così il blocco vale anche dopo (vedi AuthService).
            .SetProperty(u => u.ExternalSubject, u => u.IsActive ? null : u.ExternalSubject)
            .SetProperty(u => u.ExternalUsername, u => u.IsActive ? null : u.ExternalUsername)
            .SetProperty(u => u.IsActive, false)
            .SetProperty(u => u.Role, UserRole.User)
            .SetProperty(u => u.CalendarFeedEnabled, false)
            .SetProperty(u => u.CalendarFeedVersion, u => u.CalendarFeedVersion + 1)
            .SetProperty(u => u.IdentityCheckedAt, (DateTimeOffset?)null)
            .SetProperty(u => u.LastLoginAt, (DateTimeOffset?)null)
            // La Casa se ne va: le tratte che partivano da lì restano senza posizione.
            .SetProperty(u => u.Home, (UserHome?)null)
            .SetProperty(u => u.DeletedAt, now), ct);
        await transaction.CommitAsync(ct);
    }

    /// <summary>
    /// Il tag "Caricato da/&lt;nome&gt;" in Immich (in tutte le lingue), se nessun altro account attivo ha lo stesso nome.
    /// Se Immich non risponde ci pensa l'allineamento delle cartelle, che toglie il tag dalle foto (il tag vuoto resta).
    /// </summary>
    private async Task DeleteUploaderTagsAsync(User user, CancellationToken ct)
    {
        if (!photoOptions.Value.Enabled
            || await db.Users.AnyAsync(u => u.Id != user.Id && u.DeletedAt == null && u.DisplayName == user.DisplayName, ct))
            return;
        try
        {
            await photoLibrary.DeleteTagsAsync(PhotoMetadata.UploaderTags(user.DisplayName), ct);
        }
        catch (PhotoLibraryUnavailableException e)
        {
            logger.LogWarning(e, "Tag delle foto dell'account {UserId} non eliminati: Immich non risponde", user.Id);
        }
    }

    private async Task<List<Membership>> MembershipsAsync(Guid userId, CancellationToken ct)
    {
        var tripIds = await db.TripMembers.Where(m => m.UserId == userId).Select(m => m.TripId).ToListAsync(ct);
        var list = await db.Trips.AsNoTracking()
            .Include(t => t.Members).ThenInclude(m => m.User)
            .Where(t => tripIds.Contains(t.Id))
            .OrderBy(t => t.StartDate).ThenBy(t => t.Name)
            .ToListAsync(ct);
        return [.. list.Select(t => new Membership(t, t.Members.Single(m => m.UserId == userId).Role, [.. t.Members.Where(m => m.UserId != userId)]))];
    }

    /// <summary>Chi può diventare proprietario: prima chi modifica, poi chi guarda, dal primo aggiunto.</summary>
    private static List<TripMember> Candidates(List<TripMember> others) =>
        [.. others.OrderByDescending(o => o.Role).ThenBy(o => o.AddedAt)];

    private static DeletionTripDto Summary(Trip trip) => new(trip.Id, trip.Name, trip.StartDate);

    /// <summary>
    /// Saldo della persona nella valuta del viaggio: quanto ha pagato meno la sua parte di ogni spesa (i rimborsi sono
    /// spese divise solo con chi li riceve). Serve solo ad avvisare: l'app calcola i saldi al centesimo.
    /// </summary>
    public static decimal Balance(IEnumerable<Expense> expenses, Guid userId)
    {
        var net = 0m;
        foreach (var e in expenses)
        {
            var total = e.AmountInTripCurrency;
            if (e.PaidByUserId == userId)
                net += total;
            var index = e.SplitBetween.IndexOf(userId);
            if (index < 0)
                continue;
            var weights = e.SplitWeights.Sum();
            net -= e.SplitMode == SplitMode.Equal || weights <= 0 || index >= e.SplitWeights.Count
                ? total / e.SplitBetween.Count
                : total * e.SplitWeights[index] / weights;
        }
        return Math.Round(net, 2, MidpointRounding.AwayFromZero);
    }
}
