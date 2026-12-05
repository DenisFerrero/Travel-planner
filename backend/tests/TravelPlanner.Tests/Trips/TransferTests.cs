using System.Net;
using System.Net.Http.Json;
using NetTopologySuite.Geometries;
using TravelPlanner.Application.Exports;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Trips;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Trips;

public class DayTransfersTests
{
    private static readonly DateOnly D10 = new(2027, 4, 10);

    private static Transfer Transfer(TransferKind kind, DateOnly departureDate, string departure, DateOnly arrivalDate, string arrival) => new()
    {
        Kind = kind,
        FromName = "Da",
        FromLocation = new Point(12.25, 41.80) { SRID = 4326 },
        ToName = "A",
        ToLocation = new Point(-9.13, 38.77) { SRID = 4326 },
        DepartureDate = departureDate,
        DepartureTime = TimeOnly.Parse(departure),
        DepartureTimeZone = "Europe/Rome",
        ArrivalDate = arrivalDate,
        ArrivalTime = TimeOnly.Parse(arrival),
        ArrivalTimeZone = "Europe/Lisbon",
    };

    [Fact]
    public void EveningFlight_EndsTheDay_AndCheckInComesFirst()
    {
        var day = new TripDay { Date = D10 };
        var plan = DayTransfers.For(day, [Transfer(TransferKind.Flight, D10, "18:00", D10, "19:35")]);

        var outbound = Assert.Single(plan.Transfers);
        Assert.False(outbound.Arrival);
        Assert.Null(plan.Inbound);
        Assert.Equal(18 * 60, outbound.DepartureMinute);
        // Due ore prima per i controlli in aeroporto.
        Assert.Equal(16 * 60, plan.LatestEnd);
        Assert.True(plan.EndsAtTransfer(day));
        Assert.Equal(day.StartTime, plan.StartTime(day));
    }

    [Fact]
    public void EarlyFlight_StartsTheDay_AfterLeavingTheAirport()
    {
        var day = new TripDay { Date = D10, StartTime = new TimeOnly(9, 0) };
        var plan = DayTransfers.For(day, [Transfer(TransferKind.Flight, D10, "07:00", D10, "08:50")]);

        Assert.True(Assert.Single(plan.Transfers).Arrival);
        Assert.Null(plan.Outbound);
        Assert.Equal(8 * 60 + 50 + 30, plan.EarliestStart);
        Assert.Equal(new TimeOnly(9, 20), plan.StartTime(day));
    }

    [Fact]
    public void NightTrain_EndsOneDay_AndStartsTheNext()
    {
        var train = Transfer(TransferKind.Train, D10, "20:00", D10.AddDays(1), "09:30");
        var first = new TripDay { Date = D10 };
        var second = new TripDay { Date = D10.AddDays(1) };

        Assert.Same(train, DayTransfers.For(first, [train]).Outbound!.Transfer);
        var plan = DayTransfers.For(second, [train]);
        Assert.Equal(-4 * 60, plan.Inbound!.DepartureMinute);
        Assert.Equal(9 * 60 + 30, plan.Inbound.ArrivalMinute);
        Assert.Equal(new TimeOnly(9, 30), plan.StartTime(second));
        Assert.Empty(DayTransfers.For(new TripDay { Date = D10.AddDays(2) }, [train]).Transfers);
    }

    [Fact]
    public void ChosenAnchors_WinOverTheTransfer()
    {
        var day = new TripDay { Date = D10.AddDays(1), StartAnchor = new DayAnchor(AnchorKind.None) };
        var plan = DayTransfers.For(day, [Transfer(TransferKind.Train, D10, "20:00", D10.AddDays(1), "09:30")]);

        Assert.False(plan.StartsFromTransfer(day));
        Assert.Equal(day.StartTime, plan.StartTime(day));
        Assert.Null(DayAnchors.Start(day, [], plan));
    }

    [Fact]
    public void Duration_CountsTheTimeZones()
    {
        // 18:00 a Roma (UTC+2) e 19:35 a Lisbona (UTC+1): 2 ore e 35 minuti, non 1 e 35.
        Assert.Equal(155, Transfer(TransferKind.Flight, D10, "18:00", D10, "19:35").DurationMinutes);
    }
}

public class TransferTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static async Task<TripDto> Read(HttpResponseMessage response)
    {
        Assert.True(response.IsSuccessStatusCode, await response.Content.ReadAsStringAsync());
        return (await response.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
    }

    private static readonly object Fiumicino = new { name = "Roma Fiumicino", latitude = 41.8003, longitude = 12.2389 };
    private static readonly object Lisbon = new { name = "Lisbona Humberto Delgado", latitude = 38.7742, longitude = -9.1342 };

    /// <summary>Viaggio Roma–Lisbona dal 10 al 12 aprile 2027 con un'altra partecipante.</summary>
    private async Task<(HttpClient Owner, HttpClient Other, Guid OtherId, TripDto Trip)> TripAsync(string role = "Editor")
    {
        var (owner, _) = await factory.CreateUserAsync();
        var (other, otherUser) = await factory.CreateUserAsync();
        var trip = await Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Roma e Lisbona", startDate = "2027-04-10", endDate = "2027-04-12" }));
        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = otherUser.Email, role }));
        return (owner, other, otherUser.Id, trip);
    }

    private static object Flight(Guid? id = null, string departureTime = "18:00", string arrivalTime = "19:35", string? bookingCode = "X7K2PQ", long? baseVersion = null) => new
    {
        id,
        kind = "Flight",
        from = Fiumicino,
        to = Lisbon,
        departureDate = "2027-04-11",
        departureTime,
        arrivalDate = "2027-04-11",
        arrivalTime,
        carrier = "TAP",
        number = "TP 841",
        bookingCode,
        seats = "12A, 12B",
        baseVersion,
    };

    [Fact]
    public async Task Flight_TakesTheTimeZonesOfItsPlaces_AndEndsTheDayAtTheAirport()
    {
        var (owner, _, _, trip) = await TripAsync();
        var day = trip.Days[1];
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{day.Id}/stops", new { name = "Colosseo", latitude = 41.8902, longitude = 12.4922, durationMinutes = 120 }));

        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/transfers", Flight()));

        var flight = Assert.Single(trip.Transfers);
        Assert.Equal(("Europe/Rome", "Europe/Lisbon"), (flight.DepartureTimeZone, flight.ArrivalTimeZone));
        Assert.Equal(new DateTimeOffset(2027, 4, 11, 16, 0, 0, TimeSpan.Zero), flight.DepartureAt);
        Assert.Equal(155, flight.DurationMinutes);
        day = trip.Days[1];
        var dayTransfer = Assert.Single(day.Transfers!);
        Assert.False(dayTransfer.Arrival);
        Assert.Equal(flight.Id, day.End!.TransferId);
        Assert.Equal("Roma Fiumicino", day.End.Name);
        Assert.Equal(16 * 60, day.LatestEndMinute);
        Assert.Empty(trip.Days[0].Transfers!);
        Assert.Empty(trip.Days[2].Transfers!);
    }

    [Fact]
    public async Task LongVisitBeforeTheFlight_EndsLate()
    {
        var (owner, _, _, trip) = await TripAsync();
        var day = trip.Days[1];
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{day.Id}/stops", new { name = "Musei Vaticani", latitude = 41.9065, longitude = 12.4536, durationMinutes = 480 }));

        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/transfers", Flight(departureTime: "15:00", arrivalTime: "16:35")));

        day = trip.Days[1];
        Assert.Equal(13 * 60, day.LatestEndMinute);
        Assert.True(day.End!.Minute > day.LatestEndMinute, $"fine {day.End.Minute}");
    }

    [Fact]
    public async Task NightTrain_ArrivesTheNextDay_AndTheDayStartsWhenItArrives()
    {
        var (owner, _, _, trip) = await TripAsync();
        var next = trip.Days[2];
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{next.Id}/stops", new { name = "Torre Eiffel", latitude = 48.8584, longitude = 2.2945 }));

        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/transfers", new
        {
            kind = "Train",
            from = new { name = "Roma Termini", latitude = 41.9010, longitude = 12.5016 },
            to = new { name = "Paris Gare de Lyon", latitude = 48.8443, longitude = 2.3743 },
            departureDate = "2027-04-11",
            departureTime = "20:00",
            arrivalDate = "2027-04-12",
            arrivalTime = "09:30",
        }));

        var train = Assert.Single(trip.Transfers);
        Assert.Equal("Europe/Paris", train.ArrivalTimeZone);
        Assert.Equal(13 * 60 + 30, train.DurationMinutes);
        Assert.Equal(train.Id, trip.Days[1].End!.TransferId);
        next = trip.Days[2];
        Assert.True(Assert.Single(next.Transfers!).Arrival);
        Assert.Equal("Paris Gare de Lyon", next.Start!.Name);
        Assert.Equal(train.Id, next.Start.TransferId);
        Assert.Equal(9 * 60 + 30, next.Start.Minute);
        Assert.Equal(9 * 60 + 30, next.EarliestStartMinute);
        Assert.True(next.Stops[0].ArrivalMinute > 9 * 60 + 30);
        // L'ora scelta resta quella: vale di nuovo se lo spostamento sparisce.
        Assert.Equal("09:00", next.StartTime);

        trip = await Read(await owner.DeleteAsync($"/api/trips/{trip.Id}/transfers/{train.Id}"));
        Assert.Null(trip.Days[2].Start);
        Assert.Equal(9 * 60, trip.Days[2].Stops[0].ArrivalMinute);
    }

    [Fact]
    public async Task ArrivalBeforeDeparture_InRealTime_IsRejected()
    {
        var (owner, _, _, trip) = await TripAsync();
        // Lisbona 18:00 (UTC+1) → Roma 18:30 (UTC+2): in realtà si arriverebbe prima di partire.
        var response = await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/transfers", new
        {
            kind = "Flight",
            from = Lisbon,
            to = Fiumicino,
            departureDate = "2027-04-11",
            departureTime = "18:00",
            arrivalDate = "2027-04-11",
            arrivalTime = "18:30",
        });
        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        Assert.Contains("arrivalTime", await response.Content.ReadAsStringAsync());

        response = await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/transfers", new { kind = "Bus", from = Lisbon, to = Fiumicino, departureDate = "2027-05-01", departureTime = "08:00", arrivalDate = "2027-05-01", arrivalTime = "09:00" });
        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        Assert.Contains("departureDate", await response.Content.ReadAsStringAsync());
    }

    [Fact]
    public async Task Viewers_CannotAddTransfers()
    {
        var (_, viewer, _, trip) = await TripAsync("Viewer");
        Assert.Equal(HttpStatusCode.Forbidden, (await viewer.PostAsJsonAsync($"/api/trips/{trip.Id}/transfers", Flight())).StatusCode);
        var (stranger, _) = await factory.CreateUserAsync();
        Assert.Equal(HttpStatusCode.NotFound, (await stranger.PostAsJsonAsync($"/api/trips/{trip.Id}/transfers", Flight())).StatusCode);
    }

    [Fact]
    public async Task OfflineRetry_DoesNotDuplicate_ConflictsAreReported_AndPassengersAreMembers()
    {
        var (owner, editor, editorId, trip) = await TripAsync();
        var url = $"/api/trips/{trip.Id}/transfers";
        var id = Guid.NewGuid();
        trip = await Read(await editor.PostAsJsonAsync(url, Flight(id)));
        trip = await Read(await editor.PostAsJsonAsync(url, Flight(id)));
        Assert.Equal(id, Assert.Single(trip.Transfers).Id);
        Assert.Empty(trip.Transfers[0].PassengerIds);
        var seen = trip.Version;

        await Read(await owner.PutAsJsonAsync($"{url}/{id}", Flight(departureTime: "18:30", arrivalTime: "20:05", baseVersion: seen)));
        var stale = await editor.PutAsJsonAsync($"{url}/{id}", Flight(departureTime: "19:00", arrivalTime: "20:35", baseVersion: seen));
        Assert.Equal(HttpStatusCode.Conflict, stale.StatusCode);

        var (_, stranger) = await factory.CreateUserAsync();
        var invalid = await owner.PutAsJsonAsync($"{url}/{id}", new { kind = "Flight", from = Fiumicino, to = Lisbon, departureDate = "2027-04-11", departureTime = "18:00",
            arrivalDate = "2027-04-11", arrivalTime = "19:35", passengerIds = new[] { stranger.Id } });
        Assert.Equal(HttpStatusCode.BadRequest, invalid.StatusCode);
        trip = await Read(await owner.PutAsJsonAsync($"{url}/{id}", new { kind = "Flight", from = Fiumicino, to = Lisbon, departureDate = "2027-04-11", departureTime = "18:00",
            arrivalDate = "2027-04-11", arrivalTime = "19:35", passengerIds = new[] { editorId } }));
        Assert.Equal([editorId], trip.Transfers[0].PassengerIds);
    }

    [Fact]
    public async Task MovingTheTrip_MovesTheTransfers_AndCopiesLeaveTheBookingBehind()
    {
        var (owner, _, _, trip) = await TripAsync();
        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/transfers", Flight()));

        trip = await Read(await owner.PutAsJsonAsync($"/api/trips/{trip.Id}", new { name = trip.Name, startDate = "2027-04-17", endDate = "2027-04-19" }));
        var flight = Assert.Single(trip.Transfers);
        Assert.Equal((new DateOnly(2027, 4, 18), "18:00"), (flight.DepartureDate, flight.DepartureTime));
        Assert.Equal(flight.Id, trip.Days[1].End!.TransferId);

        var copy = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/copy", new { name = "Di nuovo a Lisbona", startDate = "2028-04-10" }));
        var copied = Assert.Single(copy.Transfers);
        Assert.Equal((new DateOnly(2028, 4, 11), "TP 841"), (copied.DepartureDate, copied.Number));
        Assert.Null(copied.BookingCode);
        Assert.Null(copied.Seats);
        Assert.Equal(copied.Id, copy.Days[1].End!.TransferId);

        // Accorciando il viaggio prima della partenza lo spostamento si toglie, solo confermando.
        Assert.Equal(HttpStatusCode.BadRequest,
            (await owner.PutAsJsonAsync($"/api/trips/{trip.Id}", new { name = trip.Name, startDate = "2027-04-17", endDate = "2027-04-17" })).StatusCode);
        trip = await Read(await owner.PutAsJsonAsync($"/api/trips/{trip.Id}", new { name = trip.Name, startDate = "2027-04-17", endDate = "2027-04-17", confirmRemovedDays = true }));
        Assert.Empty(trip.Transfers);
    }

    [Fact]
    public async Task Calendar_HasTheFlightInRealTime()
    {
        var (owner, _, _, trip) = await TripAsync();
        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/transfers", Flight()));
        var link = await owner.PostAsync($"/api/trips/{trip.Id}/export/ics/link", null);
        var url = (await link.Content.ReadFromJsonAsync<ExportLinkDto>(ApiJson.Options))!.Url;

        var ics = (await factory.CreateClient().GetStringAsync(url)).Replace("\r\n ", "");
        // 18:00 a Roma (UTC+2) → 19:35 a Lisbona (UTC+1).
        Assert.Contains("DTSTART:20270411T160000Z\r\nDTEND:20270411T183500Z\r\nSUMMARY:Volo TP 841 · Roma Fiumicino → Lisbona Humberto Delgado", ics);
        Assert.Contains("Prenotazione: X7K2PQ", ics);

        var pdf = await factory.CreateClient().GetByteArrayAsync(await PdfUrlAsync(owner, trip.Id));
        Assert.Equal("%PDF", System.Text.Encoding.ASCII.GetString(pdf, 0, 4));
    }

    private static async Task<string> PdfUrlAsync(HttpClient client, Guid tripId)
    {
        var response = await client.PostAsync($"/api/trips/{tripId}/export/pdf/link", null);
        return (await response.Content.ReadFromJsonAsync<ExportLinkDto>(ApiJson.Options))!.Url;
    }

    [Fact]
    public void Schedule_ShowsTheOffsetsOnlyWhenTheyDiffer()
    {
        var texts = ExportTexts.Italian;
        var flight = new TransferDto(Guid.NewGuid(), TransferKind.Flight, new("Roma", 41.8, 12.2, null), new("Lisbona", 38.7, -9.1, null),
            new DateOnly(2027, 4, 11), "23:30", "Europe/Rome", new DateOnly(2027, 4, 12), "01:05", "Europe/Lisbon",
            new DateTimeOffset(2027, 4, 11, 23, 30, 0, TimeSpan.FromHours(2)), new DateTimeOffset(2027, 4, 12, 1, 5, 0, TimeSpan.FromHours(1)),
            155, 120, 30, null, "TP 843", null, null, null, []);
        Assert.Equal("23:30 (UTC+2) → 01:05 (+1) (UTC+1)", texts.Schedule(flight));
        Assert.Equal("Volo TP 843 · Roma → Lisbona", texts.Route(flight));
    }
}
