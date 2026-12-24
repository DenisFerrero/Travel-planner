using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using TravelPlanner.Application.Auth;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Exports;
using TravelPlanner.Application.Notifications;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Notifications;
using TravelPlanner.Domain.Trips;
using TravelPlanner.Infrastructure.Persistence;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Trips;

/// <summary>Più persone sullo stesso viaggio: conti, avvisi, diario e uscite che si incrociano.</summary>
public class CollaborationTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private sealed record Person(HttpClient Http, Guid Id, string Email);

    private static async Task<TripDto> Read(HttpResponseMessage response)
    {
        Assert.True(response.IsSuccessStatusCode, $"{(int)response.StatusCode}: {await response.Content.ReadAsStringAsync()}");
        return (await response.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
    }

    private async Task<T> Db<T>(Func<AppDbContext, Task<T>> query)
    {
        using var scope = factory.Services.CreateScope();
        return await query(scope.ServiceProvider.GetRequiredService<AppDbContext>());
    }

    private static async Task<List<NotificationDto>> Notes(Person p) =>
        (await p.Http.GetFromJsonAsync<NotificationsPageDto>("/api/notifications", ApiJson.Options))!.Items;

    private async Task<Person> PersonAsync()
    {
        var (http, user) = await factory.CreateUserAsync();
        return new Person(http, user.Id, user.Email);
    }

    /// <summary>Viaggio del proprietario (il primo) con altre persone nei ruoli indicati.</summary>
    private async Task<(List<Person> People, TripDto Trip)> TripAsync(params string[] roles)
    {
        List<Person> people = [await PersonAsync()];
        var trip = await Read(await people[0].Http.PostAsJsonAsync("/api/trips", new { name = "Porto", startDate = "2027-06-01", endDate = "2027-06-03" }));
        foreach (var role in roles)
        {
            people.Add(await PersonAsync());
            trip = await Read(await people[0].Http.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = people[^1].Email, role }));
        }
        return (people, trip);
    }

    private static object Expense(Guid paidBy, decimal amount) => new { description = "Hotel", category = "Lodging", amount, paidByUserId = paidBy };

    private static object Settlement(Guid from, Guid to, decimal amount, long? baseVersion) =>
        new { description = "Rimborso", category = "Settlement", amount, paidByUserId = from, splitBetween = new[] { to }, baseVersion };

    // ---- Conti

    [Fact]
    public async Task TheSameSettlement_RecordedByBothPeople_CountsOnce()
    {
        var (p, trip) = await TripAsync("Editor", "Editor");
        var url = $"/api/trips/{trip.Id}/expenses";
        trip = await Read(await p[0].Http.PostAsJsonAsync(url, Expense(p[0].Id, 90m)));

        await Read(await p[1].Http.PostAsJsonAsync(url, Settlement(p[1].Id, p[0].Id, 30m, trip.Version)));
        var second = await p[0].Http.PostAsJsonAsync(url, Settlement(p[1].Id, p[0].Id, 30m, trip.Version));
        Assert.Equal(HttpStatusCode.Conflict, second.StatusCode);

        // Un'altra coppia non c'entra, e con i conti aggiornati un altro rimborso è voluto.
        await Read(await p[0].Http.PostAsJsonAsync(url, Settlement(p[2].Id, p[0].Id, 30m, trip.Version)));
        trip = (await p[0].Http.GetFromJsonAsync<TripDto>($"/api/trips/{trip.Id}", ApiJson.Options))!;
        await Read(await p[0].Http.PostAsJsonAsync(url, Settlement(p[1].Id, p[0].Id, 5m, trip.Version)));
    }

    [Theory]
    [InlineData("IDR", 12_000_000, 0.0000531, HttpStatusCode.OK)]
    [InlineData("VND", 15_000_000, 0.0000341, HttpStatusCode.OK)]
    [InlineData("VND", 1_000_000_001, 0.0000341, HttpStatusCode.BadRequest)]
    [InlineData("VND", 900_000_000, 34_100, HttpStatusCode.BadRequest)]
    public async Task LargeAmounts_InSmallCurrencies(string currency, int amount, double rate, HttpStatusCode expected)
    {
        var (p, trip) = await TripAsync();
        var response = await p[0].Http.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses",
            new { description = "Hotel", category = "Lodging", amount, currency, exchangeRate = rate, paidByUserId = p[0].Id });
        Assert.Equal(expected, response.StatusCode);
    }

    [Fact]
    public async Task BudgetAlert_IsNotRepeated_AndFollowsTheBudget()
    {
        var (p, trip) = await TripAsync("Editor");
        async Task<List<NotificationKind>> Kinds() =>
            [.. (await Notes(p[1])).Select(n => n.Kind).Where(k => k is NotificationKind.BudgetAlmostReached or NotificationKind.BudgetExceeded)];
        Task<TripDto> Budget(decimal total) => Task.Run(async () => await Read(await p[0].Http.PutAsJsonAsync($"/api/trips/{trip.Id}/budget", new { total, perPerson = false })));

        await Budget(100m);
        trip = await Read(await p[0].Http.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses", Expense(p[0].Id, 100m)));
        var url = $"/api/trips/{trip.Id}/expenses/{trip.Expenses[0].Id}";
        // Speso tutto, ma non oltre.
        Assert.Equal([NotificationKind.BudgetAlmostReached], await Kinds());
        foreach (var amount in new[] { 50m, 95m, 50m, 95m })
            await Read(await p[0].Http.PutAsJsonAsync(url, Expense(p[0].Id, amount)));
        Assert.Single(await Kinds());

        // Budget alzato e poi portato sotto lo speso.
        await Budget(1000m);
        Assert.Single(await Kinds());
        await Budget(80m);
        Assert.Equal([NotificationKind.BudgetExceeded, NotificationKind.BudgetAlmostReached], await Kinds());
    }

    // ---- Avvisi

    [Fact]
    public async Task DelaysOfTwoTicketsWithoutNumber_AreTwoNotifications_AndAnUpdateReplacesItsOwn()
    {
        var (p, trip) = await TripAsync("Editor");
        object Train(string from, string to, double lon, string dep, string arr) => new
        {
            kind = "Train", from = new { name = from, latitude = 38.7, longitude = lon }, to = new { name = to, latitude = 38.8, longitude = lon + 0.4 },
            departureDate = "2027-06-02", departureTime = dep, arrivalDate = "2027-06-02", arrivalTime = arr,
        };
        trip = await Read(await p[0].Http.PostAsJsonAsync($"/api/trips/{trip.Id}/journeys",
            new { id = Guid.NewGuid(), legs = new[] { Train("Lisbona", "Entroncamento", -9.1, "08:00", "09:00"), Train("Entroncamento", "Porto", -8.6, "10:00", "12:00") } }));
        var journey = trip.Journeys.Single();
        async Task Delay(int leg, int minutes) =>
            await Read(await p[0].Http.PutAsJsonAsync($"/api/trips/{trip.Id}/journeys/{journey.Id}/legs/{journey.Legs[leg].Id}/delay", new { minutes }));
        async Task<List<decimal?>> Delays() => [.. (await Notes(p[1])).Where(n => n.Kind == NotificationKind.JourneyDelayed).Select(n => n.Amount).Order()];

        await Delay(0, 15);
        await Delay(1, 40);
        Assert.Equal([15m, 40m], await Delays());
        await Delay(1, 50);
        Assert.Equal([15m, 50m], await Delays());
    }

    [Fact]
    public async Task MarkRead_WithAnEmptyList_MarksNothing()
    {
        var (p, trip) = await TripAsync("Editor");
        Assert.NotEmpty(await Notes(p[1]));
        async Task<int> Mark(object body) =>
            (await (await p[1].Http.PostAsJsonAsync("/api/notifications/read", body)).Content.ReadFromJsonAsync<UnreadCountDto>(ApiJson.Options))!.Count;
        Assert.Equal(1, await Mark(new { ids = Array.Empty<Guid>() }));
        Assert.Equal(0, await Mark(new { tripId = trip.Id }));
    }

    [Fact]
    public void PushPayload_StaysWithinTheLimit_InAnyAlphabet()
    {
        var notification = new Notification { TripName = new string('京', 120), ActorName = "", Kind = NotificationKind.ExpenseAdded, TripId = Guid.NewGuid() };
        var small = PushService.Payload(notification, "Пример");
        Assert.Equal("Пример", JsonDocument.Parse(small).RootElement.GetProperty("body").GetString());
        Assert.DoesNotContain("\\u", System.Text.Encoding.UTF8.GetString(small));

        var large = PushService.Payload(notification, new string('都', 3000));
        Assert.InRange(large.Length, 1000, PushService.MaxPayloadBytes);
        Assert.EndsWith("…", JsonDocument.Parse(large).RootElement.GetProperty("body").GetString());
    }

    [Fact]
    public async Task Push_ARefusedMessage_KeepsThePhone_AWrongTokenDoesNot()
    {
        var (p, trip) = await TripAsync("Editor");
        async Task<string> Register(string prefix)
        {
            var token = $"{prefix}-token-{Guid.NewGuid():N}";
            Assert.Equal(HttpStatusCode.NoContent, (await p[1].Http.PutAsJsonAsync("/api/push",
                new { kind = "Fcm", address = token, key = Convert.ToBase64String(new byte[32]), language = "it" })).StatusCode);
            return token;
        }
        var (rejected, malformed) = (await Register("rejected"), await Register("malformed"));
        await Read(await p[0].Http.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses", Expense(p[0].Id, 10m)));

        for (var i = 0; i < 100 && await Db(db => db.PushTargets.AnyAsync(t => t.Address == malformed)); i++)
            await Task.Delay(50);
        Assert.Equal([rejected], await Db(db => db.PushTargets.Where(t => t.UserId == p[1].Id).Select(t => t.Address).ToListAsync()));
    }

    [Fact]
    public async Task Push_KeepsAtMostTwentyDevices_AndOnlyTheStandardPort()
    {
        var person = await PersonAsync();
        var first = "";
        for (var i = 0; i < PushService.MaxDevices + 2; i++)
        {
            var token = $"fcm-token-{Guid.NewGuid():N}";
            first = i == 0 ? token : first;
            Assert.Equal(HttpStatusCode.NoContent, (await person.Http.PutAsJsonAsync("/api/push",
                new { kind = "Fcm", address = token, key = Convert.ToBase64String(new byte[32]), language = "it" })).StatusCode);
            // L'orologio dei test può essere fermo: l'ordine lo dà la data salvata.
            var age = TimeSpan.FromMinutes(PushService.MaxDevices + 2 - i);
            await Db(db => db.PushTargets.Where(t => t.Address == token).ExecuteUpdateAsync(s => s.SetProperty(t => t.SeenAt, t => t.SeenAt - age)));
        }
        var kept = await Db(db => db.PushTargets.Where(t => t.UserId == person.Id).Select(t => t.Address).ToListAsync());
        Assert.Equal(PushService.MaxDevices, kept.Count);
        Assert.DoesNotContain(first, kept);

        var key = new byte[65];
        key[0] = 4;
        var response = await person.Http.PutAsJsonAsync("/api/push", new
        {
            kind = "Web", address = "https://fcm.googleapis.com:8443/fcm/send/abc", language = "it",
            key = System.Buffers.Text.Base64Url.EncodeToString(key), auth = System.Buffers.Text.Base64Url.EncodeToString(new byte[16]),
        });
        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
    }

    // ---- Diario

    [Fact]
    public async Task Diary_OwnerRemovesOnlyEntriesOfWhoLeft_AndEachPersonHasALimit()
    {
        var (p, trip) = await TripAsync("Editor", "Editor");
        var url = $"/api/trips/{trip.Id}/diary";
        trip = await Read(await p[1].Http.PostAsJsonAsync(url, new { dayId = trip.Days[0].Id, text = "Che vento!" }));
        var entry = $"{url}/{trip.Diary!.Single().Id}";
        Assert.Equal(HttpStatusCode.Forbidden, (await p[0].Http.DeleteAsync(entry)).StatusCode);

        (await p[1].Http.DeleteAsync($"/api/trips/{trip.Id}/members/{p[1].Id}")).EnsureSuccessStatusCode();
        Assert.Equal(HttpStatusCode.Forbidden, (await p[2].Http.DeleteAsync(entry)).StatusCode);
        Assert.Empty((await Read(await p[0].Http.DeleteAsync(entry))).Diary!);

        // Il limite è di ciascuno: chi l'ha raggiunto non lo toglie agli altri.
        await Db(async db =>
        {
            for (var i = 0; i < DiaryEntry.MaxEntriesPerPersonPerDay; i++)
                db.DiaryEntries.Add(new DiaryEntry { TripId = trip.Id, DayId = trip.Days[0].Id, UserId = p[2].Id, Text = "x" });
            return await db.SaveChangesAsync();
        });
        var entryBody = new { dayId = trip.Days[0].Id, text = "Ancora una" };
        Assert.Equal(HttpStatusCode.BadRequest, (await p[2].Http.PostAsJsonAsync(url, entryBody)).StatusCode);
        await Read(await p[0].Http.PostAsJsonAsync(url, entryBody));
    }

    // ---- Uscite

    [Fact]
    public async Task ATripSomeoneHasJustJoined_IsNotDeletedAsAPersonalOne()
    {
        var (p, trip) = await TripAsync("Viewer");
        using (var scope = factory.Services.CreateScope())
        {
            var trips = scope.ServiceProvider.GetRequiredService<TripService>();
            Assert.Equal(ServiceError.Conflict, (await trips.DeleteAsync(p[0].Id, trip.Id, onlyIfAlone: true)).Error);
        }
        // L'account se ne va, il viaggio resta a chi c'è.
        var name = await Db(db => db.Users.Where(u => u.Id == p[0].Id).Select(u => u.DisplayName).SingleAsync());
        Assert.Equal(HttpStatusCode.NoContent, (await p[0].Http.PostAsJsonAsync("/api/me/delete", new { confirmation = name })).StatusCode);
        var left = (await p[1].Http.GetFromJsonAsync<TripDto>($"/api/trips/{trip.Id}", ApiJson.Options))!;
        Assert.Equal((p[1].Id, TripRole.Owner), (left.Members.Single().UserId, left.Members.Single().Role));
    }

    [Fact]
    public async Task TwoOwnersDeletingTheirAccountsTogether_LeaveNoOrphanTrip()
    {
        for (var round = 0; round < 6; round++)
        {
            var (p, trip) = await TripAsync("Owner", "Viewer");
            var names = await Db(db => db.Users.Where(u => u.Id == p[0].Id || u.Id == p[1].Id).ToDictionaryAsync(u => u.Id, u => u.DisplayName));
            var results = await Task.WhenAll(p.Take(2).Select(x => x.Http.PostAsJsonAsync("/api/me/delete", new { confirmation = names[x.Id] })));
            Assert.All(results, r => Assert.Equal(HttpStatusCode.NoContent, r.StatusCode));
            var members = await Db(db => db.TripMembers.Where(m => m.TripId == trip.Id).ToListAsync());
            Assert.Equal((p[2].Id, TripRole.Owner), (members.Single().UserId, members.Single().Role));
        }
    }

    [Fact]
    public async Task ADeletedAccount_GetsNoMoreNotifications()
    {
        var (p, trip) = await TripAsync("Editor", "Editor");
        trip = await Read(await p[0].Http.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses", Expense(p[1].Id, 60m)));
        var name = await Db(db => db.Users.Where(u => u.Id == p[1].Id).Select(u => u.DisplayName).SingleAsync());
        Assert.Equal(HttpStatusCode.NoContent, (await p[1].Http.PostAsJsonAsync("/api/me/delete", new { confirmation = name })).StatusCode);

        await Read(await p[0].Http.PutAsJsonAsync($"/api/trips/{trip.Id}/expenses/{trip.Expenses[0].Id}", Expense(p[1].Id, 70m)));
        Assert.Equal(0, await Db(db => db.Notifications.CountAsync(n => n.UserId == p[1].Id)));
        Assert.Contains(await Notes(p[2]), n => n.Kind == NotificationKind.ExpenseChanged);
    }

    // ---- Calendario e sessione

    [Fact]
    public async Task CalendarFeed_LeavesOutJourneysOfOthers()
    {
        var (p, trip) = await TripAsync("Editor");
        object Taxi(string to, Guid passenger) => new
        {
            id = Guid.NewGuid(), date = "2027-06-01", departAt = "09:00",
            legs = new[] { new { kind = "Taxi", from = new { name = "Hotel", latitude = 41.15, longitude = -8.61 }, to = new { name = to, latitude = 41.24, longitude = -8.67 }, passengerIds = new[] { passenger } } },
        };
        await Read(await p[0].Http.PostAsJsonAsync($"/api/trips/{trip.Id}/journeys", Taxi("Cantina", p[0].Id)));
        await Read(await p[0].Http.PostAsJsonAsync($"/api/trips/{trip.Id}/journeys", Taxi("Museo", p[1].Id)));

        var feed = (await (await p[0].Http.PostAsync("/api/me/calendar", null)).Content.ReadFromJsonAsync<CalendarFeedDto>(ApiJson.Options))!;
        var ics = (await factory.CreateClient().GetStringAsync(feed.Url)).Replace("\r\n ", "");
        Assert.Contains("Cantina", ics);
        Assert.DoesNotContain("Museo", ics);
    }

    [Theory]
    [InlineData("same-site", "https://altro.example.com", true)]
    [InlineData("cross-site", null, true)]
    [InlineData("same-origin", null, false)]
    [InlineData(null, null, false)]
    public async Task SessionCookie_IsNotUsedByOtherSites(string? site, string? origin, bool refused)
    {
        foreach (var path in new[] { "/api/auth/refresh", "/api/auth/logout" })
        {
            using var request = new HttpRequestMessage(HttpMethod.Post, path) { Content = JsonContent.Create(new { }) };
            request.Headers.Add("Cookie", "tp_refresh=non-valido");
            if (site is not null)
                request.Headers.Add("Sec-Fetch-Site", site);
            if (origin is not null)
                request.Headers.Add("Origin", origin);
            var response = await factory.CreateClient().SendAsync(request);
            Assert.Equal(refused, response.StatusCode == HttpStatusCode.Forbidden);
            // Il rifiuto non toglie il cookie: altrimenti si potrebbe comunque far uscire la persona.
            Assert.Equal(!refused, response.Headers.Contains("Set-Cookie"));
        }
    }

    [Fact]
    public void BlockedAccounts_AreRememberedAsLongAsTheirTokens()
    {
        var revoked = new RevokedUsers(TimeProvider.System) { Memory = TimeSpan.FromHours(4) };
        Assert.Equal(TimeSpan.FromHours(4), revoked.Memory);
        Assert.True(factory.Services.GetRequiredService<RevokedUsers>().Memory >= TimeSpan.FromHours(1));
    }
}
