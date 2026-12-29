using System.Net;
using System.Net.Http.Json;
using System.Text;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using TravelPlanner.Application.Auth;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Trips;
using TravelPlanner.Infrastructure.Persistence;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Trips;

/// <summary>Cronologia delle modifiche e recupero delle tappe eliminate.</summary>
public class HistoryTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static async Task<T> ReadAsync<T>(HttpResponseMessage response, HttpStatusCode expected = HttpStatusCode.OK)
    {
        Assert.True(expected == response.StatusCode, $"{response.StatusCode}: {await response.Content.ReadAsStringAsync()}");
        return (await response.Content.ReadFromJsonAsync<T>(ApiJson.Options))!;
    }

    private static Task<TripDto> TripAsync(HttpResponseMessage response, HttpStatusCode expected = HttpStatusCode.OK) => ReadAsync<TripDto>(response, expected);

    private static object Stop(string name) => new { name, latitude = 41.89, longitude = 12.49, durationMinutes = 45, notes = "Biglietti all’ingresso", fixedTime = "10:30" };

    private static object Expense(string description, Guid paidBy, Guid? stopId = null, Guid? dayId = null) =>
        new { description, category = "Food", amount = 12, paidByUserId = paidBy, stopId, dayId };

    private async Task<(HttpClient Anna, UserDto AnnaUser, HttpClient Bruno, UserDto BrunoUser, TripDto Trip)> SharedTripAsync(string role = "Editor")
    {
        var (anna, annaUser) = await factory.CreateUserAsync();
        var (bruno, brunoUser) = await factory.CreateUserAsync();
        var trip = await TripAsync(await anna.PostAsJsonAsync("/api/trips", new { name = "Roma", startDate = "2027-04-10", endDate = "2027-04-12" }), HttpStatusCode.Created);
        trip = await TripAsync(await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = brunoUser.Email, role }));
        foreach (var name in new[] { "Colosseo", "Foro Romano", "Pantheon" })
            trip = await TripAsync(await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/stops", Stop(name)));
        return (anna, annaUser, bruno, brunoUser, trip);
    }

    private static async Task<TripHistoryDto> HistoryAsync(HttpClient client, Guid tripId, long? before = null) =>
        await ReadAsync<TripHistoryDto>(await client.GetAsync($"/api/trips/{tripId}/history{(before is null ? "" : $"?before={before}")}"));

    private static async Task<List<DeletedStopDto>> DeletedAsync(HttpClient client, Guid tripId) =>
        await ReadAsync<List<DeletedStopDto>>(await client.GetAsync($"/api/trips/{tripId}/deleted-stops"));

    private static Task<HttpResponseMessage> RestoreAsync(HttpClient client, Guid tripId, Guid stopId, Guid? dayId = null) =>
        client.PostAsJsonAsync($"/api/trips/{tripId}/stops/{stopId}/restore", new { dayId });

    private async Task<T> DbAsync<T>(Func<AppDbContext, Task<T>> action)
    {
        using var scope = factory.Services.CreateScope();
        return await action(scope.ServiceProvider.GetRequiredService<AppDbContext>());
    }

    [Fact]
    public async Task DeletedStop_ComesBackWhereItWas_WithReviewsAndLinks()
    {
        var (anna, annaUser, bruno, brunoUser, trip) = await SharedTripAsync();
        var url = $"/api/trips/{trip.Id}";
        var day = trip.Days[0];
        var foro = day.Stops[1];
        await TripAsync(await bruno.PutAsJsonAsync($"{url}/stops/{foro.Id}/reviews/{brunoUser.Id}", new { rating = 5, comment = "Splendido" }));
        trip = await TripAsync(await anna.PostAsJsonAsync($"{url}/expenses", Expense("Guida", annaUser.Id, foro.Id, day.Id)));
        var file = new ByteArrayContent(Encoding.ASCII.GetBytes("%PDF-1.4\n% prova\n"));
        file.Headers.ContentType = new("application/pdf");
        trip = await TripAsync(await anna.PostAsync($"{url}/attachments", new MultipartFormDataContent
        {
            { file, "file", "foro.pdf" }, { new StringContent(foro.Id.ToString()), "stopId" }, { new StringContent(day.Id.ToString()), "dayId" },
        }));
        var journeyId = await DbAsync(async db =>
        {
            var journey = new Journey { TripId = trip.Id, Date = day.Date, Placement = new JourneyPlacement(day.Id, foro.Id) };
            db.Journeys.Add(journey);
            await db.SaveChangesAsync();
            return journey.Id;
        });

        trip = await TripAsync(await bruno.DeleteAsync($"{url}/stops/{foro.Id}"));
        Assert.Equal(["Colosseo", "Pantheon"], trip.Days[0].Stops.Select(s => s.Name));
        Assert.Null(trip.Expenses.Single().StopId);
        var deleted = Assert.Single(await DeletedAsync(anna, trip.Id));
        Assert.Equal(("Foro Romano", day.Id, brunoUser.Id), (deleted.Name, deleted.DayId!.Value, deleted.DeletedByUserId!.Value));
        Assert.Equal(deleted.DeletedAt.AddDays(30), deleted.RestorableUntil);

        trip = await TripAsync(await RestoreAsync(anna, trip.Id, foro.Id));
        var back = trip.Days[0].Stops[1];
        Assert.Equal((foro.Id, "Foro Romano", 45, "Biglietti all’ingresso", foro.FixedTime), (back.Id, back.Name, back.DurationMinutes, back.Notes, back.FixedTime));
        Assert.Equal((foro.Latitude, foro.Longitude), (back.Latitude, back.Longitude));
        Assert.Equal(["Colosseo", "Foro Romano", "Pantheon"], trip.Days[0].Stops.Select(s => s.Name));
        Assert.Equal(foro.Id, trip.Expenses.Single().StopId);
        Assert.Equal(foro.Id, trip.Attachments.Single().StopId);
        Assert.Equal((5, "Splendido"), await DbAsync(async db =>
        {
            var review = await db.StopReviews.SingleAsync(r => r.StopId == foro.Id);
            return (review.Rating, review.Comment!);
        }));
        Assert.Equal(foro.Id, await DbAsync(async db => (await db.Journeys.SingleAsync(j => j.Id == journeyId)).Placement!.AfterStopId));
        Assert.Empty(await DeletedAsync(anna, trip.Id));

        // Una seconda richiesta (due persone insieme) non crea un doppione.
        Assert.Equal(HttpStatusCode.Conflict, (await RestoreAsync(bruno, trip.Id, foro.Id)).StatusCode);
        // Eliminata e recuperata di nuovo.
        await TripAsync(await anna.DeleteAsync($"{url}/stops/{foro.Id}"));
        trip = await TripAsync(await RestoreAsync(anna, trip.Id, foro.Id));
        Assert.Equal(3, trip.Days[0].Stops.Count);
    }

    [Fact]
    public async Task Restore_DoesNotTakeBackWhatWasLinkedElsewhere_NorVotesOfWhoLeft()
    {
        var (anna, annaUser, bruno, brunoUser, trip) = await SharedTripAsync();
        var url = $"/api/trips/{trip.Id}";
        var (colosseo, foro) = (trip.Days[0].Stops[0], trip.Days[0].Stops[1]);
        await TripAsync(await bruno.PutAsJsonAsync($"{url}/stops/{foro.Id}/reviews/{brunoUser.Id}", new { rating = 2 }));
        trip = await TripAsync(await anna.PostAsJsonAsync($"{url}/expenses", Expense("Guida", annaUser.Id, foro.Id, trip.Days[0].Id)));
        trip = await TripAsync(await anna.PostAsJsonAsync($"{url}/expenses", Expense("Acqua", annaUser.Id, foro.Id, trip.Days[0].Id)));
        await TripAsync(await anna.DeleteAsync($"{url}/stops/{foro.Id}"));
        var (guida, acqua) = (trip.Expenses.Single(e => e.Description == "Guida").Id, trip.Expenses.Single(e => e.Description == "Acqua").Id);
        await TripAsync(await anna.PutAsJsonAsync($"{url}/expenses/{guida}", Expense("Guida", annaUser.Id, colosseo.Id, trip.Days[0].Id)));
        await TripAsync(await anna.PutAsJsonAsync($"{url}/expenses/{acqua}", Expense("Acqua", annaUser.Id, null, trip.Days[1].Id)));
        Assert.Equal(HttpStatusCode.NoContent, (await anna.DeleteAsync($"{url}/members/{brunoUser.Id}")).StatusCode);

        trip = await TripAsync(await RestoreAsync(anna, trip.Id, foro.Id));
        Assert.Equal(colosseo.Id, trip.Expenses.Single(e => e.Id == guida).StopId);
        Assert.Equal((null, trip.Days[1].Id), (trip.Expenses.Single(e => e.Id == acqua).StopId, trip.Expenses.Single(e => e.Id == acqua).DayId!.Value));
        Assert.False(await DbAsync(db => db.StopReviews.AnyAsync(r => r.StopId == foro.Id)));
        Assert.Equal(HttpStatusCode.NotFound, (await RestoreAsync(bruno, trip.Id, foro.Id)).StatusCode);
    }

    [Fact]
    public async Task Restore_NeedsAnotherDay_IfItsDayIsGoneOrFull()
    {
        var (anna, _, _, _, trip) = await SharedTripAsync();
        var url = $"/api/trips/{trip.Id}";
        var last = trip.Days[2].Id;
        trip = await TripAsync(await anna.PostAsJsonAsync($"{url}/days/{last}/stops", Stop("Terme")));
        var terme = trip.Days[2].Stops.Single().Id;
        await TripAsync(await anna.DeleteAsync($"{url}/stops/{terme}"));
        trip = await TripAsync(await anna.PutAsJsonAsync(url, new { name = "Roma", startDate = "2027-04-10", endDate = "2027-04-11", confirmRemovedDays = true }));
        Assert.Null(Assert.Single(await DeletedAsync(anna, trip.Id)).DayId);
        Assert.Equal(HttpStatusCode.BadRequest, (await RestoreAsync(anna, trip.Id, terme)).StatusCode);

        // Giornata piena.
        await DbAsync(async db =>
        {
            db.Stops.AddRange(Enumerable.Range(0, 50).Select(i => new Stop
            {
                DayId = trip.Days[1].Id, Name = $"Tappa {i}", SortOrder = i, Location = new NetTopologySuite.Geometries.Point(12.4, 41.9) { SRID = 4326 },
            }));
            return await db.SaveChangesAsync();
        });
        Assert.Equal(HttpStatusCode.BadRequest, (await RestoreAsync(anna, trip.Id, terme, trip.Days[1].Id)).StatusCode);

        trip = await TripAsync(await RestoreAsync(anna, trip.Id, terme, trip.Days[0].Id));
        Assert.Equal("Terme", trip.Days[0].Stops[^1].Name);
    }

    [Fact]
    public async Task Restore_IsRefused_ToViewers_AndAfter30Days()
    {
        var (anna, _, bruno, _, trip) = await SharedTripAsync("Viewer");
        var stop = trip.Days[0].Stops[0].Id;
        await TripAsync(await anna.DeleteAsync($"/api/trips/{trip.Id}/stops/{stop}"));
        Assert.Single(await DeletedAsync(bruno, trip.Id));
        Assert.Equal(HttpStatusCode.Forbidden, (await RestoreAsync(bruno, trip.Id, stop)).StatusCode);

        // Scaduta ma non ancora ripulita.
        await DbAsync(db => db.DeletedStops.Where(d => d.StopId == stop).ExecuteUpdateAsync(s => s.SetProperty(d => d.DeletedAt, d => d.DeletedAt.AddDays(-30))));
        Assert.Empty(await DeletedAsync(anna, trip.Id));
        Assert.Equal(HttpStatusCode.Conflict, (await RestoreAsync(anna, trip.Id, stop)).StatusCode);

        var (stranger, _) = await factory.CreateUserAsync();
        Assert.Equal(HttpStatusCode.NotFound, (await stranger.GetAsync($"/api/trips/{trip.Id}/deleted-stops")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await stranger.GetAsync($"/api/trips/{trip.Id}/history")).StatusCode);
    }

    [Fact]
    public async Task DeletedAccount_LeavesNoVoteInTheCopies()
    {
        var (anna, _, bruno, brunoUser, trip) = await SharedTripAsync();
        var stop = trip.Days[0].Stops[0].Id;
        await TripAsync(await bruno.PutAsJsonAsync($"/api/trips/{trip.Id}/stops/{stop}/reviews/{brunoUser.Id}", new { rating = 1, comment = "Troppa coda" }));
        await TripAsync(await anna.DeleteAsync($"/api/trips/{trip.Id}/stops/{stop}"));
        var deleted = await bruno.PostAsJsonAsync("/api/me/delete", new { confirmation = brunoUser.DisplayName });
        Assert.True(deleted.IsSuccessStatusCode, await deleted.Content.ReadAsStringAsync());
        var copy = await DbAsync(db => db.DeletedStops.AsNoTracking().SingleAsync(d => d.StopId == stop));
        Assert.Empty(copy.ReviewedBy);
        Assert.Empty(copy.Content.Reviews);
    }

    [Fact]
    public async Task History_SaysWhoDidWhat_WithTheMostPreciseEntry()
    {
        var (anna, annaUser, bruno, brunoUser, trip) = await SharedTripAsync();
        var url = $"/api/trips/{trip.Id}";
        var (first, second) = (trip.Days[0], trip.Days[1]);
        var (colosseo, foro, pantheon) = (first.Stops[0].Id, first.Stops[1].Id, first.Stops[2].Id);
        await TripAsync(await bruno.PutAsJsonAsync($"{url}/stops/{colosseo}", new { name = "Colosseo", durationMinutes = 90 }));
        await TripAsync(await bruno.PostAsJsonAsync($"{url}/stops/{pantheon}/move", new { dayId = second.Id, position = 0 }));
        await TripAsync(await bruno.PostAsJsonAsync($"{url}/stops/{foro}/move", new { position = 0 }));
        await TripAsync(await bruno.PostAsJsonAsync($"{url}/days/{first.Id}/swap", new { otherDayId = second.Id }));
        await TripAsync(await bruno.DeleteAsync($"{url}/stops/{foro}"));
        await TripAsync(await anna.PostAsJsonAsync($"{url}/stops/{foro}/restore", new { }));
        await TripAsync(await anna.PostAsJsonAsync($"{url}/checklist/batch", new { items = new[] { new { kind = "Todo", text = "Uno" }, new { kind = "Todo", text = "Due" } } }));
        trip = await TripAsync(await anna.PostAsJsonAsync($"{url}/expenses", Expense("Gelato", annaUser.Id)));
        var expense = trip.Expenses.Single().Id;
        await TripAsync(await anna.PutAsJsonAsync($"{url}/expenses/{expense}", Expense("Gelati", annaUser.Id)));
        await TripAsync(await anna.DeleteAsync($"{url}/expenses/{expense}"));
        await TripAsync(await anna.PutAsJsonAsync(url, new { name = "Roma bella", startDate = "2027-04-10", endDate = "2027-04-12" }));

        var history = await HistoryAsync(bruno, trip.Id);
        Assert.Null(history.Before);
        Assert.Equal(
        [
            (annaUser.Id, HistoryKind.Trip, HistoryAction.Modified, null, 1),
            (annaUser.Id, HistoryKind.Expense, HistoryAction.Deleted, null, 1),
            (annaUser.Id, HistoryKind.Expense, HistoryAction.Modified, null, 1),
            (annaUser.Id, HistoryKind.Expense, HistoryAction.Added, null, 1),
            (annaUser.Id, HistoryKind.Checklist, HistoryAction.Added, null, 2),
            (annaUser.Id, HistoryKind.Stop, HistoryAction.Restored, "Foro Romano", 1),
            (brunoUser.Id, HistoryKind.Stop, HistoryAction.Deleted, "Foro Romano", 1),
            (brunoUser.Id, HistoryKind.Day, HistoryAction.Swapped, null, 2),
            (brunoUser.Id, HistoryKind.Day, HistoryAction.Reordered, null, 1),
            (brunoUser.Id, HistoryKind.Stop, HistoryAction.Moved, "Pantheon", 1),
            (brunoUser.Id, HistoryKind.Stop, HistoryAction.Modified, "Colosseo", 1),
            (annaUser.Id, HistoryKind.Stop, HistoryAction.Added, "Pantheon", 1),
            (annaUser.Id, HistoryKind.Stop, HistoryAction.Added, "Foro Romano", 1),
            (annaUser.Id, HistoryKind.Stop, HistoryAction.Added, "Colosseo", 1),
            (annaUser.Id, HistoryKind.Member, HistoryAction.Added, brunoUser.DisplayName, 1),
        ], history.Entries.Select(e => (e.UserId, e.Kind, e.Action, e.Subject, e.Count)).ToList());
        Assert.Equal([first.Date, second.Date], history.Entries.Single(e => e.Action == HistoryAction.Swapped).Dates);
        Assert.Equal(annaUser.DisplayName, history.Entries[0].UserName);

        // Uscita: una voce sola, "è uscito".
        Assert.Equal(HttpStatusCode.NoContent, (await bruno.DeleteAsync($"{url}/members/{brunoUser.Id}")).StatusCode);
        var left = (await HistoryAsync(anna, trip.Id)).Entries[0];
        Assert.Equal((brunoUser.Id, HistoryKind.Member, HistoryAction.Left), (left.UserId, left.Kind, left.Action));
    }

    [Fact]
    public async Task History_LeavesOutPersonalThings()
    {
        var (anna, annaUser, bruno, brunoUser, trip) = await SharedTripAsync("Viewer");
        var url = $"/api/trips/{trip.Id}";
        var stop = trip.Days[0].Stops[0].Id;
        trip = await TripAsync(await anna.PostAsJsonAsync($"{url}/checklist", new { kind = "Packing", text = "Medicine", perPerson = true }));
        trip = await TripAsync(await anna.PostAsJsonAsync($"{url}/proposals", new { question = "Cena?", options = new[] { new { text = "Pizza" }, new { text = "Sushi" } } }));
        var known = (await HistoryAsync(anna, trip.Id)).Entries.Count;

        await TripAsync(await bruno.PutAsJsonAsync($"{url}/stops/{stop}/reviews/{brunoUser.Id}", new { rating = 1, comment = "Brutto" }));
        await TripAsync(await bruno.PostAsJsonAsync($"{url}/diary", new { dayId = trip.Days[0].Id, text = "Caro diario" }));
        await TripAsync(await bruno.PutAsJsonAsync($"{url}/checklist/{trip.Checklist.Single().Id}/done/{brunoUser.Id}", new { }));
        var proposal = trip.Proposals.Single();
        await TripAsync(await bruno.PutAsJsonAsync($"{url}/proposals/{proposal.Id}/votes/{brunoUser.Id}", new { optionIds = new[] { proposal.Options[0].Id } }));
        await TripAsync(await anna.PutAsJsonAsync($"{url}/stops/{stop}/visit", new { }));

        Assert.Equal(known, (await HistoryAsync(anna, trip.Id)).Entries.Count);
    }

    [Fact]
    public async Task History_ComesInPages()
    {
        var (anna, annaUser, _, _, trip) = await SharedTripAsync();
        await DbAsync(async db =>
        {
            db.TripChanges.AddRange(Enumerable.Range(1000, 60).Select(v => new TripChange
            {
                TripId = trip.Id, Version = v, Entity = "budget", EntityId = trip.Id, Op = "upsert", UserId = annaUser.Id, CreatedAt = factory.Clock.GetUtcNow(),
            }));
            return await db.SaveChangesAsync();
        });
        var page = await HistoryAsync(anna, trip.Id);
        Assert.Equal((50, 1010L), (page.Entries.Count, page.Before));
        var next = await HistoryAsync(anna, trip.Id, page.Before);
        // Le altre dieci, il partecipante e le tre tappe.
        Assert.Equal((14, null), (next.Entries.Count, next.Before));
        Assert.Equal(1009, next.Entries[0].Version);
    }
}
