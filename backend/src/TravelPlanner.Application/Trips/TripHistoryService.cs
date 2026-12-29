using Microsoft.EntityFrameworkCore;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Trips;

public enum HistoryKind
{
    Trip,
    Member,
    Proposal,
    Day,
    Stop,
    Lodging,
    Journey,
    JourneyDefaults,
    Expense,
    Attachment,
    Checklist,
    Budget,
}

public enum HistoryAction
{
    Modified,
    Added,
    Deleted,
    Restored,
    Moved,
    Reordered,
    Swapped,

    /// <summary>Un partecipante è uscito da solo dal viaggio.</summary>
    Left,
}

/// <summary>Chi ha cambiato che cosa e quando; mai i valori di prima e di dopo, che il registro non contiene.</summary>
/// <param name="Subject">Nome attuale dell'elemento; null se non c'è più, non ne ha uno o sono più di uno.</param>
/// <param name="Dates">Date delle giornate toccate, se l'elemento è una giornata.</param>
/// <param name="Count">Quanti elementi (es. voci aggiunte da una lista modello).</param>
public record HistoryEntryDto(long Version, DateTimeOffset At, Guid UserId, string? UserName, HistoryKind Kind, HistoryAction Action, string? Subject,
    List<DateOnly> Dates, int Count);

/// <param name="Before">Da passare per la pagina dopo; null se non ce ne sono altre.</param>
public record TripHistoryDto(List<HistoryEntryDto> Entries, long? Before);

/// <summary>
/// Cronologia del viaggio, ricavata dal registro delle modifiche: una voce per versione, quella che dice meglio che cosa ha
/// fatto la persona. Fuori ciò che è personale: diario, voti, spunte, passi segnati in Oggi.
/// </summary>
public class TripHistoryService(IAppDbContext db, TripMutator mutator)
{
    public const int PageSize = 50;

    /// <summary>
    /// Voci mostrate, dalla più alla meno precisa: una modifica ne scrive più d'una (la tappa e la giornata ricalcolata)
    /// e vale la prima di questo elenco. "journey" e "trip" da soli sono ricalcoli o scelte minori: non si mostrano.
    /// </summary>
    private static readonly string[] Shown =
    [
        "tripsettings", "member", "proposal", "dayswap", "stop", "stopmove", "dayorder", "lodging", "journeyadd", "journeysettings", "legadd", "journeyleg",
        "journeydefaults", "expense", "attachment", "checklist", "budget", "daysettings", "day",
    ];

    /// <summary>Segni personali: la versione che li contiene non si mostra, anche se ha ricalcolato altro.</summary>
    private static readonly string[] Personal = [TripMutation.Vote, TripMutation.Tick, TripMutation.LegStep, "visit"];

    public async Task<ServiceResult<TripHistoryDto>> GetAsync(Guid userId, Guid tripId, long? before, CancellationToken ct = default)
    {
        if (await mutator.GetRoleAsync(tripId, userId, ct) is null)
            return ServiceResult<TripHistoryDto>.NotFound();

        var changes = db.TripChanges.AsNoTracking().Where(c => c.TripId == tripId);
        var versions = await changes
            .Where(c => (before == null || c.Version < before) && Shown.Contains(c.Entity)
                && !changes.Any(p => p.Version == c.Version && Personal.Contains(p.Entity)))
            .Select(c => c.Version)
            .Distinct()
            .OrderByDescending(v => v)
            .Take(PageSize + 1)
            .ToListAsync(ct);
        var more = versions.Count > PageSize;
        if (more)
            versions.RemoveAt(PageSize);

        var rows = await changes.Where(c => versions.Contains(c.Version) && Shown.Contains(c.Entity)).ToListAsync(ct);
        var leads = rows.GroupBy(c => c.Version).OrderByDescending(g => g.Key).Select(Lead).ToList();
        var names = await NamesAsync(tripId, leads, ct);
        var entries = leads.Select(l =>
        {
            var first = l.Changes[0];
            var ids = l.Changes.Select(c => c.EntityId).Distinct().ToList();
            var dates = l.Kind == HistoryKind.Day ? ids.Where(names.Days.ContainsKey).Select(id => names.Days[id]).Order().ToList() : [];
            return new HistoryEntryDto(first.Version, first.CreatedAt, first.UserId, names.Users.GetValueOrDefault(first.UserId), l.Kind, l.Action,
                ids.Count == 1 ? names.Subjects.GetValueOrDefault(ids[0]) : null, dates, ids.Count);
        }).ToList();
        return ServiceResult<TripHistoryDto>.Ok(new TripHistoryDto(entries, more ? versions[^1] : null));
    }

    private sealed record LeadChange(HistoryKind Kind, HistoryAction Action, List<TripChange> Changes);

    private static LeadChange Lead(IEnumerable<TripChange> version)
    {
        // Chi esce e passa il viaggio a un altro: conta l'uscita.
        var first = version.OrderBy(c => Array.IndexOf(Shown, c.Entity)).ThenBy(c => c.Op == "delete" ? 0 : 1).ThenBy(c => c.Id).First();
        var kind = first.Entity switch
        {
            "tripsettings" => HistoryKind.Trip,
            "member" => HistoryKind.Member,
            "proposal" => HistoryKind.Proposal,
            "stop" or "stopmove" => HistoryKind.Stop,
            "lodging" => HistoryKind.Lodging,
            "journeyadd" or "journeysettings" or "legadd" or "journeyleg" => HistoryKind.Journey,
            "journeydefaults" => HistoryKind.JourneyDefaults,
            "expense" => HistoryKind.Expense,
            "attachment" => HistoryKind.Attachment,
            "checklist" => HistoryKind.Checklist,
            "budget" => HistoryKind.Budget,
            _ => HistoryKind.Day,
        };
        var action = (first.Entity, first.Op) switch
        {
            ("stopmove", _) => HistoryAction.Moved,
            ("dayorder", _) => HistoryAction.Reordered,
            ("dayswap", _) => HistoryAction.Swapped,
            ("journeyadd", _) => HistoryAction.Added,
            // Tratte aggiunte o tolte: lo spostamento c'era e resta.
            ("legadd" or "journeyleg", _) => HistoryAction.Modified,
            ("member", "delete") when first.EntityId == first.UserId => HistoryAction.Left,
            (_, "create") => HistoryAction.Added,
            (_, "restore") => HistoryAction.Restored,
            (_, "delete") => HistoryAction.Deleted,
            _ => HistoryAction.Modified,
        };
        return new LeadChange(kind, action, [.. version.Where(c => c.Entity == first.Entity && c.Op == first.Op).OrderBy(c => c.Id)]);
    }

    private sealed record Names(Dictionary<Guid, string> Users, Dictionary<Guid, string?> Subjects, Dictionary<Guid, DateOnly> Days);

    /// <summary>
    /// I nomi si leggono adesso: di ciò che non c'è più resta solo il tipo, tranne le tappe che si possono ancora
    /// recuperare. Di spostamenti e tratte si usa solo il titolo dello spostamento, mai i luoghi: una può partire da una Casa.
    /// </summary>
    private async Task<Names> NamesAsync(Guid tripId, List<LeadChange> leads, CancellationToken ct)
    {
        List<Guid> Ids(HistoryKind kind) => [.. leads.Where(l => l.Kind == kind).SelectMany(l => l.Changes).Select(c => c.EntityId).Distinct()];
        var subjects = new Dictionary<Guid, string?>();
        async Task Read(HistoryKind kind, Func<List<Guid>, IQueryable<Named>> query)
        {
            var ids = Ids(kind);
            if (ids.Count > 0)
                foreach (var named in await query(ids).ToListAsync(ct))
                    subjects[named.Id] = named.Name;
        }

        await Read(HistoryKind.Proposal, ids => db.Proposals.Where(p => p.TripId == tripId && ids.Contains(p.Id)).Select(p => new Named(p.Id, p.Question)));
        await Read(HistoryKind.Lodging, ids => db.Lodgings.Where(l => l.TripId == tripId && ids.Contains(l.Id)).Select(l => new Named(l.Id, l.Name)));
        await Read(HistoryKind.Expense, ids => db.Expenses.Where(e => e.TripId == tripId && ids.Contains(e.Id)).Select(e => new Named(e.Id, e.Description)));
        await Read(HistoryKind.Attachment, ids => db.Attachments.Where(a => a.TripId == tripId && ids.Contains(a.Id)).Select(a => new Named(a.Id, a.FileName)));
        await Read(HistoryKind.Checklist, ids => db.ChecklistItems.Where(i => i.TripId == tripId && ids.Contains(i.Id)).Select(i => new Named(i.Id, i.Text)));
        await Read(HistoryKind.Day, ids => db.TripDays.Where(d => d.TripId == tripId && ids.Contains(d.Id)).Select(d => new Named(d.Id, d.Title)));
        await Read(HistoryKind.Journey, ids => db.Journeys.Where(j => j.TripId == tripId && ids.Contains(j.Id)).Select(j => new Named(j.Id, j.Title)));
        await Read(HistoryKind.Journey, ids => db.JourneyLegs.Where(l => ids.Contains(l.Id))
            .Join(db.Journeys.Where(j => j.TripId == tripId), l => l.JourneyId, j => j.Id, (l, j) => new Named(l.Id, j.Title)));
        await Read(HistoryKind.Stop, ids => db.TripDays.Where(d => d.TripId == tripId).SelectMany(d => d.Stops).Where(s => ids.Contains(s.Id)).Select(s => new Named(s.Id, s.Name)));
        var stops = Ids(HistoryKind.Stop);
        if (stops.Count > 0)
            foreach (var copy in await db.DeletedStops.AsNoTracking().Where(d => d.TripId == tripId && stops.Contains(d.StopId)).ToListAsync(ct))
                subjects.TryAdd(copy.StopId, copy.Content.Name);

        var members = Ids(HistoryKind.Member);
        var userIds = leads.Select(l => l.Changes[0].UserId).Concat(members).Distinct().ToList();
        var users = await db.Users.Where(u => userIds.Contains(u.Id)).ToDictionaryAsync(u => u.Id, u => u.DisplayName, ct);
        foreach (var id in members)
            subjects[id] = users.GetValueOrDefault(id);
        var dayIds = Ids(HistoryKind.Day);
        var days = await db.TripDays.Where(d => d.TripId == tripId && dayIds.Contains(d.Id)).ToDictionaryAsync(d => d.Id, d => d.Date, ct);
        return new Names(users, subjects, days);
    }

    private sealed record Named(Guid Id, string? Name);
}
