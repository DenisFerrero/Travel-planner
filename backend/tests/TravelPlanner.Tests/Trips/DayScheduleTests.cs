using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Tests.Trips;

public class DayScheduleTests
{
    private static int At(int hour, int minute = 0) => hour * 60 + minute;

    [Fact]
    public void Cascade_AddsDurationsFromStartTime()
    {
        var schedule = DaySchedule.Compute(new TimeOnly(9, 0), [(90, null), (30, null), (60, null)]);

        Assert.Equal([At(9), At(10, 30), At(11)], schedule.Select(s => s.ArrivalMinute));
        Assert.Equal([At(10, 30), At(11), At(12)], schedule.Select(s => s.DepartureMinute));
    }

    [Fact]
    public void FixedTime_WaitsWhenEarly()
    {
        var schedule = DaySchedule.Compute(new TimeOnly(9, 0), [(60, null), (120, new TimeOnly(11, 30))]);

        Assert.Equal(At(11, 30), schedule[1].ArrivalMinute);
        Assert.Equal(90, schedule[1].WaitMinutes);
        Assert.Equal(0, schedule[1].LateMinutes);
        Assert.Equal(At(13, 30), schedule[1].DepartureMinute);
    }

    [Fact]
    public void FixedTime_ReportsDelayWhenUnreachable()
    {
        var schedule = DaySchedule.Compute(new TimeOnly(9, 0), [(180, null), (60, new TimeOnly(11, 0)), (30, null)]);

        Assert.Equal(At(12), schedule[1].ArrivalMinute);
        Assert.Equal(60, schedule[1].LateMinutes);
        Assert.Equal(At(13), schedule[2].ArrivalMinute);
    }

    [Fact]
    public void TravelTimes_AreAddedBetweenStops()
    {
        var schedule = DaySchedule.Compute(new TimeOnly(9, 0), [(60, null), (60, null)], [25]);

        Assert.Equal(At(10, 25), schedule[1].ArrivalMinute);
    }

    [Fact]
    public void LongDay_GoesPastMidnight()
    {
        var schedule = DaySchedule.Compute(new TimeOnly(22, 0), [(180, null), (60, new TimeOnly(1, 30))]);

        Assert.Equal(At(25, 30), schedule[1].ArrivalMinute);
        Assert.Equal(30, schedule[1].WaitMinutes);
        Assert.Equal(At(25, 30) + 60, schedule[1].DepartureMinute);
    }
}
