using System.Globalization;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Trips;

public static class TripMappings
{
    public static TripDto ToDto(this Trip trip, TripRole role) => new(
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
        trip.Days.OrderBy(d => d.Date).Select(ToDto).ToList());

    public static TripMemberDto ToDto(this TripMember member) =>
        new(member.UserId, member.User.Email, member.User.DisplayName, member.Role);

    public static TripDayDto ToDto(this TripDay day)
    {
        var stops = day.Stops.OrderBy(s => s.SortOrder).ToList();
        var schedule = DaySchedule.Compute(day.StartTime, stops.Select(s => (s.DurationMinutes, s.FixedTime)).ToList());
        return new TripDayDto(
            day.Id,
            day.Date,
            day.Title,
            day.Notes,
            Times.Format(day.StartTime),
            stops.Select((s, i) => s.ToDto(schedule[i])).ToList());
    }

    private static StopDto ToDto(this Stop stop, ScheduledStop time) => new(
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
        time.LateMinutes);
}

/// <summary>Orari nel formato "HH:mm" usato dall'API.</summary>
public static class Times
{
    public static string Format(TimeOnly time) => time.ToString("HH:mm", CultureInfo.InvariantCulture);

    public static bool TryParse(string? value, out TimeOnly time) =>
        TimeOnly.TryParseExact(value?.Trim(), "HH:mm", CultureInfo.InvariantCulture, DateTimeStyles.None, out time);
}
