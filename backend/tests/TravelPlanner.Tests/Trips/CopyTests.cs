using System.Net;
using System.Net.Http.Json;
using TravelPlanner.Application.Places;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Trips;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Trips;

public class CopyTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static async Task<TripDto> Read(HttpResponseMessage response)
    {
        Assert.True(response.IsSuccessStatusCode, await response.Content.ReadAsStringAsync());
        return (await response.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
    }

    /// <summary>
    /// Tre giorni a Torino: un pernottamento, il primo giorno con due tappe (una da un luogo salvato, la seconda in bici)
    /// e partenza dall'hotel scelta a mano, una spesa e un'amica che partecipa.
    /// </summary>
    private async Task<(HttpClient Owner, TripDto Trip, Guid PlaceId)> TripAsync()
    {
        var (owner, _) = await factory.CreateUserAsync();
        var (_, friend) = await factory.CreateUserAsync();
        var place = (await (await owner.PostAsJsonAsync("/api/places", new { name = "Museo Egizio", latitude = 45.0684, longitude = 7.6844, category = "Museum" }))
            .Content.ReadFromJsonAsync<PlaceDto>(ApiJson.Options))!;
        var trip = await Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Torino", startDate = "2027-03-05", endDate = "2027-03-07", currency = "CHF" }));
        var day = trip.Days[0];
        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/lodgings", new { name = "Hotel Porta Nuova", latitude = 45.0625, longitude = 7.6781, checkIn = "2027-03-05", nights = 2 }));
        var lodging = trip.Lodgings[0].Id;
        await Read(await owner.PatchAsJsonAsync($"/api/trips/{trip.Id}/days/{day.Id}", new
        {
            title = "Centro", notes = "Prenotare", startTime = "08:30", defaultMode = "Walk",
            start = new { kind = "Lodging", lodgingId = lodging },
        }));
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{day.Id}/stops", new { placeId = place.Id, fixedTime = "10:00", notes = "Biglietti online" }));
        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{day.Id}/stops", new { name = "Mole Antonelliana", latitude = 45.0690, longitude = 7.6933, category = "Sight", durationMinutes = 90 }));
        trip = await Read(await owner.PutAsJsonAsync($"/api/trips/{trip.Id}/stops/{trip.Days[0].Stops[1].Id}/leg", new { mode = "Bike" }));
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = friend.Email, role = "Editor" }));
        (await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses", new
        {
            description = "Caffè", amount = 4.5, currency = "CHF", category = "Food", paidByUserId = trip.Members[0].UserId, splitBetween = new[] { trip.Members[0].UserId },
        })).EnsureSuccessStatusCode();
        return (owner, trip, place.Id);
    }

    [Fact]
    public async Task CopyTrip_KeepsThePlanOnNewDates_WithoutPeopleOrExpenses()
    {
        var (owner, source, placeId) = await TripAsync();

        var response = await owner.PostAsJsonAsync($"/api/trips/{source.Id}/copy", new { name = "Torino in estate", startDate = "2027-07-10" });
        Assert.Equal(HttpStatusCode.Created, response.StatusCode);
        var copy = await Read(response);

        Assert.NotEqual(source.Id, copy.Id);
        Assert.Equal(("Torino in estate", new DateOnly(2027, 7, 10), new DateOnly(2027, 7, 12), "CHF"), (copy.Name, copy.StartDate, copy.EndDate, copy.Currency));
        Assert.Equal(TripRole.Owner, copy.Role);
        Assert.Single(copy.Members);
        Assert.Empty(copy.Expenses);

        var lodging = Assert.Single(copy.Lodgings);
        Assert.Equal((new DateOnly(2027, 7, 10), 2), (lodging.CheckIn, lodging.Nights));
        Assert.NotEqual(source.Lodgings[0].Id, lodging.Id);

        var day = copy.Days[0];
        Assert.Equal(("Centro", "Prenotare", "08:30"), (day.Title, day.Notes, day.StartTime));
        Assert.Equal(AnchorKind.Lodging, day.StartSetting.Kind);
        Assert.Equal(lodging.Id, day.StartSetting.LodgingId);
        Assert.Equal(["Museo Egizio", "Mole Antonelliana"], day.Stops.Select(s => s.Name));
        Assert.Equal((placeId, "10:00", "Biglietti online"), (day.Stops[0].PlaceId, day.Stops[0].FixedTime, day.Stops[0].Notes));
        Assert.Equal((TravelMode.Bike, false), (day.Stops[1].Leg!.Mode, day.Stops[1].Leg!.IsDefaultMode));
        Assert.Equal(90, day.Stops[1].DurationMinutes);

        // L'originale non cambia.
        var original = await Read(await owner.GetAsync($"/api/trips/{source.Id}"));
        Assert.Equal(2, original.Members.Count);
        Assert.Equal(2, original.Days[0].Stops.Count);
    }

    [Fact]
    public async Task CopyTrip_ByAnotherMember_DropsLinksToPlacesTheyDoNotOwn()
    {
        var (owner, source, _) = await TripAsync();
        var (viewer, viewerUser) = await factory.CreateUserAsync();
        await Read(await owner.PostAsJsonAsync($"/api/trips/{source.Id}/members", new { email = viewerUser.Email, role = "Viewer" }));

        var copy = await Read(await viewer.PostAsJsonAsync($"/api/trips/{source.Id}/copy", new { startDate = "2027-09-01" }));

        Assert.Equal("Copia di Torino", copy.Name);
        Assert.Equal(viewerUser.Id, Assert.Single(copy.Members).UserId);
        Assert.Null(copy.Days[0].Stops[0].PlaceId);
        Assert.Equal("Museo Egizio", copy.Days[0].Stops[0].Name);
    }

    [Fact]
    public async Task CopyTrip_IsOnlyForMembers_AndNeedsAStartDate()
    {
        var (owner, source, _) = await TripAsync();
        var (stranger, _) = await factory.CreateUserAsync();

        Assert.Equal(HttpStatusCode.NotFound, (await stranger.PostAsJsonAsync($"/api/trips/{source.Id}/copy", new { startDate = "2027-09-01" })).StatusCode);
        var invalid = await owner.PostAsJsonAsync($"/api/trips/{source.Id}/copy", new { name = "Senza data" });
        Assert.Equal(HttpStatusCode.BadRequest, invalid.StatusCode);
        Assert.Contains("startDate", await invalid.Content.ReadAsStringAsync());
    }

    [Fact]
    public async Task CopyDay_IntoAnEmptyDay_TakesStopsAndSettings()
    {
        var (owner, source, _) = await TripAsync();

        var trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{source.Id}/days/{source.Days[0].Id}/copy", new { targetTripId = source.Id, targetDayId = source.Days[2].Id }));

        var day = trip.Days[2];
        Assert.Equal(["Museo Egizio", "Mole Antonelliana"], day.Stops.Select(s => s.Name));
        Assert.Equal(("Centro", "08:30"), (day.Title, day.StartTime));
        Assert.Equal(TravelMode.Bike, day.Stops[1].Leg!.Mode);
        Assert.NotEqual(source.Days[0].Stops[0].Id, day.Stops[0].Id);
        Assert.Equal(2, trip.Days[0].Stops.Count);
    }

    [Fact]
    public async Task CopyDay_IntoAnotherTrip_AppendsAfterItsStops()
    {
        var (owner, source, _) = await TripAsync();
        var target = await Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Piemonte", startDate = "2027-05-01", endDate = "2027-05-01" }));
        target = await Read(await owner.PostAsJsonAsync($"/api/trips/{target.Id}/days/{target.Days[0].Id}/stops", new { name = "Superga", latitude = 45.0805, longitude = 7.7671 }));
        await Read(await owner.PatchAsJsonAsync($"/api/trips/{target.Id}/days/{target.Days[0].Id}", new { title = "Collina", startTime = "10:00" }));

        target = await Read(await owner.PostAsJsonAsync($"/api/trips/{source.Id}/days/{source.Days[0].Id}/copy", new { targetTripId = target.Id, targetDayId = target.Days[0].Id }));

        var day = Assert.Single(target.Days);
        Assert.Equal(["Superga", "Museo Egizio", "Mole Antonelliana"], day.Stops.Select(s => s.Name));
        // La giornata aveva già tappe: titolo e orario restano i suoi.
        Assert.Equal(("Collina", "10:00"), (day.Title, day.StartTime));
    }

    [Fact]
    public async Task CopyDay_NeedsEditRightsOnTheTarget()
    {
        var (owner, source, _) = await TripAsync();
        var (other, _) = await factory.CreateUserAsync();
        var target = await Read(await other.PostAsJsonAsync("/api/trips", new { name = "Altrui", startDate = "2027-05-01", endDate = "2027-05-01" }));
        var url = $"/api/trips/{source.Id}/days/{source.Days[0].Id}/copy";

        // Non partecipa al viaggio di destinazione.
        Assert.Equal(HttpStatusCode.NotFound, (await owner.PostAsJsonAsync(url, new { targetTripId = target.Id, targetDayId = target.Days[0].Id })).StatusCode);

        // Partecipa ma solo in lettura.
        await Read(await other.PostAsJsonAsync($"/api/trips/{target.Id}/members", new { email = source.Members.Single(m => m.Role == TripRole.Owner).Email, role = "Viewer" }));
        Assert.Equal(HttpStatusCode.Forbidden, (await owner.PostAsJsonAsync(url, new { targetTripId = target.Id, targetDayId = target.Days[0].Id })).StatusCode);

        // Chi non partecipa al viaggio di origine non può copiarne le giornate.
        Assert.Equal(HttpStatusCode.NotFound, (await other.PostAsJsonAsync(url, new { targetTripId = target.Id, targetDayId = target.Days[0].Id })).StatusCode);
    }
}
