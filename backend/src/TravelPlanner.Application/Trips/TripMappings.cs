using System.Globalization;
using Microsoft.EntityFrameworkCore;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Routing;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Trips;

public static class TripMappings
{
    /// <param name="viewerId">Chi riceve il viaggio, per le sue scelte personali (promemoria dei conti); null nelle esportazioni.</param>
    public static TripDto ToDto(this Trip trip, TripRole role, List<TripDayDto> days, List<ExpenseDto> expenses, List<AttachmentDto> attachments,
        List<ChecklistItemDto> checklist, List<ProposalDto> proposals, List<StopReviewDto> reviews, List<DiaryEntryDto> diary, Guid? viewerId = null) => new(
        trip.Id,
        trip.Name,
        trip.Description,
        trip.StartDate,
        trip.EndDate,
        trip.TimeZone,
        trip.Currency,
        role,
        trip.Version,
        trip.Members
            .OrderByDescending(m => m.Role)
            .ThenBy(m => m.User.DisplayName)
            .Select(ToDto)
            .ToList(),
        days,
        trip.Lodgings.OrderBy(l => l.CheckIn).Select(ToDto).ToList(),
        expenses,
        attachments,
        checklist,
        trip.Budget,
        proposals,
        trip.Transfers.OrderBy(t => t.DepartureAt).Select(t => t.ToDto()).ToList(),
        reviews,
        diary,
        trip.PhotosByPerson,
        trip.Members.FirstOrDefault(m => m.UserId == viewerId)?.DebtReminderDays);

    public static LodgingDto ToDto(this Lodging l) =>
        new(l.Id, l.PlaceId, l.Name, l.Location.Y, l.Location.X, l.Address, l.CheckIn, l.Nights, l.CheckOut, l.Notes);

    public static TripMemberDto ToDto(this TripMember member) =>
        new(member.UserId, member.User.Email, member.User.DisplayName, member.Role);

    /// <param name="dayLegs">Tratte allineate alle tappe ordinate (la prima solo con un punto di partenza) e tratta finale.</param>
    /// <param name="transfers">Spostamenti della giornata: possono far partire gli orari più tardi dell'ora scelta.</param>
    /// <param name="timeZone">Fuso del luogo in cui si è nella giornata (<see cref="DayZones.For"/>).</param>
    public static TripDayDto ToDto(this TripDay day, IReadOnlyList<Stop> orderedStops, DayLegs dayLegs, ResolvedAnchor? start, ResolvedAnchor? end,
        DayTransferPlan? transfers = null, string? timeZone = null)
    {
        transfers ??= DayTransferPlan.None;
        var legs = dayLegs.Legs;
        var travel = legs.Skip(1).Select(l => l?.DurationMinutes ?? 0).ToList();
        var startTravel = legs.Count > 0 ? legs[0]?.DurationMinutes ?? 0 : 0;
        var delay = day.DelayFor(orderedStops);
        var startTime = transfers.StartTime(day);
        var schedule = DaySchedule.Compute(startTime, orderedStops.Select(s => (s.DurationMinutes, s.FixedTime)).ToList(), travel, startTravel, delay);
        var startMinute = startTime.Hour * 60 + startTime.Minute;
        return new TripDayDto(
            day.Id,
            day.Date,
            day.Title,
            day.Notes,
            Times.Format(day.StartTime),
            day.DefaultMode,
            orderedStops.Select((s, i) => s.ToDto(schedule[i], legs[i], Opening(s, day.Date, schedule[i]))).ToList(),
            start is null ? null : Anchor(start, startMinute, null),
            end is null ? null : Anchor(end, dayLegs.EndMinute, dayLegs.EndLeg),
            day.StartAnchor,
            day.EndAnchor,
            delay is { } d ? new DayDelayDto(orderedStops[d.Index].Id, d.Minutes) : null,
            transfers.Transfers.Select(t => new DayTransferDto(t.Transfer.Id, t.Arrival, t.DepartureMinute, t.ArrivalMinute)).ToList(),
            transfers.StartsFromTransfer(day) ? transfers.EarliestStart : null,
            transfers.EndsAtTransfer(day) ? transfers.LatestEnd : null,
            timeZone);
    }

    private static DayAnchorDto Anchor(ResolvedAnchor a, int minute, LegDto? leg) =>
        new(a.Name, a.Latitude, a.Longitude, a.LodgingId, a.Suggested, minute, leg, a.TransferId);

    private static OpeningDto? Opening(Stop stop, DateOnly date, ScheduledStop time)
    {
        if (OpeningHours.Parse(stop.OpeningHours) is not { } hours)
            return null;
        return OpeningDto.From(hours.Check(date.DayOfWeek, time.ArrivalMinute, time.DepartureMinute));
    }

    private static StopDto ToDto(this Stop stop, ScheduledStop time, LegDto? leg, OpeningDto? opening) => new(
        stop.Id,
        stop.DayId,
        stop.PlaceId,
        stop.Name,
        stop.Location.Y,
        stop.Location.X,
        stop.Address,
        stop.Category,
        stop.OpeningHours,
        stop.SortOrder,
        stop.DurationMinutes,
        stop.FixedTime is { } fixedTime ? Times.Format(fixedTime) : null,
        stop.Notes,
        time.ArrivalMinute,
        time.DepartureMinute,
        time.WaitMinutes,
        time.LateMinutes,
        leg,
        opening,
        stop.VisitedAt is { } at ? new StopVisitDto(stop.VisitedByUserId, at) : null,
        stop.IsOutdoor);
}

/// <summary>Costruisce i DTO di viaggi e giornate calcolando le tratte.</summary>
public class TripDtoBuilder(LegPlanner legs, IAppDbContext db)
{
    public async Task<TripDto> BuildAsync(Trip trip, TripRole role, bool callProviders, CancellationToken ct = default, Guid? viewerId = null)
    {
        var days = await DaysAsync(trip.Days, trip.Lodgings, trip.Transfers, trip.TimeZone, callProviders, ct);

        var people = await PeopleAsync(trip, ct);
        var expenses = trip.Expenses.OrderBy(e => e.CreatedAt).Select(e => ToDto(e, people)).ToList();
        var attachments = trip.Attachments.OrderBy(a => a.CreatedAt).Select(a => new AttachmentDto(
            a.Id, a.FileName, a.ContentType, a.Size, a.DayId, a.StopId, a.LodgingId, a.ExpenseId, people(a.UploadedByUserId), a.CreatedAt, a.TransferId)).ToList();
        var checklist = trip.Checklist.OrderBy(i => i.Kind).ThenBy(i => i.SortOrder).Select(i => new ChecklistItemDto(
            i.Id, i.Kind, i.Text, i.Notes, i.AssigneeUserId is { } a ? people(a) : null, i.DueDate, i.PerPerson, i.SortOrder,
            i.DoneByUserId is { } d ? people(d) : null, i.DoneAt, i.CheckedBy.Select(people).ToList(), i.CreatedAt)).ToList();
        var proposals = trip.Proposals.OrderBy(p => p.CreatedAt).Select(p => new ProposalDto(
            p.Id, p.Question, p.DayId, p.Deadline, p.MultipleChoice, people(p.CreatedByUserId), p.CreatedAt, p.ClosedAt,
            p.ClosedByUserId is { } c ? people(c) : null, p.WinnerOptionId, p.StopId,
            p.Options.OrderBy(o => o.SortOrder).Select(o => new ProposalOptionDto(
                o.Id, o.Text, o.Latitude, o.Longitude, o.Address, o.Category, o.Note, people(o.CreatedByUserId), o.Votes.Select(people).ToList())).ToList())).ToList();
        var reviews = trip.Reviews.OrderBy(r => r.UpdatedAt).Select(r => new StopReviewDto(r.StopId, people(r.UserId), r.Rating, r.Comment, r.UpdatedAt)).ToList();
        var diary = trip.Diary.OrderBy(e => e.CreatedAt).Select(e => new DiaryEntryDto(e.Id, e.DayId, people(e.UserId), e.Text, e.CreatedAt, e.UpdatedAt)).ToList();
        return trip.ToDto(role, days, expenses, attachments, checklist, proposals, reviews, diary, viewerId);
    }

    public static ExpenseDto ToDto(Expense e, Func<Guid, PersonDto> people) => new(
        e.Id, e.Description, e.Category, e.Amount, e.Currency, e.ExchangeRate, e.AmountInTripCurrency, people(e.PaidByUserId),
        e.SplitBetween.Select(people).ToList(), e.Date, e.DayId, e.StopId, e.Notes, e.CreatedAt, e.SplitMode, e.SplitWeights);

    /// <summary>Nomi di chi compare in spese, allegati, liste, voti e diario, anche se non partecipa più al viaggio.</summary>
    private async Task<Func<Guid, PersonDto>> PeopleAsync(Trip trip, CancellationToken ct)
    {
        var members = trip.Members.ToDictionary(m => m.UserId, m => m.User.DisplayName);
        var others = trip.Expenses.SelectMany(e => e.SplitBetween.Append(e.PaidByUserId))
            .Concat(trip.Attachments.Select(a => a.UploadedByUserId))
            .Concat(trip.Checklist.SelectMany(i => i.CheckedBy.Concat(new[] { i.AssigneeUserId, i.DoneByUserId }.OfType<Guid>())))
            .Concat(trip.Proposals.SelectMany(p => p.Options.SelectMany(o => o.Votes.Append(o.CreatedByUserId))
                .Concat(new[] { p.CreatedByUserId, p.ClosedByUserId ?? p.CreatedByUserId })))
            .Concat(trip.Reviews.Select(r => r.UserId))
            .Concat(trip.Diary.Select(e => e.UserId))
            .Where(id => !members.ContainsKey(id))
            .Distinct()
            .ToList();
        var former = others.Count == 0
            ? []
            : await db.Users.Where(u => others.Contains(u.Id)).ToDictionaryAsync(u => u.Id, u => (u.DisplayName, Deleted: u.DeletedAt != null), ct);
        return id => members.TryGetValue(id, out var name)
            ? new PersonDto(id, name, true)
            : former.TryGetValue(id, out var person)
                ? new PersonDto(id, person.DisplayName, false, person.Deleted)
                : new PersonDto(id, "Ex partecipante", false);
    }

    /// <summary>Giornate in ordine di data, con i percorsi letti in blocco dalla cache (<see cref="LegPlanner.PrefetchAsync"/>).</summary>
    public async Task<List<TripDayDto>> DaysAsync(IEnumerable<TripDay> days, IReadOnlyList<Lodging> lodgings, IReadOnlyList<Transfer> transfers, string timeZone,
        bool callProviders, CancellationToken ct = default)
    {
        var ordered = days.OrderBy(d => d.Date).ToList();
        await legs.PrefetchAsync(async () =>
        {
            foreach (var day in ordered)
                await DayAsync(day, lodgings, transfers, timeZone, callProviders: false, ct);
        }, ct);
        var result = new List<TripDayDto>(ordered.Count);
        foreach (var day in ordered)
            result.Add(await DayAsync(day, lodgings, transfers, timeZone, callProviders, ct));
        return result;
    }

    public async Task<TripDayDto> DayAsync(TripDay day, IReadOnlyList<Lodging> lodgings, IReadOnlyList<Transfer> transfers, string timeZone, bool callProviders,
        CancellationToken ct = default)
    {
        var stops = day.Stops.OrderBy(s => s.SortOrder).ToList();
        var plan = DayTransfers.For(day, transfers);
        var start = DayAnchors.Start(day, lodgings, plan);
        var end = DayAnchors.End(day, lodgings, plan);
        // Gli orari della giornata sono quelli del posto: anche i mezzi pubblici si cercano nella sua ora.
        var zone = DayZones.For(start, stops, timeZone);
        var planned = await legs.PlanDayAsync(day, stops, Point(start), Point(end), zone, callProviders, ct, plan.StartTime(day));
        return day.ToDto(stops, planned, start, end, plan, zone);
    }

    private static GeoPoint? Point(ResolvedAnchor? a) => a is null ? null : new GeoPoint(a.Latitude, a.Longitude);
}

/// <summary>
/// Fuso della giornata: gli orari del programma sono sempre quelli del luogo in cui si è (dopo un volo Roma–Lisbona,
/// l'ora di Lisbona), quindi il fuso si ricava dalla posizione come per gli spostamenti: quella della partenza della
/// giornata (pernottamento o arrivo di uno spostamento), altrimenti della prima tappa, altrimenti il fuso del viaggio.
/// </summary>
public static class DayZones
{
    public static string For(ResolvedAnchor? start, IReadOnlyList<Stop> orderedStops, string tripZone)
    {
        if (start is not null)
            return TransferService.TimeZoneAt(start.Latitude, start.Longitude, tripZone);
        if (orderedStops.Count > 0)
            return TransferService.TimeZoneAt(orderedStops[0].Location.Y, orderedStops[0].Location.X, tripZone);
        return tripZone;
    }
}

/// <summary>Orari nel formato "HH:mm" usato dall'API.</summary>
public static class Times
{
    public static string Format(TimeOnly time) => time.ToString("HH:mm", CultureInfo.InvariantCulture);

    public static bool TryParse(string? value, out TimeOnly time) =>
        TimeOnly.TryParseExact(value?.Trim(), "HH:mm", CultureInfo.InvariantCulture, DateTimeStyles.None, out time);
}
