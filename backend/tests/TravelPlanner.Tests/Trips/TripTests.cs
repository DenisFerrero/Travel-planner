using System.Net;
using System.Net.Http.Json;
using TravelPlanner.Application.Places;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Trips;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Trips;

public class TripTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static object RomeTrip(string start = "2027-04-10", string end = "2027-04-12") =>
        new { name = "Roma in primavera", startDate = start, endDate = end };

    private static async Task<TripDto> ReadTripAsync(HttpResponseMessage response, HttpStatusCode expected = HttpStatusCode.OK)
    {
        Assert.Equal(expected, response.StatusCode);
        return (await response.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
    }

    private static async Task<TripDto> CreateTripAsync(HttpClient client, object? body = null) =>
        await ReadTripAsync(await client.PostAsJsonAsync("/api/trips", body ?? RomeTrip()), HttpStatusCode.Created);

    private static async Task<TripDto> AddStopAsync(HttpClient client, TripDto trip, int dayIndex, object body) =>
        await ReadTripAsync(await client.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[dayIndex].Id}/stops", body));

    private static object Stop(string name, int duration = 60, string? fixedTime = null) =>
        new { name, latitude = 41.89, longitude = 12.49, durationMinutes = duration, fixedTime };

    [Fact]
    public async Task Create_GeneratesOneDayPerDate_AndOwnerMembership()
    {
        var (client, user) = await factory.CreateUserAsync();

        var trip = await CreateTripAsync(client);

        Assert.Equal(TripRole.Owner, trip.Role);
        Assert.Equal(["2027-04-10", "2027-04-11", "2027-04-12"], trip.Days.Select(d => d.Date.ToString("yyyy-MM-dd")));
        Assert.All(trip.Days, d => Assert.Equal("09:00", d.StartTime));
        Assert.Equal("Europe/Rome", trip.TimeZone);
        Assert.Equal("EUR", trip.Currency);
        var owner = Assert.Single(trip.Members);
        Assert.Equal(user.Id, owner.UserId);

        var list = await client.GetFromJsonAsync<List<TripSummaryDto>>("/api/trips", ApiJson.Options);
        var summary = Assert.Single(list!);
        Assert.Equal(trip.Id, summary.Id);
        Assert.Equal(1, summary.MemberCount);
    }

    [Fact]
    public async Task Create_Validates()
    {
        var client = await factory.CreateUserClientAsync();

        var response = await client.PostAsJsonAsync("/api/trips", new { name = "", startDate = "2027-05-10", endDate = "2027-05-01", timeZone = "Marte/Olympus", currency = "EURO" });

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        var body = await response.Content.ReadAsStringAsync();
        Assert.Contains("name", body);
        Assert.Contains("endDate", body);
        Assert.Contains("timeZone", body);
        Assert.Contains("currency", body);

        var tooLong = await client.PostAsJsonAsync("/api/trips", RomeTrip("2027-01-01", "2027-03-15"));
        Assert.Equal(HttpStatusCode.BadRequest, tooLong.StatusCode);
    }

    [Fact]
    public async Task Stops_ScheduleAndReorder()
    {
        var client = await factory.CreateUserClientAsync();
        var trip = await CreateTripAsync(client);

        trip = await AddStopAsync(client, trip, 0, Stop("Colosseo", 90));
        trip = await AddStopAsync(client, trip, 0, Stop("Fori Imperiali", 60));
        trip = await AddStopAsync(client, trip, 0, Stop("Pranzo", 60, fixedTime: "13:00"));
        // Inserita in testa.
        trip = await AddStopAsync(client, trip, 0, new { name = "Colazione", latitude = 41.89, longitude = 12.49, durationMinutes = 30, position = 0 });

        var day = trip.Days[0];
        Assert.Equal(["Colazione", "Colosseo", "Fori Imperiali", "Pranzo"], day.Stops.Select(s => s.Name));
        Assert.Equal([0, 1, 2, 3], day.Stops.Select(s => s.SortOrder));
        // 9:00 + 30 + 90 + 60 = 12:00, il pranzo è fissato alle 13:00.
        Assert.Equal([540, 570, 660, 780], day.Stops.Select(s => s.ArrivalMinute));
        Assert.Equal(60, day.Stops[3].WaitMinutes);

        var pranzo = day.Stops[3];
        trip = await ReadTripAsync(await client.PostAsJsonAsync($"/api/trips/{trip.Id}/stops/{pranzo.Id}/move", new { position = 1 }));
        Assert.Equal(["Colazione", "Pranzo", "Colosseo", "Fori Imperiali"], trip.Days[0].Stops.Select(s => s.Name));

        // Spostata in un'altra giornata, in fondo.
        var colosseo = trip.Days[0].Stops[2];
        trip = await ReadTripAsync(await client.PostAsJsonAsync($"/api/trips/{trip.Id}/stops/{colosseo.Id}/move", new { dayId = trip.Days[1].Id }));
        Assert.Equal(["Colazione", "Pranzo", "Fori Imperiali"], trip.Days[0].Stops.Select(s => s.Name));
        Assert.Equal([0, 1, 2], trip.Days[0].Stops.Select(s => s.SortOrder));
        Assert.Equal("Colosseo", Assert.Single(trip.Days[1].Stops).Name);

        var update = await client.PutAsJsonAsync($"/api/trips/{trip.Id}/stops/{colosseo.Id}", new { durationMinutes = 120, fixedTime = "10:00", notes = "Biglietti già presi" });
        trip = await ReadTripAsync(update);
        var updated = trip.Days[1].Stops[0];
        Assert.Equal(120, updated.DurationMinutes);
        Assert.Equal("10:00", updated.FixedTime);
        Assert.Equal(600, updated.ArrivalMinute);

        trip = await ReadTripAsync(await client.DeleteAsync($"/api/trips/{trip.Id}/stops/{trip.Days[0].Stops[0].Id}"));
        Assert.Equal(["Pranzo", "Fori Imperiali"], trip.Days[0].Stops.Select(s => s.Name));
        Assert.Equal([0, 1], trip.Days[0].Stops.Select(s => s.SortOrder));
    }

    [Fact]
    public async Task Stop_FromSavedPlace_CopiesDataAndSurvivesPlaceDeletion()
    {
        var client = await factory.CreateUserClientAsync();
        var place = (await (await client.PostAsJsonAsync("/api/places", new
        {
            name = "Musei Vaticani",
            latitude = 41.9065,
            longitude = 12.4536,
            category = "Museum",
            openingHours = "Mo-Sa 08:00-19:00",
            defaultVisitMinutes = 180,
        })).Content.ReadFromJsonAsync<PlaceDto>(ApiJson.Options))!;
        var trip = await CreateTripAsync(client);

        trip = await AddStopAsync(client, trip, 0, new { placeId = place.Id });

        var stop = Assert.Single(trip.Days[0].Stops);
        Assert.Equal(place.Id, stop.PlaceId);
        Assert.Equal("Musei Vaticani", stop.Name);
        Assert.Equal(180, stop.DurationMinutes);
        Assert.Equal("Mo-Sa 08:00-19:00", stop.OpeningHours);
        Assert.Equal(41.9065, stop.Latitude, 6);

        await client.DeleteAsync($"/api/places/{place.Id}");
        var reloaded = await client.GetFromJsonAsync<TripDto>($"/api/trips/{trip.Id}", ApiJson.Options);
        var kept = Assert.Single(reloaded!.Days[0].Stops);
        Assert.Null(kept.PlaceId);
        Assert.Equal("Musei Vaticani", kept.Name);
    }

    [Fact]
    public async Task Stop_FromSomeoneElsesPlace_IsRejected()
    {
        var other = await factory.CreateUserClientAsync();
        var place = (await (await other.PostAsJsonAsync("/api/places", new { name = "Segreto", latitude = 41.9, longitude = 12.5 }))
            .Content.ReadFromJsonAsync<PlaceDto>(ApiJson.Options))!;
        var client = await factory.CreateUserClientAsync();
        var trip = await CreateTripAsync(client);

        var response = await client.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/stops", new { placeId = place.Id });

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        Assert.Contains("placeId", await response.Content.ReadAsStringAsync());
    }

    [Fact]
    public async Task UpdateDates_ShiftsDays_AndProtectsDaysWithStops()
    {
        var client = await factory.CreateUserClientAsync();
        var trip = await CreateTripAsync(client);
        trip = await AddStopAsync(client, trip, 2, Stop("Trastevere"));
        var lastDayId = trip.Days[2].Id;

        // Rimandato di una settimana: le giornate seguono, la terza conserva la sua tappa.
        trip = await ReadTripAsync(await client.PutAsJsonAsync($"/api/trips/{trip.Id}", RomeTrip("2027-04-17", "2027-04-19")));
        Assert.Equal(["2027-04-17", "2027-04-18", "2027-04-19"], trip.Days.Select(d => d.Date.ToString("yyyy-MM-dd")));
        Assert.Equal(lastDayId, trip.Days[2].Id);
        Assert.Equal("Trastevere", Assert.Single(trip.Days[2].Stops).Name);

        // Accorciare togliendo la giornata con la tappa non è permesso.
        var shorten = await client.PutAsJsonAsync($"/api/trips/{trip.Id}", RomeTrip("2027-04-17", "2027-04-18"));
        Assert.Equal(HttpStatusCode.BadRequest, shorten.StatusCode);
        Assert.Contains("19/04", await shorten.Content.ReadAsStringAsync());

        // Allungare aggiunge giornate vuote.
        trip = await ReadTripAsync(await client.PutAsJsonAsync($"/api/trips/{trip.Id}", RomeTrip("2027-04-17", "2027-04-21")));
        Assert.Equal(5, trip.Days.Count);
    }

    [Fact]
    public async Task Shortening_RemovesDaysWithDiaryOrLinks_OnlyIfConfirmed()
    {
        var (client, me) = await factory.CreateUserAsync();
        var trip = await CreateTripAsync(client);
        var last = trip.Days[2];
        trip = await ReadTripAsync(await client.PostAsJsonAsync($"/api/trips/{trip.Id}/diary", new { dayId = last.Id, text = "Tramonto al Gianicolo" }));
        trip = await ReadTripAsync(await client.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses", new
        {
            description = "Gelato", category = "Food", amount = 4m, paidByUserId = me.Id, dayId = last.Id,
        }));

        // Senza conferma il viaggio non cambia: il diario non sparisce in silenzio.
        var silent = await client.PutAsJsonAsync($"/api/trips/{trip.Id}", RomeTrip("2027-04-10", "2027-04-11"));
        Assert.Equal(HttpStatusCode.BadRequest, silent.StatusCode);
        var body = await silent.Content.ReadAsStringAsync();
        Assert.Contains("confirmRemovedDays", body);
        Assert.Contains("12/04", body);
        trip = await ReadTripAsync(await client.GetAsync($"/api/trips/{trip.Id}"));
        Assert.Equal(3, trip.Days.Count);
        Assert.Single(trip.Diary!);

        // Confermato: la giornata se ne va con il diario, la spesa resta con la sua data.
        trip = await ReadTripAsync(await client.PutAsJsonAsync($"/api/trips/{trip.Id}", new
        {
            name = "Roma in primavera", startDate = "2027-04-10", endDate = "2027-04-11", confirmRemovedDays = true,
        }));
        Assert.Equal(2, trip.Days.Count);
        Assert.Empty(trip.Diary!);
        var gelato = Assert.Single(trip.Expenses);
        Assert.Equal((null, new DateOnly(2027, 4, 12)), (gelato.DayId, gelato.Date));
        var changes = (await client.GetFromJsonAsync<TripChangesDto>($"/api/trips/{trip.Id}/changes?since=0", ApiJson.Options))!;
        Assert.Contains(changes.Changes, c => c is { Entity: "diary", Op: "delete" });

        // Una giornata vuota si toglie senza chiedere.
        trip = await ReadTripAsync(await client.PutAsJsonAsync($"/api/trips/{trip.Id}", RomeTrip("2027-04-10", "2027-04-12")));
        trip = await ReadTripAsync(await client.PutAsJsonAsync($"/api/trips/{trip.Id}", RomeTrip("2027-04-10", "2027-04-11")));
        Assert.Equal(2, trip.Days.Count);
    }

    [Fact]
    public async Task UpdateDay_SetsTitleAndStartTime()
    {
        var client = await factory.CreateUserClientAsync();
        var trip = await CreateTripAsync(client);
        trip = await AddStopAsync(client, trip, 0, Stop("Colosseo"));

        trip = await ReadTripAsync(await client.PatchAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}", new { title = "Roma antica", startTime = "08:30" }));

        Assert.Equal("Roma antica", trip.Days[0].Title);
        Assert.Equal("08:30", trip.Days[0].StartTime);
        Assert.Equal(510, trip.Days[0].Stops[0].ArrivalMinute);

        var invalid = await client.PatchAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}", new { startTime = "8 e mezza" });
        Assert.Equal(HttpStatusCode.BadRequest, invalid.StatusCode);
    }

    [Fact]
    public async Task Members_RolesAreEnforced()
    {
        var (owner, ownerUser) = await factory.CreateUserAsync();
        var (editor, editorUser) = await factory.CreateUserAsync();
        var (viewer, viewerUser) = await factory.CreateUserAsync();
        var outsider = await factory.CreateUserClientAsync();
        var trip = await CreateTripAsync(owner);

        trip = await ReadTripAsync(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = editorUser.Email.ToUpperInvariant() }));
        trip = await ReadTripAsync(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = viewerUser.Email, role = "Viewer" }));
        Assert.Equal(3, trip.Members.Count);
        Assert.Equal(TripRole.Editor, trip.Members.Single(m => m.UserId == editorUser.Id).Role);

        // Chi non partecipa non vede il viaggio.
        Assert.Equal(HttpStatusCode.NotFound, (await outsider.GetAsync($"/api/trips/{trip.Id}")).StatusCode);

        // Il lettore vede ma non modifica.
        var seen = await viewer.GetFromJsonAsync<TripDto>($"/api/trips/{trip.Id}", ApiJson.Options);
        Assert.Equal(TripRole.Viewer, seen!.Role);
        var denied = await viewer.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/stops", Stop("Pincio"));
        Assert.Equal(HttpStatusCode.Forbidden, denied.StatusCode);

        // L'editor modifica le tappe ma non gestisce i partecipanti né elimina il viaggio.
        var edited = await AddStopAsync(editor, trip, 0, Stop("Pincio"));
        Assert.Equal(TripRole.Editor, edited.Role);
        Assert.Equal(HttpStatusCode.Forbidden, (await editor.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = "x@example.com" })).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await editor.DeleteAsync($"/api/trips/{trip.Id}")).StatusCode);

        // Il viaggio condiviso compare nell'elenco di chi partecipa.
        var editorTrips = await editor.GetFromJsonAsync<List<TripSummaryDto>>("/api/trips", ApiJson.Options);
        Assert.Equal(TripRole.Editor, Assert.Single(editorTrips!).Role);

        // Il proprietario promuove il lettore; il lettore promosso può uscire, l'ultimo proprietario no.
        trip = await ReadTripAsync(await owner.PatchAsJsonAsync($"/api/trips/{trip.Id}/members/{viewerUser.Id}", new { role = "Editor" }));
        Assert.Equal(TripRole.Editor, trip.Members.Single(m => m.UserId == viewerUser.Id).Role);
        Assert.Equal(HttpStatusCode.NoContent, (await viewer.DeleteAsync($"/api/trips/{trip.Id}/members/{viewerUser.Id}")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await viewer.GetAsync($"/api/trips/{trip.Id}")).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await owner.DeleteAsync($"/api/trips/{trip.Id}/members/{ownerUser.Id}")).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await owner.PatchAsJsonAsync($"/api/trips/{trip.Id}/members/{ownerUser.Id}", new { role = "Editor" })).StatusCode);

        Assert.Equal(HttpStatusCode.NoContent, (await owner.DeleteAsync($"/api/trips/{trip.Id}")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await editor.GetAsync($"/api/trips/{trip.Id}")).StatusCode);
    }

    [Fact]
    public async Task AddMember_RequiresExistingActiveAccount()
    {
        var owner = await factory.CreateUserClientAsync();
        var trip = await CreateTripAsync(owner);

        var unknown = await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = "nessuno@example.com" });
        Assert.Equal(HttpStatusCode.BadRequest, unknown.StatusCode);
        Assert.Contains("entrare almeno una volta", await unknown.Content.ReadAsStringAsync());

        var (_, friend) = await factory.CreateUserAsync();
        await ReadTripAsync(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = friend.Email }));
        var duplicate = await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = friend.Email });
        Assert.Equal(HttpStatusCode.Conflict, duplicate.StatusCode);
    }

    [Fact]
    public async Task Changes_RecordEveryMutationInOrder()
    {
        var client = await factory.CreateUserClientAsync();
        var trip = await CreateTripAsync(client);
        Assert.Equal(0, trip.Version);

        trip = await AddStopAsync(client, trip, 0, Stop("Colosseo"));
        trip = await AddStopAsync(client, trip, 1, Stop("Pantheon"));
        var moved = await ReadTripAsync(await client.PostAsJsonAsync($"/api/trips/{trip.Id}/stops/{trip.Days[1].Stops[0].Id}/move", new { dayId = trip.Days[0].Id }));
        Assert.Equal(3, moved.Version);

        var all = await client.GetFromJsonAsync<TripChangesDto>($"/api/trips/{trip.Id}/changes", ApiJson.Options);
        Assert.Equal(3, all!.Version);
        Assert.False(all.HasMore);
        Assert.Equal(all.Changes.Select(c => c.Version).Order(), all.Changes.Select(c => c.Version));
        // Le giornate toccate; accanto, le voci per la cronologia (tappa aggiunta o spostata).
        Assert.Equal([1, 2, 3, 3], all.Changes.Where(c => c.Entity == "day").Select(c => c.Version));
        Assert.Equal([(1, "stop"), (2, "stop"), (3, "stopmove")], all.Changes.Where(c => c.Entity != "day").Select(c => ((int)c.Version, c.Entity)));

        // Dalla versione 2: lo spostamento aggiorna entrambe le giornate.
        var since = await client.GetFromJsonAsync<TripChangesDto>($"/api/trips/{trip.Id}/changes?since=2", ApiJson.Options);
        Assert.Equal(new[] { trip.Days[0].Id, trip.Days[1].Id }.Order(), since!.Changes.Where(c => c.Entity == "day").Select(c => c.EntityId).Order());

        // Le modifiche rifiutate non consumano versioni.
        var invalid = await client.PutAsJsonAsync($"/api/trips/{trip.Id}/stops/{moved.Days[0].Stops[0].Id}", new { durationMinutes = -5 });
        Assert.Equal(HttpStatusCode.BadRequest, invalid.StatusCode);
        var after = await client.GetFromJsonAsync<TripDto>($"/api/trips/{trip.Id}", ApiJson.Options);
        Assert.Equal(3, after!.Version);
    }

    [Fact]
    public async Task ConcurrentMutations_GetDistinctVersions()
    {
        var client = await factory.CreateUserClientAsync();
        var trip = await CreateTripAsync(client);

        var responses = await Task.WhenAll(Enumerable.Range(0, 8).Select(i =>
            client.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/stops", Stop($"Tappa {i}"))));

        Assert.All(responses, r => Assert.Equal(HttpStatusCode.OK, r.StatusCode));
        var final = await client.GetFromJsonAsync<TripDto>($"/api/trips/{trip.Id}", ApiJson.Options);
        Assert.Equal(8, final!.Version);
        Assert.Equal(Enumerable.Range(0, 8), final.Days[0].Stops.Select(s => s.SortOrder));
        var changes = await client.GetFromJsonAsync<TripChangesDto>($"/api/trips/{trip.Id}/changes", ApiJson.Options);
        Assert.Equal(Enumerable.Range(1, 8).Select(v => (long)v), changes!.Changes.Where(c => c.Entity == "day").Select(c => c.Version));
    }

    [Fact]
    public async Task Delay_ShiftsTheFollowingStops_ForTheWholeGroup()
    {
        var (owner, _) = await factory.CreateUserAsync();
        var (viewer, viewerUser) = await factory.CreateUserAsync();
        var trip = await CreateTripAsync(owner);
        await ReadTripAsync(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = viewerUser.Email, role = "Viewer" }));
        await AddStopAsync(owner, trip, 0, Stop("Colosseo"));
        await AddStopAsync(owner, trip, 0, Stop("Fori Imperiali"));
        trip = await AddStopAsync(owner, trip, 0, Stop("Musei Capitolini", fixedTime: "13:00"));
        var day = trip.Days[0];
        var url = $"/api/trips/{trip.Id}/days/{day.Id}/delay";
        var planned = day.Stops.Select(s => s.ArrivalMinute).ToList();

        // Chi può solo vedere non indica il ritardo; la tappa deve essere della giornata.
        Assert.Equal(HttpStatusCode.Forbidden, (await viewer.PutAsJsonAsync(url, new { fromStopId = day.Stops[1].Id, minutes = 20 })).StatusCode);
        var wrong = await owner.PutAsJsonAsync(url, new { fromStopId = Guid.NewGuid(), minutes = 20 });
        Assert.Equal(HttpStatusCode.BadRequest, wrong.StatusCode);
        Assert.Contains("fromStopId", await wrong.Content.ReadAsStringAsync());
        Assert.Equal(HttpStatusCode.BadRequest, (await owner.PutAsJsonAsync(url, new { fromStopId = day.Stops[1].Id, minutes = 800 })).StatusCode);

        trip = await ReadTripAsync(await owner.PutAsJsonAsync(url, new { fromStopId = day.Stops[1].Id, minutes = 20 }));
        day = trip.Days[0];
        Assert.Equal(new DayDelayDto(day.Stops[1].Id, 20), day.Delay);
        Assert.Equal(planned[0], day.Stops[0].ArrivalMinute);
        Assert.Equal(planned[1] + 20, day.Stops[1].ArrivalMinute);
        // La tappa a orario fisso resta alle 13:00 (si aspetta meno).
        Assert.Equal(planned[2], day.Stops[2].ArrivalMinute);

        // Gli altri partecipanti vedono gli stessi orari.
        var seen = await viewer.GetFromJsonAsync<TripDto>($"/api/trips/{trip.Id}", ApiJson.Options);
        Assert.Equal(planned[1] + 20, seen!.Days[0].Stops[1].ArrivalMinute);

        trip = await ReadTripAsync(await owner.DeleteAsync(url));
        Assert.Null(trip.Days[0].Delay);
        Assert.Equal(planned, trip.Days[0].Stops.Select(s => s.ArrivalMinute));
    }
}
