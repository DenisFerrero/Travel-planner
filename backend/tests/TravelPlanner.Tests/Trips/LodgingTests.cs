using System.Net;
using System.Net.Http.Json;
using NetTopologySuite.Geometries;
using TravelPlanner.Application.Optimization;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Trips;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Trips;

public class DayAnchorsTests
{
    private static readonly DateOnly D10 = new(2027, 4, 10);

    private static Lodging Lodging(string name, DateOnly checkIn, int nights) =>
        new() { Name = name, Location = new Point(7.68, 45.06) { SRID = 4326 }, CheckIn = checkIn, Nights = nights };

    private static TripDay Day(int offset) => new() { Date = D10.AddDays(offset) };

    [Fact]
    public void SuggestedPoints_FollowTheNights()
    {
        // Hotel A per le notti del 10 e dell'11, B per quella del 12; il viaggio finisce il 13.
        var a = Lodging("A", D10, 2);
        var b = Lodging("B", D10.AddDays(2), 1);
        List<Lodging> lodgings = [a, b];

        string? Start(int offset) => DayAnchors.Start(Day(offset), lodgings)?.Name;
        string? End(int offset) => DayAnchors.End(Day(offset), lodgings)?.Name;

        // Il primo giorno si parte dall'alloggio della sera stessa.
        Assert.Equal(("A", "A"), (Start(0), End(0)));
        Assert.Equal(("A", "A"), (Start(1), End(1)));
        Assert.Equal(("A", "B"), (Start(2), End(2)));
        Assert.Equal(("B", null), (Start(3), End(3)));
        Assert.True(DayAnchors.Start(Day(1), lodgings)!.Suggested);
    }

    [Fact]
    public void Settings_OverrideTheSuggestion()
    {
        var a = Lodging("A", D10, 3);
        var b = Lodging("B", D10.AddDays(-1), 1);
        var day = Day(1);

        day.StartAnchor = new DayAnchor(AnchorKind.Custom, Name: "Area di sosta", Latitude: 44.9, Longitude: 7.1);
        day.EndAnchor = new DayAnchor(AnchorKind.None);
        var start = DayAnchors.Start(day, [a, b])!;
        Assert.Equal(("Area di sosta", false), (start.Name, start.Suggested));
        Assert.Null(DayAnchors.End(day, [a, b]));

        day.StartAnchor = new DayAnchor(AnchorKind.Lodging, b.Id);
        Assert.Equal("B", DayAnchors.Start(day, [a, b])!.Name);
        // Pernottamento eliminato: si torna al consigliato.
        Assert.Equal("A", DayAnchors.Start(day, [a])!.Name);
    }
}

public class LodgingApiTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static async Task<TripDto> Read(HttpResponseMessage response)
    {
        Assert.True(response.IsSuccessStatusCode, await response.Content.ReadAsStringAsync());
        return (await response.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
    }

    /// <summary>Tre giorni a Torino, due tappe il primo giorno.</summary>
    private static async Task<TripDto> CreateTripAsync(HttpClient client)
    {
        var trip = await Read(await client.PostAsJsonAsync("/api/trips", new { name = "Torino con hotel", startDate = "2027-04-10", endDate = "2027-04-12" }));
        var dayId = trip.Days[0].Id;
        await client.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{dayId}/stops", new { name = "Museo Egizio", latitude = 45.0684, longitude = 7.6843, durationMinutes = 90 });
        return await Read(await client.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{dayId}/stops", new { name = "Mole Antonelliana", latitude = 45.0690, longitude = 7.6933, durationMinutes = 60 }));
    }

    private static Task<HttpResponseMessage> AddLodging(HttpClient client, TripDto trip, string name, string checkIn, int nights, double lat = 45.0625, double lon = 7.6786) =>
        client.PostAsJsonAsync($"/api/trips/{trip.Id}/lodgings", new { name, latitude = lat, longitude = lon, checkIn, nights });

    [Fact]
    public async Task Lodging_BecomesStartAndEndOfTheDays()
    {
        var client = await factory.CreateUserClientAsync();
        var trip = await CreateTripAsync(client);
        var withoutHotel = trip.Days[0];
        Assert.Null(withoutHotel.Start);
        Assert.Null(withoutHotel.Stops[0].Leg);

        trip = await Read(await AddLodging(client, trip, "Hotel Porta Nuova", "2027-04-10", 2));
        trip = await Read(await AddLodging(client, trip, "Agriturismo Langhe", "2027-04-12", 1, 44.70, 8.03));

        var lodging = Assert.Single(trip.Lodgings, l => l.Name == "Hotel Porta Nuova");
        Assert.Equal(new DateOnly(2027, 4, 12), lodging.CheckOut);
        var day = trip.Days[0];
        Assert.Equal("Hotel Porta Nuova", day.Start!.Name);
        Assert.True(day.Start.Suggested);
        Assert.Equal(AnchorKind.Auto, day.StartSetting.Kind);
        // Dall'hotel alla prima tappa e ritorno: gli orari si spostano.
        Assert.NotNull(day.Stops[0].Leg);
        Assert.True(day.Stops[0].ArrivalMinute > 9 * 60);
        Assert.NotNull(day.End!.Leg);
        Assert.Equal(day.Stops[^1].DepartureMinute + day.End.Leg!.DurationMinutes, day.End.Minute);
        // Giornata di trasferimento senza tappe: dall'hotel di Torino all'agriturismo.
        var transfer = trip.Days[2];
        Assert.Equal(("Hotel Porta Nuova", "Agriturismo Langhe"), (transfer.Start!.Name, transfer.End!.Name));
        Assert.True(transfer.End.Leg!.DistanceMeters > 50_000);

        var changes = await client.GetFromJsonAsync<TripChangesDto>($"/api/trips/{trip.Id}/changes", ApiJson.Options);
        Assert.Contains(changes!.Changes, c => c.Entity == "lodging");
    }

    [Fact]
    public async Task Validation_AndPermissions()
    {
        var (client, _) = await factory.CreateUserAsync();
        var trip = await CreateTripAsync(client);
        await Read(await AddLodging(client, trip, "Hotel", "2027-04-10", 2));

        var overlap = await AddLodging(client, trip, "Altro", "2027-04-11", 1);
        Assert.Equal(HttpStatusCode.BadRequest, overlap.StatusCode);
        Assert.Contains("sovrappongono", await overlap.Content.ReadAsStringAsync());
        Assert.Equal(HttpStatusCode.BadRequest, (await AddLodging(client, trip, "Troppo presto", "2027-04-01", 1)).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await AddLodging(client, trip, "Troppe notti", "2027-04-12", 3)).StatusCode);
        // La sera prima del viaggio si può già dormire in zona.
        await Read(await AddLodging(client, trip, "Arrivo la sera prima", "2027-04-09", 1));

        var (viewer, viewerUser) = await factory.CreateUserAsync();
        await client.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = viewerUser.Email, role = "Viewer" });
        Assert.Equal(HttpStatusCode.Forbidden, (await AddLodging(viewer, trip, "Mio", "2027-04-12", 1)).StatusCode);
    }

    [Fact]
    public async Task DaySettings_CustomNoneAndDeletedLodging()
    {
        var client = await factory.CreateUserClientAsync();
        var trip = await CreateTripAsync(client);
        trip = await Read(await AddLodging(client, trip, "Hotel", "2027-04-10", 2));
        var hotel = trip.Lodgings[0];
        var day = trip.Days[0];
        var dayUrl = $"/api/trips/{trip.Id}/days/{day.Id}";
        await client.PutAsJsonAsync($"/api/trips/{trip.Id}/stops/{day.Stops[0].Id}/leg", new { via = new[] { new { latitude = 45.066, longitude = 7.682 } } });

        trip = await Read(await client.PatchAsJsonAsync(dayUrl, new
        {
            startTime = "08:30",
            start = new { kind = "Custom", name = "Camper Parco Valentino", latitude = 45.0540, longitude = 7.6850 },
            end = new { kind = "None" },
        }));
        day = trip.Days[0];
        Assert.Equal(("Camper Parco Valentino", false), (day.Start!.Name, day.Start.Suggested));
        Assert.Null(day.End);
        // Partenza spostata: il percorso scelto verso la prima tappa non vale più.
        Assert.Empty(day.Stops[0].Leg!.Via);

        trip = await Read(await client.PatchAsJsonAsync(dayUrl, new { startTime = "08:30", end = new { kind = "Lodging", lodgingId = hotel.Id } }));
        Assert.Equal((AnchorKind.Custom, AnchorKind.Lodging), (trip.Days[0].StartSetting.Kind, trip.Days[0].EndSetting.Kind));

        var invalid = await client.PatchAsJsonAsync(dayUrl, new { startTime = "08:30", start = new { kind = "Lodging", lodgingId = Guid.NewGuid() } });
        Assert.Equal(HttpStatusCode.BadRequest, invalid.StatusCode);

        var deleted = await client.DeleteAsync($"/api/trips/{trip.Id}/lodgings/{hotel.Id}");
        trip = await Read(deleted);
        Assert.Empty(trip.Lodgings);
        Assert.Equal(AnchorKind.Auto, trip.Days[0].EndSetting.Kind);
        Assert.Null(trip.Days[0].End);
    }

    [Fact]
    public async Task UpdateLodging_AndShiftingTheTrip()
    {
        var client = await factory.CreateUserClientAsync();
        var trip = await CreateTripAsync(client);
        trip = await Read(await AddLodging(client, trip, "Hotel", "2027-04-10", 3));
        var id = trip.Lodgings[0].Id;

        trip = await Read(await client.PutAsJsonAsync($"/api/trips/{trip.Id}/lodgings/{id}", new { name = "Hotel Roma", checkIn = "2027-04-10", nights = 2, notes = "Colazione inclusa" }));
        Assert.Equal(("Hotel Roma", 2, 45.0625), (trip.Lodgings[0].Name, trip.Lodgings[0].Nights, trip.Lodgings[0].Latitude));
        Assert.Null(trip.Days[2].End);

        // Il viaggio si sposta di una settimana e si accorcia a due giorni.
        trip = await Read(await client.PutAsJsonAsync($"/api/trips/{trip.Id}", new { name = trip.Name, startDate = "2027-04-17", endDate = "2027-04-18" }));
        Assert.Equal(new DateOnly(2027, 4, 17), trip.Lodgings[0].CheckIn);
        Assert.Equal(2, trip.Lodgings[0].Nights);
    }

    [Fact]
    public async Task Optimize_StartsAndEndsAtTheHotel()
    {
        var client = await factory.CreateUserClientAsync();
        var trip = await Read(await client.PostAsJsonAsync("/api/trips", new { name = "Via Po in hotel", startDate = "2027-04-10", endDate = "2027-04-10" }));
        var dayId = trip.Days[0].Id;
        // L'hotel è oltre il Po: la Gran Madre va a un capo del giro, non in mezzo. I due versi costano uguale (si parte e
        // si torna allo stesso hotel), quindi resta quello più vicino all'ordine attuale.
        foreach (var (name, lat, lon) in new[] { ("Piazza Castello", 45.0710, 7.6855), ("Via Po, Rossini", 45.0675, 7.6920), ("Gran Madre", 45.0623, 7.6992), ("Via Po, Università", 45.0693, 7.6891) })
            await client.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{dayId}/stops", new { name, latitude = lat, longitude = lon, durationMinutes = 30 });
        await Read(await AddLodging(client, trip, "Hotel sulla collina", "2027-04-10", 1, 45.0600, 7.7050));

        var response = await client.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{dayId}/optimize", new { });
        var result = (await response.Content.ReadFromJsonAsync<OptimizationDto>(ApiJson.Options))!;

        Assert.Equal(("Hotel sulla collina", "Hotel sulla collina"), (result.Start, result.End));
        Assert.True(result.Improved);
        Assert.Equal(["Piazza Castello", "Via Po, Università", "Via Po, Rossini", "Gran Madre"], result.Proposed.Stops.Select(s => s.Name));
        Assert.True(result.Proposed.Stops[0].TravelMinutes > 0);
        Assert.True(result.Proposed.EndTravelMinutes > 0);
        Assert.True(result.Proposed.TravelMinutes < result.Current.TravelMinutes);
    }
}
