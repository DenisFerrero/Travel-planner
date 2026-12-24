using System.Net;
using System.Net.Http.Json;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Auth;
using TravelPlanner.Application.Trips;
using TravelPlanner.Infrastructure.Persistence;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Trips;

/// <summary>Modifiche che si incrociano: tra persone, tra dispositivi della stessa persona, ripetute o in attesa.</summary>
public class ConflictTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static async Task<TripDto> ReadAsync(HttpResponseMessage response, HttpStatusCode expected = HttpStatusCode.OK)
    {
        Assert.True(expected == response.StatusCode, $"{response.StatusCode}: {await response.Content.ReadAsStringAsync()}");
        return (await response.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
    }

    private static object Trip(string name = "Roma", string end = "2027-04-12", long? baseVersion = null, bool? confirmRemovedDays = null) =>
        new { name, startDate = "2027-04-10", endDate = end, baseVersion, confirmRemovedDays };

    private static object Stop(string name, string? notes = null) => new { name, latitude = 41.89, longitude = 12.49, durationMinutes = 60, notes };

    private static object Expense(string description, decimal amount, Guid paidBy, long? baseVersion = null) =>
        new { description, category = "Food", amount, paidByUserId = paidBy, baseVersion };

    private static async Task<HttpResponseMessage> SendAsync(HttpClient client, HttpMethod method, string url, object? body = null,
        params (string Name, object Value)[] headers)
    {
        var request = new HttpRequestMessage(method, url) { Content = body is null ? null : JsonContent.Create(body) };
        foreach (var (name, value) in headers)
            request.Headers.Add(name, value.ToString());
        return await client.SendAsync(request);
    }

    private async Task<(HttpClient Anna, UserDto AnnaUser, HttpClient Bruno, UserDto BrunoUser, TripDto Trip)> SharedTripAsync()
    {
        var (anna, annaUser) = await factory.CreateUserAsync();
        var (bruno, brunoUser) = await factory.CreateUserAsync();
        var trip = await ReadAsync(await anna.PostAsJsonAsync("/api/trips", Trip()), HttpStatusCode.Created);
        trip = await ReadAsync(await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = brunoUser.Email, role = "Editor" }));
        return (anna, annaUser, bruno, brunoUser, trip);
    }

    [Fact]
    public async Task WaitingChange_OfSomeoneJustRemoved_IsRefused()
    {
        // R1-07: il ruolo si leggeva prima di mettersi in fila; chi veniva tolto nel frattempo modificava lo stesso.
        var (anna, _, bruno, brunoUser, trip) = await SharedTripAsync();
        using var scope = factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        Task<HttpResponseMessage> edit, delete;
        await using (var transaction = await db.Database.BeginTransactionAsync())
        {
            await db.Database.ExecuteSqlAsync($"SELECT 1 FROM trips WHERE id = {trip.Id} FOR UPDATE");
            edit = bruno.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/stops", Stop("Di nascosto"));
            // Stessa cosa per chi elimina il viaggio dopo averlo ceduto.
            delete = anna.DeleteAsync($"/api/trips/{trip.Id}");
            await Task.Delay(500);
            Assert.False(edit.IsCompleted || delete.IsCompleted);
            await db.Database.ExecuteSqlAsync($"DELETE FROM trip_members WHERE trip_id = {trip.Id} AND user_id = {brunoUser.Id}");
            await db.Database.ExecuteSqlAsync($"UPDATE trip_members SET role = 'Editor' WHERE trip_id = {trip.Id}");
            await transaction.CommitAsync();
        }

        Assert.Equal(HttpStatusCode.NotFound, (await edit).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await delete).StatusCode);
        Assert.Empty((await anna.GetFromJsonAsync<TripDto>($"/api/trips/{trip.Id}", ApiJson.Options))!.Days[0].Stops);
    }

    [Fact]
    public async Task WaitingChange_OnATripJustDeleted_IsNotFound()
    {
        // R3-17: rispondeva 500.
        var (_, _, bruno, _, trip) = await SharedTripAsync();
        using var scope = factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        Task<HttpResponseMessage> edit;
        await using (var transaction = await db.Database.BeginTransactionAsync())
        {
            await db.Database.ExecuteSqlAsync($"SELECT 1 FROM trips WHERE id = {trip.Id} FOR UPDATE");
            edit = bruno.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/stops", Stop("Tardi"));
            await Task.Delay(500);
            await db.Database.ExecuteSqlAsync($"DELETE FROM trips WHERE id = {trip.Id}");
            await transaction.CommitAsync();
        }
        Assert.Equal(HttpStatusCode.NotFound, (await edit).StatusCode);
    }

    [Fact]
    public async Task TripSettings_ChangedBySomeoneElse_AreNotOverwritten()
    {
        // R3-06: nome e date non avevano nessun controllo.
        var (anna, _, bruno, _, trip) = await SharedTripAsync();
        var seen = trip.Version;
        await ReadAsync(await anna.PutAsJsonAsync($"/api/trips/{trip.Id}", Trip("Roma e dintorni", baseVersion: seen)));

        var late = await bruno.PutAsJsonAsync($"/api/trips/{trip.Id}", Trip("Roma di Bruno", baseVersion: seen));
        Assert.Equal(HttpStatusCode.Conflict, late.StatusCode);
        // Una tappa aggiunta da un altro non è una modifica dei dati generali.
        trip = await ReadAsync(await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/stops", Stop("Colosseo")));
        await ReadAsync(await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/stops", Stop("Pantheon")));
        trip = await ReadAsync(await bruno.PutAsJsonAsync($"/api/trips/{trip.Id}", Trip("Roma insieme", baseVersion: trip.Version)));
        Assert.Equal("Roma insieme", trip.Name);
    }

    [Fact]
    public async Task ShorteningTheTrip_AsksBeforeCuttingNights()
    {
        // R2-09: le notti oltre la fine si tagliavano senza dirlo.
        var (anna, _, _, _, trip) = await SharedTripAsync();
        await ReadAsync(await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/lodgings",
            new { name = "Hotel", latitude = 41.9, longitude = 12.5, checkIn = "2027-04-10", nights = 2 }));

        var refused = await anna.PutAsJsonAsync($"/api/trips/{trip.Id}", Trip(end: "2027-04-10"));
        Assert.Equal(HttpStatusCode.BadRequest, refused.StatusCode);
        Assert.Contains("confirmRemovedDays", await refused.Content.ReadAsStringAsync());
        // Fino all'11 le due notti ci stanno ancora.
        trip = await ReadAsync(await anna.PutAsJsonAsync($"/api/trips/{trip.Id}", Trip(end: "2027-04-11")));
        Assert.Equal(2, trip.Lodgings[0].Nights);
        trip = await ReadAsync(await anna.PutAsJsonAsync($"/api/trips/{trip.Id}", Trip(end: "2027-04-10", confirmRemovedDays: true)));
        Assert.Equal(1, trip.Lodgings[0].Nights);
    }

    [Fact]
    public async Task Deleting_DoesNotLoseWhatSomeoneElseJustChanged()
    {
        // R3-07.
        var (anna, annaUser, bruno, _, trip) = await SharedTripAsync();
        trip = await ReadAsync(await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses", Expense("Cena", 30, annaUser.Id)));
        var url = $"/api/trips/{trip.Id}/expenses/{trip.Expenses[0].Id}";
        var seen = trip.Version;
        trip = await ReadAsync(await anna.PutAsJsonAsync(url, Expense("Cena di pesce", 90, annaUser.Id)));

        Assert.Equal(HttpStatusCode.Conflict, (await SendAsync(bruno, HttpMethod.Delete, url, null, (EditContext.BaseVersionHeader, seen))).StatusCode);
        trip = await ReadAsync(await SendAsync(bruno, HttpMethod.Delete, url, null, (EditContext.BaseVersionHeader, trip.Version)));
        Assert.Empty(trip.Expenses);
    }

    [Fact]
    public async Task QueuedChange_DoesNotOverwriteANewerOneOfTheSamePerson()
    {
        // R3-02: modifica fatta sul telefono senza rete, poi una più recente dal web: resta la più recente.
        var (anna, annaUser, _, _, trip) = await SharedTripAsync();
        trip = await ReadAsync(await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses", Expense("Cena", 30, annaUser.Id)));
        var url = $"/api/trips/{trip.Id}/expenses/{trip.Expenses[0].Id}";
        var seen = trip.Version;
        // Registro: creata due ore fa, cambiata dal web un'ora fa.
        await ReadAsync(await anna.PutAsJsonAsync(url, Expense("Dal web", 40, annaUser.Id, seen)));
        using (var scope = factory.Services.CreateScope())
        {
            var log = scope.ServiceProvider.GetRequiredService<IAppDbContext>().TripChanges.Where(c => c.TripId == trip.Id);
            await log.ExecuteUpdateAsync(s => s.SetProperty(c => c.MadeAt, c => c.MadeAt.AddHours(-1)));
            await log.Where(c => c.Version <= seen).ExecuteUpdateAsync(s => s.SetProperty(c => c.MadeAt, c => c.MadeAt.AddHours(-1)));
        }

        // Fatta 90 minuti fa: prima di quella dal web.
        var older = await SendAsync(anna, HttpMethod.Put, url, Expense("Dal telefono", 50, annaUser.Id, seen), (EditContext.AgeHeader, 90 * 60));
        Assert.Equal(HttpStatusCode.Conflict, older.StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await SendAsync(anna, HttpMethod.Delete, url, null, (EditContext.AgeHeader, 90 * 60))).StatusCode);

        // Fatta 30 minuti fa: dopo, quindi vale lei. La successiva dalla stessa coda passa anche se arriva subito.
        await ReadAsync(await SendAsync(anna, HttpMethod.Put, url, Expense("Dal telefono", 50, annaUser.Id, seen), (EditContext.AgeHeader, 30 * 60)));
        trip = await ReadAsync(await SendAsync(anna, HttpMethod.Put, url, Expense("Dal telefono, corretta", 55, annaUser.Id, seen), (EditContext.AgeHeader, 30 * 60)));
        Assert.Equal("Dal telefono, corretta", Assert.Single(trip.Expenses).Description);
    }

    [Fact]
    public async Task RepeatedRequest_AfterALostAnswer_IsAppliedOnce()
    {
        // R5-14: riprovando si creavano doppioni.
        var (anna, _, bruno, _, trip) = await SharedTripAsync();
        var key = (EditContext.RequestKeyHeader, (object)Guid.NewGuid());
        var stops = $"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/stops";
        await ReadAsync(await SendAsync(anna, HttpMethod.Post, stops, Stop("Colosseo"), key));
        trip = await ReadAsync(await SendAsync(anna, HttpMethod.Post, stops, Stop("Colosseo"), key));
        Assert.Single(trip.Days[0].Stops);
        Assert.Equal(Domain.Trips.TripRole.Owner, trip.Role);
        // La stessa chiave di un'altra persona non c'entra.
        trip = await ReadAsync(await SendAsync(bruno, HttpMethod.Post, stops, Stop("Colosseo"), key));
        Assert.Equal(2, trip.Days[0].Stops.Count);

        // Uno scambio ripetuto si annullerebbe da solo.
        var swap = (EditContext.RequestKeyHeader, (object)Guid.NewGuid());
        for (var i = 0; i < 2; i++)
            trip = await ReadAsync(await SendAsync(anna, HttpMethod.Post, $"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/swap", new { otherDayId = trip.Days[1].Id }, swap));
        Assert.Equal((0, 2), (trip.Days[0].Stops.Count, trip.Days[1].Stops.Count));

        // Viaggi (nuovi e copiati) e luoghi.
        foreach (var (url, body) in new (string, object)[]
                 {
                     ("/api/trips", Trip("Una volta sola")), ($"/api/trips/{trip.Id}/copy", new { name = "Copia sola", startDate = "2028-01-01" }),
                     ("/api/places", new { name = "Bar", latitude = 41.9, longitude = 12.5 }),
                     ("/api/places/import", new { places = new[] { new { name = "Uno", latitude = 41.9, longitude = 12.5 } } }),
                 })
        {
            var id = (EditContext.RequestKeyHeader, (object)Guid.NewGuid());
            for (var i = 0; i < 2; i++)
            {
                var response = await SendAsync(anna, HttpMethod.Post, url, body, id);
                Assert.True(response.IsSuccessStatusCode, $"{url}: {response.StatusCode}");
            }
        }
        var trips = (await anna.GetFromJsonAsync<List<TripSummaryDto>>("/api/trips", ApiJson.Options))!;
        Assert.Equal(["Copia sola", "Roma", "Una volta sola"], trips.Select(t => t.Name).Order());
        var names = (await anna.GetFromJsonAsync<List<Application.Places.PlaceDto>>("/api/places", ApiJson.Options))!.Select(p => p.Name).Order();
        Assert.Equal(["Bar", "Uno"], names);
    }


    [Fact]
    public async Task Swap_OnDaysAlreadyChanged_IsRefused()
    {
        var (anna, _, _, _, trip) = await SharedTripAsync();
        trip = await ReadAsync(await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/stops", Stop("Colosseo")));
        var body = new { otherDayId = trip.Days[1].Id, baseVersion = trip.Version };
        await ReadAsync(await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/swap", body));
        Assert.Equal(HttpStatusCode.Conflict, (await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/swap", body)).StatusCode);
    }

    [Fact]
    public async Task VersionNeverGiven_MeansARestoredServer_AndIsAConflict()
    {
        var (anna, annaUser, _, _, trip) = await SharedTripAsync();
        trip = await ReadAsync(await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses", Expense("Cena", 30, annaUser.Id)));
        var url = $"/api/trips/{trip.Id}/expenses/{trip.Expenses[0].Id}";
        Assert.Equal(HttpStatusCode.Conflict, (await anna.PutAsJsonAsync(url, Expense("Pranzo", 20, annaUser.Id, trip.Version + 5))).StatusCode);
        await ReadAsync(await anna.PutAsJsonAsync(url, Expense("Pranzo", 20, annaUser.Id, trip.Version)));
    }

    [Fact]
    public async Task IdentifierAlreadyUsed_IsAConflict_NotAnError()
    {
        // R2-07: due tratte con lo stesso identificativo davano 500.
        var (anna, _, _, _, trip) = await SharedTripAsync();
        var id = Guid.NewGuid();
        object Leg() => new
        {
            id, kind = "Walk", from = new { name = "A", latitude = 41.9, longitude = 12.5 }, to = new { name = "B", latitude = 41.91, longitude = 12.51 },
        };
        var url = $"/api/trips/{trip.Id}/journeys";
        Assert.Equal(HttpStatusCode.Conflict, (await anna.PostAsJsonAsync(url, new { date = "2027-04-10", legs = new[] { Leg(), Leg() } })).StatusCode);
        await ReadAsync(await anna.PostAsJsonAsync(url, new { date = "2027-04-10", legs = new[] { Leg() } }));
        Assert.Equal(HttpStatusCode.Conflict, (await anna.PostAsJsonAsync(url, new { date = "2027-04-10", legs = new[] { Leg() } })).StatusCode);
    }

    [Fact]
    public async Task EmptyElementInAList_IsABadRequest()
    {
        // R2-07: [null] in un elenco dava 500.
        var (anna, _, _, _, trip) = await SharedTripAsync();
        var none = new object?[] { null };
        Assert.Equal(HttpStatusCode.BadRequest, (await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/journeys", new { date = "2027-04-10", legs = none })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/checklist/batch", new { items = none })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/proposals", new { title = "Cena", options = none })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await anna.PutAsJsonAsync("/api/me/documents", none)).StatusCode);
    }

    [Fact]
    public async Task JourneyDetails_AreNotInConflictWithSomeoneElsesProgress()
    {
        // R2-06: il passo segnato da un altro faceva rifiutare titolo, ritrovo e note.
        var (anna, _, bruno, _, trip) = await SharedTripAsync();
        trip = await ReadAsync(await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/journeys", new
        {
            title = "Andata", date = "2027-04-10",
            legs = new[] { new { kind = "Walk", from = new { name = "A", latitude = 41.9, longitude = 12.5 }, to = new { name = "B", latitude = 41.91, longitude = 12.51 } } },
        }));
        var journey = trip.Journeys[0];
        var url = $"/api/trips/{trip.Id}/journeys/{journey.Id}";
        var seen = trip.Version;
        await ReadAsync(await bruno.PutAsJsonAsync($"{url}/legs/{journey.Legs[0].Id}/progress", new { done = true }));

        trip = await ReadAsync(await anna.PutAsJsonAsync(url, new { title = "Andata", notes = "Portare le chiavi", baseVersion = seen }));
        Assert.Equal("Portare le chiavi", trip.Journeys[0].Notes);
        // Le note cambiate da un altro, invece, sono un conflitto.
        Assert.Equal(HttpStatusCode.Conflict, (await bruno.PutAsJsonAsync(url, new { title = "Andata", notes = "Mie", baseVersion = seen })).StatusCode);
    }

    [Fact]
    public async Task ChangeLog_ContainsNoPersonalData()
    {
        // R3-05: il registro conservava email, diario, commenti e Case anche dopo l'eliminazione.
        var (anna, _, bruno, brunoUser, trip) = await SharedTripAsync();
        await ReadAsync(await bruno.PostAsJsonAsync($"/api/trips/{trip.Id}/diary", new { dayId = trip.Days[0].Id, text = "Un segreto" }));
        var log = await anna.GetStringAsync($"/api/trips/{trip.Id}/changes");
        Assert.DoesNotContain(brunoUser.Email, log);
        Assert.DoesNotContain("segreto", log);
        Assert.DoesNotContain("\"data\"", log);
    }
}
