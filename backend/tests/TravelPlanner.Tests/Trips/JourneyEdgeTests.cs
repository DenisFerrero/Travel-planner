using System.Net;
using System.Net.Http.Json;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Auth;
using TravelPlanner.Application.Exports;
using TravelPlanner.Application.Optimization;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Trips;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Trips;

/// <summary>Casi limite di spostamenti e giornate: mezzanotte, biglietti cambiati, date estreme, ordine proposto.</summary>
public class JourneyEdgeTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static readonly object ElPrat = new { name = "Barcellona El Prat", latitude = 41.2974, longitude = 2.0833 };
    private static readonly object Barajas = new { name = "Madrid Barajas", latitude = 40.4983, longitude = -3.5676 };

    private static async Task<T> Read<T>(HttpResponseMessage response)
    {
        Assert.True(response.IsSuccessStatusCode, $"{(int)response.StatusCode}: {await response.Content.ReadAsStringAsync()}");
        return (await response.Content.ReadFromJsonAsync<T>(ApiJson.Options))!;
    }

    private static Task<TripDto> Read(HttpResponseMessage response) => Read<TripDto>(response);

    private async Task<(HttpClient Anna, UserDto AnnaUser, UserDto BrunoUser, TripDto Trip)> TripAsync(string start = "2027-04-10", string end = "2027-04-12",
        string zone = "Europe/Madrid")
    {
        var (anna, annaUser) = await factory.CreateUserAsync();
        var (_, brunoUser) = await factory.CreateUserAsync();
        var trip = await Read(await anna.PostAsJsonAsync("/api/trips", new { name = "Prova", startDate = start, endDate = end, timeZone = zone }));
        trip = await Read(await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = brunoUser.Email, role = "Editor" }));
        return (anna, annaUser, brunoUser, trip);
    }

    private static Task<HttpResponseMessage> Create(HttpClient client, TripDto trip, params object[] legs) =>
        client.PostAsJsonAsync($"/api/trips/{trip.Id}/journeys", new { id = Guid.NewGuid(), date = trip.StartDate, legs });

    private static object Flight(string date, string departure, string arrivalDate, string arrival, object? from = null, object? to = null, int? delay = null,
        string? checkIn = null) => new
    {
        kind = "Flight", from = from ?? ElPrat, to = to ?? Barajas, departureDate = date, departureTime = departure, arrivalDate, arrivalTime = arrival,
        delayMinutes = delay, checkInUrl = checkIn,
    };

    [Theory]
    [InlineData("01:30", "00:15", "2027-04-11")]
    [InlineData("02:15", "23:45", "2027-04-10")]
    [InlineData("01:30", "23:00", "2027-04-10")]
    public async Task Meeting_AroundMidnight_FallsOnTheClosestDay(string departure, string meeting, string expected)
    {
        var (anna, annaUser, brunoUser, trip) = await TripAsync();
        trip = await Read(await Create(anna, trip,
            new { kind = "Taxi", from = new { name = "Hotel", latitude = 41.383, longitude = 2.176 }, to = ElPrat, passengerIds = new[] { annaUser.Id } },
            new { kind = "Taxi", from = new { name = "Sants", latitude = 41.3793, longitude = 2.1404 }, to = ElPrat, passengerIds = new[] { brunoUser.Id } },
            Flight("2027-04-11", departure, "2027-04-11", "04:00")));
        trip = await Read(await anna.PutAsJsonAsync($"/api/trips/{trip.Id}/journeys/{trip.Journeys[0].Id}", new { meetingTime = meeting }));
        Assert.Equal((expected, meeting), (trip.Journeys[0].MeetingAt!.Date.ToString("yyyy-MM-dd"), trip.Journeys[0].MeetingAt!.Time));
    }

    [Theory]
    [InlineData(null, 0)]
    [InlineData(90, 0)] // l'app rimanda il ritardo che c'era
    [InlineData(20, 20)]
    public async Task RescheduledTicket_ForgetsTheOldDelay(int? sent, int expected)
    {
        var (anna, _, _, trip) = await TripAsync();
        trip = await Read(await Create(anna, trip, Flight("2027-04-11", "15:00", "2027-04-11", "16:25")));
        var url = $"/api/trips/{trip.Id}/journeys/{trip.Journeys[0].Id}/legs/{trip.Journeys[0].Legs[0].Id}";
        await Read(await anna.PutAsJsonAsync($"{url}/delay", new { minutes = 90 }));
        // Stessi orari: il ritardo resta.
        trip = await Read(await anna.PutAsJsonAsync(url, Flight("2027-04-11", "15:00", "2027-04-11", "16:25")));
        Assert.Equal(90, trip.Journeys[0].Legs[0].DelayMinutes);

        trip = await Read(await anna.PutAsJsonAsync(url, Flight("2027-04-12", "09:00", "2027-04-12", "10:25", delay: sent)));
        Assert.Equal(expected, trip.Journeys[0].Legs[0].DelayMinutes);
    }

    [Theory]
    [InlineData("shorten")]
    [InlineData("changeKind")]
    [InlineData("delete")]
    public async Task ParkingReference_NeverPointsToNothing(string how)
    {
        var (anna, _, _, trip) = await TripAsync();
        trip = await Read(await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/journeys",
            new { id = Guid.NewGuid(), date = "2027-04-12", legs = new object[] { new { kind = "ParkingDrop", from = ElPrat } } }));
        var (drop, leg) = (trip.Journeys[0], trip.Journeys[0].Legs[0]);
        await Read(await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/journeys",
            new { id = Guid.NewGuid(), date = "2027-04-10", legs = new object[] { new { kind = "ParkingPickup", from = ElPrat, pairedLegId = leg.Id } } }));
        trip = await Read(how switch
        {
            "shorten" => await anna.PutAsJsonAsync($"/api/trips/{trip.Id}", new { name = "Prova", startDate = "2027-04-10", endDate = "2027-04-11", confirmRemovedDays = true }),
            "changeKind" => await anna.PutAsJsonAsync($"/api/trips/{trip.Id}/journeys/{drop.Id}/legs/{leg.Id}", new { kind = "Other", from = ElPrat }),
            _ => await anna.DeleteAsync($"/api/trips/{trip.Id}/journeys/{drop.Id}/legs/{leg.Id}"),
        });
        Assert.Null(trip.Journeys.SelectMany(j => j.Legs).Single(l => l.Kind == JourneyLegKind.ParkingPickup).PairedLegId);
    }

    [Fact]
    public async Task DeletingTheFirstTicket_MovesTheJourneyToTheNextOne()
    {
        var (anna, _, _, trip) = await TripAsync();
        trip = await Read(await Create(anna, trip, Flight("2027-04-10", "10:00", "2027-04-10", "11:00"), Flight("2027-04-12", "10:00", "2027-04-12", "11:00", Barajas, ElPrat)));
        trip = await Read(await anna.DeleteAsync($"/api/trips/{trip.Id}/journeys/{trip.Journeys[0].Id}/legs/{trip.Journeys[0].Legs[0].Id}"));
        Assert.Equal(new DateOnly(2027, 4, 12), trip.Journeys[0].Date);
    }

    /// <summary>Auckland → Honolulu: si parte il 10 mattina e si arriva il 9 sera.</summary>
    [Fact]
    public async Task CrossingTheDateLine_TheDayStillStartsInTheMorning_AndTheReturnIsAccepted()
    {
        var (anna, _, _, trip) = await TripAsync("2027-04-09", "2027-04-12", "Pacific/Auckland");
        var auckland = new { name = "Auckland", latitude = -37.0082, longitude = 174.785 };
        var honolulu = new { name = "Honolulu", latitude = 21.3245, longitude = -157.9251 };
        await Read(await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[1].Id}/stops", new { name = "Museo", latitude = -36.86, longitude = 174.77 }));
        trip = await Read(await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[1].Id}/stops", new { name = "Waikiki", latitude = 21.27, longitude = -157.82 }));
        trip = await Read(await Create(anna, trip, Flight("2027-04-10", "14:00", "2027-04-10", "01:00", auckland, honolulu)));
        var journey = trip.Journeys[0];
        trip = await Read(await anna.PutAsJsonAsync($"/api/trips/{trip.Id}/journeys/{journey.Id}/legs/{journey.Legs[0].Id}",
            Flight("2027-04-10", "09:30", "2027-04-09", "19:00", auckland, honolulu)));
        trip = await Read(await anna.PutAsJsonAsync($"/api/trips/{trip.Id}/journeys/{journey.Id}/placement", new { dayId = trip.Days[1].Id, afterStopId = trip.Days[1].Stops[0].Id }));
        Assert.True(trip.Days[1].Stops[1].ArrivalMinute >= 9 * 60, $"{trip.Days[1].Stops[1].ArrivalMinute}");

        trip = await Read(await Create(anna, trip, Flight("2027-04-11", "20:00", "2027-04-12", "21:00", honolulu, auckland)));
        var there = trip.Journeys.Single(j => j.Id != journey.Id);
        await Read(await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/journeys/{there.Id}/reverse",
            new { date = "2027-04-12", departureTime = "08:00", arrivalDate = "2027-04-11", arrivalTime = "19:00" }));
    }

    [Fact]
    public async Task FixedTimeAfterMidnight_IsTheFollowingNight()
    {
        var (anna, _, _, trip) = await TripAsync();
        var url = $"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/stops";
        await Read(await anna.PostAsJsonAsync(url, new { name = "Cena", latitude = 41.38, longitude = 2.17, fixedTime = "21:00", durationMinutes = 120 }));
        trip = await Read(await anna.PostAsJsonAsync(url, new { name = "Concerto", latitude = 41.38, longitude = 2.171, fixedTime = "00:30", durationMinutes = 60 }));
        Assert.Equal((1470, 0), (trip.Days[0].Stops[1].ArrivalMinute, trip.Days[0].Stops[1].LateMinutes));
    }

    [Fact]
    public async Task CheckInLink_MustBeHttps()
    {
        var (anna, _, _, trip) = await TripAsync();
        Assert.Equal(HttpStatusCode.BadRequest, (await Create(anna, trip, Flight("2027-04-11", "15:00", "2027-04-11", "16:25", checkIn: "http://example.com"))).StatusCode);
        await Read(await Create(anna, trip, Flight("2027-04-11", "15:00", "2027-04-11", "16:25", checkIn: "https://example.com/checkin")));
    }

    [Theory]
    [InlineData("0001-01-01", "0001-01-02", false)]
    [InlineData("9999-12-30", "9999-12-31", false)]
    [InlineData("1950-01-01", "1950-01-02", true)]
    [InlineData("2100-12-30", "2100-12-31", true)]
    public async Task ExtremeDates_AreRejected_AndTheEdgesWork(string start, string end, bool accepted)
    {
        var (anna, _) = await factory.CreateUserAsync();
        var created = await anna.PostAsJsonAsync("/api/trips", new { name = "Estremo", startDate = start, endDate = end });
        Assert.Equal(accepted ? HttpStatusCode.Created : HttpStatusCode.BadRequest, created.StatusCode);
        if (accepted)
            return;
        var trip = await Read(await anna.PostAsJsonAsync("/api/trips", new { name = "Vero", startDate = "2027-04-10", endDate = "2027-04-10" }));
        Assert.Equal(HttpStatusCode.BadRequest, (await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/copy", new { startDate = start })).StatusCode);
    }

    [Fact]
    public async Task AnUnreadableTrip_DoesNotBreakTheOthersInTheCalendar()
    {
        var (anna, _) = await factory.CreateUserAsync();
        var broken = await Read(await anna.PostAsJsonAsync("/api/trips", new { name = "Rotto", startDate = "2027-04-10", endDate = "2027-04-10" }));
        var good = await Read(await anna.PostAsJsonAsync("/api/trips", new { name = "Buono", startDate = "2027-05-10", endDate = "2027-05-10" }));
        await Read(await anna.PostAsJsonAsync($"/api/trips/{good.Id}/days/{good.Days[0].Id}/stops", new { name = "Tappa buona", latitude = 41.38, longitude = 2.17 }));
        await Read(await anna.PostAsJsonAsync($"/api/trips/{broken.Id}/days/{broken.Days[0].Id}/stops", new { name = "Tappa rotta", latitude = 41.38, longitude = 2.17 }));
        using (var scope = factory.Services.CreateScope())
        {
            // Una data salvata prima del limite.
            var db = scope.ServiceProvider.GetRequiredService<IAppDbContext>();
            await db.TripDays.Where(d => d.TripId == broken.Id).ExecuteUpdateAsync(s => s.SetProperty(d => d.Date, DateOnly.MinValue));
        }
        var feed = await Read<CalendarFeedDto>(await anna.PostAsync("/api/me/calendar", null));
        var calendar = await factory.CreateClient().GetAsync(feed.Url);
        Assert.Equal(HttpStatusCode.OK, calendar.StatusCode);
        Assert.Contains("Tappa buona", await calendar.Content.ReadAsStringAsync());
    }

    /// <summary>L'ordine che cammina meno finisce dopo la partenza del treno: non va proposto.</summary>
    [Theory]
    [InlineData("14:10")]
    [InlineData("20:00")]
    public async Task ProposedOrder_NeverMissesTheTrain(string departure)
    {
        var (anna, _, _, trip) = await TripAsync(zone: "Europe/Rome");
        var day = trip.Days[0].Id;
        await Read(await anna.PatchAsJsonAsync($"/api/trips/{trip.Id}/days/{day}",
            new { startTime = "09:00", start = new { kind = "Custom", name = "Hotel", latitude = 45.0600, longitude = 7.6600 } }));
        foreach (var (name, lat, minutes, at) in new (string, double, int, string?)[] { ("A", 45.0807, 30, null), ("B", 45.0808, 30, null), ("Pranzo", 45.0602, 30, "12:00") })
            await Read(await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{day}/stops", new { name, latitude = lat, longitude = 7.6600, durationMinutes = minutes, fixedTime = at }));
        trip = await Read(await Create(anna, trip, new
        {
            kind = "Train", from = new { name = "Stazione", latitude = 45.1014, longitude = 7.6600 }, to = new { name = "Milano", latitude = 45.4860, longitude = 9.2040 },
            departureDate = "2027-04-10", departureTime = departure, arrivalDate = "2027-04-10", arrivalTime = "21:30",
        }));
        Assert.Equal(0, trip.Days[0].Journeys![0].LateMinutes);
        var proposal = await Read<OptimizationDto>(await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{day}/optimize", new { }));
        trip = await Read(await anna.PutAsJsonAsync($"/api/trips/{trip.Id}/days/{day}/order", new { stopIds = proposal.Proposed.Stops.Select(s => s.Id) }));
        Assert.Equal(0, trip.Days[0].Journeys![0].LateMinutes);
    }
}
