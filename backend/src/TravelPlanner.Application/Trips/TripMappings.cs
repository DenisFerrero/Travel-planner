using System.Globalization;
using TravelPlanner.Application.Routing;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Trips;

public static class TripMappings
{
    public static TripDto ToDto(this Trip trip, TripRole role, List<TripDayDto> days) => new(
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
        days);

    public static TripMemberDto ToDto(this TripMember member) =>
        new(member.UserId, member.User.Email, member.User.DisplayName, member.Role);

    /// <param name="legs">Tratta per arrivare a ciascuna tappa (la prima non ne ha), allineata alle tappe ordinate.</param>
    public static TripDayDto ToDto(this TripDay day, IReadOnlyList<Stop> orderedStops, IReadOnlyList<LegDto?> legs)
    {
        var travel = legs.Skip(1).Select(l => l?.DurationMinutes ?? 0).ToList();
        var schedule = DaySchedule.Compute(day.StartTime, orderedStops.Select(s => (s.DurationMinutes, s.FixedTime)).ToList(), travel);
        return new TripDayDto(
            day.Id,
            day.Date,
            day.Title,
            day.Notes,
            Times.Format(day.StartTime),
            day.DefaultMode,
            orderedStops.Select((s, i) => s.ToDto(schedule[i], legs[i], Opening(s, day.Date, schedule[i]))).ToList());
    }

    private static OpeningDto? Opening(Stop stop, DateOnly date, ScheduledStop time)
    {
        if (OpeningHours.Parse(stop.OpeningHours) is not { } hours)
            return null;
        var check = hours.Check(date.DayOfWeek, time.ArrivalMinute, time.DepartureMinute);
        var status = check.Status switch
        {
            OpeningStatus.Open => "open",
            OpeningStatus.Closed => "closed",
            OpeningStatus.BeforeOpening => "beforeOpening",
            OpeningStatus.ClosesDuringVisit => "closesDuringVisit",
            _ => "afterClosing",
        };
        return new OpeningDto(status, check.Hours, check.OpensAt, check.ClosesAt);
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
        opening);
}

/// <summary>Costruisce i DTO di viaggi e giornate calcolando le tratte.</summary>
public class TripDtoBuilder(LegPlanner legs)
{
    public async Task<TripDto> BuildAsync(Trip trip, TripRole role, bool callProviders, CancellationToken ct = default)
    {
        var days = new List<TripDayDto>();
        foreach (var day in trip.Days.OrderBy(d => d.Date))
            days.Add(await DayAsync(day, trip.TimeZone, callProviders, ct));
        return trip.ToDto(role, days);
    }

    public async Task<TripDayDto> DayAsync(TripDay day, string timeZone, bool callProviders, CancellationToken ct = default)
    {
        var stops = day.Stops.OrderBy(s => s.SortOrder).ToList();
        var planned = await legs.PlanDayAsync(day, stops, timeZone, callProviders, ct);
        return day.ToDto(stops, planned);
    }
}

/// <summary>Orari nel formato "HH:mm" usato dall'API.</summary>
public static class Times
{
    public static string Format(TimeOnly time) => time.ToString("HH:mm", CultureInfo.InvariantCulture);

    public static bool TryParse(string? value, out TimeOnly time) =>
        TimeOnly.TryParseExact(value?.Trim(), "HH:mm", CultureInfo.InvariantCulture, DateTimeStyles.None, out time);
}
