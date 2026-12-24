using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Tests.Trips;

public class OpeningHoursTests
{
    [Theory]
    [InlineData("24/7", 23 * 60 + 30, 24 * 60 + 30, OpeningStatus.Open)]
    [InlineData("24/7", 24 * 60 + 30, 25 * 60, OpeningStatus.Open)]
    [InlineData("Mo-Su 18:00-24:00", 23 * 60 + 30, 24 * 60 + 30, OpeningStatus.ClosesDuringVisit)]
    [InlineData("Mo-Su 20:00-02:00", 23 * 60, 25 * 60, OpeningStatus.Open)]
    [InlineData("Mo-Su 20:00-02:00", 24 * 60 + 60, 26 * 60 + 30, OpeningStatus.ClosesDuringVisit)]
    public void Midnight_IsAClosureOnlyIfThePlaceCloses(string hours, int arrival, int departure, OpeningStatus expected) =>
        Assert.Equal(expected, OpeningHours.Parse(hours)!.Check(DayOfWeek.Saturday, arrival, departure).Status);

    private static int At(int h, int m = 0) => h * 60 + m;

    [Theory]
    [InlineData("Tu-Su 09:00-19:00", DayOfWeek.Wednesday, 10, 12, OpeningStatus.Open)]
    [InlineData("Tu-Su 09:00-19:00", DayOfWeek.Monday, 10, 12, OpeningStatus.Closed)]
    [InlineData("Tu-Su 09:00-19:00", DayOfWeek.Sunday, 8, 10, OpeningStatus.BeforeOpening)]
    [InlineData("Tu-Su 09:00-19:00", DayOfWeek.Sunday, 18, 20, OpeningStatus.ClosesDuringVisit)]
    [InlineData("Tu-Su 09:00-19:00", DayOfWeek.Sunday, 19, 20, OpeningStatus.AfterClosing)]
    [InlineData("Mo-Fr 08:30-12:30,14:00-18:00", DayOfWeek.Tuesday, 13, 14, OpeningStatus.BeforeOpening)]
    [InlineData("Mo-Fr 08:30-12:30,14:00-18:00; Sa 09:00-12:00; Su off", DayOfWeek.Sunday, 10, 11, OpeningStatus.Closed)]
    [InlineData("24/7", DayOfWeek.Saturday, 3, 4, OpeningStatus.Open)]
    [InlineData("09:00-18:00", DayOfWeek.Saturday, 9, 18, OpeningStatus.Open)]
    [InlineData("Fr-Mo 10:00-16:00", DayOfWeek.Sunday, 11, 12, OpeningStatus.Open)]
    [InlineData("Fr-Mo 10:00-16:00", DayOfWeek.Wednesday, 11, 12, OpeningStatus.Closed)]
    public void Check(string hours, DayOfWeek day, int from, int to, OpeningStatus expected)
    {
        Assert.Equal(expected, OpeningHours.Parse(hours)!.Check(day, At(from), At(to)).Status);
    }

    [Fact]
    public void OvernightOpening_ContinuesIntoNextDay()
    {
        var bar = OpeningHours.Parse("Mo-Sa 18:00-02:00")!;

        Assert.Equal(OpeningStatus.Open, bar.Check(DayOfWeek.Friday, At(23), At(25, 30)).Status);
        // Domenica all'una: è ancora la serata di sabato.
        Assert.Equal(OpeningStatus.Open, bar.Check(DayOfWeek.Sunday, At(1), At(1, 45)).Status);
        var late = bar.Check(DayOfWeek.Friday, At(25), At(27));
        Assert.Equal(OpeningStatus.ClosesDuringVisit, late.Status);
        Assert.Equal(At(2), late.ClosesAt);
    }

    [Fact]
    public void LaterRuleOverridesDays_AndHolidaysAreIgnored()
    {
        var museum = OpeningHours.Parse("Mo-Su 09:00-19:00; Mo off; PH off")!;

        Assert.Equal(OpeningStatus.Closed, museum.Check(DayOfWeek.Monday, At(10), At(11)).Status);
        var check = museum.Check(DayOfWeek.Saturday, At(8), At(9));
        Assert.Equal(OpeningStatus.BeforeOpening, check.Status);
        Assert.Equal(At(9), check.OpensAt);
        Assert.Equal("09:00–19:00", check.Hours);
    }

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("Jan-Mar Mo-Fr 09:00-17:00")]
    [InlineData("sunrise-sunset")]
    [InlineData("su richiesta")]
    public void Unrecognized_GivesNoRules(string? hours)
    {
        Assert.Null(OpeningHours.Parse(hours));
    }
}
