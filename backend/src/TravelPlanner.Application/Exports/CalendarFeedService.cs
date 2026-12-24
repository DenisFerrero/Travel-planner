using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Auth;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Exports;

/// <summary>Link del calendario in abbonamento: nullo se la persona non l'ha creato o l'ha ritirato.</summary>
public record CalendarFeedDto(string? Url);

/// <summary>Il calendario in abbonamento e la versione con cui riconoscere se è cambiato (ETag).</summary>
public record CalendarFeedFile(byte[] Content, string ETag);

/// <summary>
/// Calendario in abbonamento: un link personale e segreto, da aggiungere una volta a Google Calendar, Apple Calendario,
/// Outlook o Thunderbird, con tutti i viaggi a cui la persona partecipa. Il calendario lo riscarica da solo, quindi le
/// modifiche al programma arrivano senza esportare di nuovo. Il link si apre senza accesso (i calendari non sanno
/// entrare con Authelia): la chiave è una firma di id e versione, valida finché il link non viene rigenerato o ritirato,
/// l'account non viene bloccato e l'ultimo accesso non è troppo vecchio (<see cref="AuthOptions.CalendarFeedMaxIdle"/>).
/// </summary>
public class CalendarFeedService(
    IAppDbContext db,
    TripService trips,
    TripDtoBuilder dtos,
    ISecretHasher signer,
    IOptions<AuthOptions> options,
    TimeProvider clock,
    ILogger<CalendarFeedService> logger)
{
    /// <summary>Ogni quanto chiediamo ai calendari di riscaricarlo (Google decide comunque da sé, di solito ogni poche ore).</summary>
    public static readonly TimeSpan RefreshInterval = TimeSpan.FromHours(1);

    public async Task<ServiceResult<CalendarFeedDto>> GetAsync(Guid userId, CancellationToken ct = default) =>
        await db.Users.AsNoTracking().FirstOrDefaultAsync(u => u.Id == userId, ct) is { } user
            ? ServiceResult<CalendarFeedDto>.Ok(new CalendarFeedDto(user.CalendarFeedEnabled ? Url(user.Id, user.CalendarFeedVersion) : null))
            : ServiceResult<CalendarFeedDto>.NotFound();

    /// <summary>Crea il link, oppure ne fa uno nuovo: quello di prima smette subito di funzionare.</summary>
    public async Task<ServiceResult<CalendarFeedDto>> CreateAsync(Guid userId, CancellationToken ct = default)
    {
        if (await db.Users.FirstOrDefaultAsync(u => u.Id == userId, ct) is not { } user)
            return ServiceResult<CalendarFeedDto>.NotFound();
        user.CalendarFeedVersion++;
        user.CalendarFeedEnabled = true;
        await db.SaveChangesAsync(ct);
        return ServiceResult<CalendarFeedDto>.Ok(new CalendarFeedDto(Url(user.Id, user.CalendarFeedVersion)));
    }

    public async Task<ServiceResult<CalendarFeedDto>> RevokeAsync(Guid userId, CancellationToken ct = default)
    {
        if (await db.Users.FirstOrDefaultAsync(u => u.Id == userId, ct) is not { } user)
            return ServiceResult<CalendarFeedDto>.NotFound();
        if (user.CalendarFeedEnabled)
        {
            // Anche la versione cambia: un nuovo link, più avanti, non riattiva quello ritirato.
            user.CalendarFeedVersion++;
            user.CalendarFeedEnabled = false;
            await db.SaveChangesAsync(ct);
        }
        return ServiceResult<CalendarFeedDto>.Ok(new CalendarFeedDto(null));
    }

    /// <summary>Il calendario, oppure "non trovato" per qualunque link non valido: non si dice perché.</summary>
    public async Task<ServiceResult<CalendarFeedFile>> OpenAsync(Guid userId, string key, CancellationToken ct = default)
    {
        var user = await db.Users.AsNoTracking().FirstOrDefaultAsync(u => u.Id == userId, ct);
        var now = clock.GetUtcNow();
        var valid = user is { IsActive: true, CalendarFeedEnabled: true }
            && user.IdentityCheckedAt is { } checkedAt && checkedAt + options.Value.CalendarFeedMaxIdle > now
            && signer.Verify(Payload(user.Id, user.CalendarFeedVersion), key);
        if (!valid)
            return ServiceResult<CalendarFeedFile>.NotFound();

        var tripIds = await db.Trips
            .Where(t => t.Members.Any(m => m.UserId == userId))
            .OrderBy(t => t.StartDate)
            .ThenBy(t => t.Name)
            .Select(t => t.Id)
            .ToListAsync(ct);
        var entries = new List<(TripDto, DateTimeOffset)>();
        foreach (var id in tripIds)
        {
            try
            {
                if (await trips.LoadAsync(id, ct) is not { } trip)
                    continue;
                // Il ruolo non conta: il calendario contiene solo ciò che ogni partecipante vede.
                entries.Add((await dtos.BuildAsync(trip, TripRole.Viewer, callProviders: true, ct), trip.UpdatedAt));
            }
            catch (Exception e) when (!ct.IsCancellationRequested)
            {
                // Un viaggio che non si riesce a calcolare non toglie dal calendario tutti gli altri.
                logger.LogError(e, "Viaggio {Trip} escluso dal calendario in abbonamento", id);
            }
        }

        var content = IcsWriter.WriteFeed("Travel Planner", entries, ExportTexts.For(user!.Locale), RefreshInterval, user.Id);
        var etag = "\"" + Convert.ToHexString(System.Security.Cryptography.SHA256.HashData(content))[..32] + "\"";
        return ServiceResult<CalendarFeedFile>.Ok(new CalendarFeedFile(content, etag));
    }

    private string Url(Guid userId, int version) => $"/api/calendar/{userId:N}/{signer.Hash(Payload(userId, version))}.ics";

    private static string Payload(Guid userId, int version) => $"calendar:{userId:N}:{version}";
}
