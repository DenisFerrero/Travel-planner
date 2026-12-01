using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Exports;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Users;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Trips;

public class CalendarFeedTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static async Task<T> Read<T>(HttpResponseMessage response)
    {
        Assert.True(response.IsSuccessStatusCode, await response.Content.ReadAsStringAsync());
        return (await response.Content.ReadFromJsonAsync<T>(ApiJson.Options))!;
    }

    private static async Task<TripDto> TripAsync(HttpClient owner, string name, string stop)
    {
        var trip = await Read<TripDto>(await owner.PostAsJsonAsync("/api/trips", new { name, startDate = "2027-03-10", endDate = "2027-03-11" }));
        return await Read<TripDto>(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/stops",
            new { name = stop, latitude = 45.0690, longitude = 7.6933, notes = "Biglietti" }));
    }

    private static async Task<string> CreateLinkAsync(HttpClient client)
    {
        var feed = await Read<CalendarFeedDto>(await client.PostAsync("/api/me/calendar", null));
        Assert.NotNull(feed.Url);
        Assert.Matches("^/api/calendar/[0-9a-f]{32}/[0-9A-F]{64}\\.ics$", feed.Url);
        return feed.Url!;
    }

    private async Task UpdateUserAsync(Guid userId, Action<User> change)
    {
        using var scope = factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<IAppDbContext>();
        change(await db.Users.SingleAsync(u => u.Id == userId));
        await db.SaveChangesAsync();
    }

    [Fact]
    public async Task Feed_HasTheTripsOfThePerson_AndRefreshesItself()
    {
        var (anna, annaUser) = await factory.CreateUserAsync();
        var (marco, marcoUser) = await factory.CreateUserAsync();
        await TripAsync(anna, "Torino, d'inverno", "Mole Antonelliana");
        var shared = await TripAsync(marco, "Roma", "Colosseo");
        await Read<TripDto>(await marco.PostAsJsonAsync($"/api/trips/{shared.Id}/members", new { email = annaUser.Email, role = "Viewer" }));
        await TripAsync(marco, "Solo Marco", "Pantheon");

        var url = await CreateLinkAsync(anna);
        var response = await factory.CreateClient().GetAsync(url);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Equal("text/calendar", response.Content.Headers.ContentType!.MediaType);
        var ics = (await response.Content.ReadAsStringAsync()).Replace("\r\n ", "");

        Assert.Contains("REFRESH-INTERVAL;VALUE=DURATION:PT60M\r\n", ics);
        Assert.Contains("X-PUBLISHED-TTL:PT60M\r\n", ics);
        Assert.Contains("SUMMARY:Mole Antonelliana", ics);
        Assert.Contains("SUMMARY:Colosseo", ics);
        Assert.DoesNotContain("Pantheon", ics);
        Assert.Contains("DESCRIPTION:Viaggio: Torino\\, d'inverno\\n", ics);
        Assert.Contains("DESCRIPTION:Viaggio: Roma\\n", ics);
        // Anche chi ha appena aperto il link non vede il calendario di un'altra persona con la propria chiave.
        Assert.Equal(HttpStatusCode.NotFound, (await factory.CreateClient().GetAsync(url.Replace(annaUser.Id.ToString("N"), marcoUser.Id.ToString("N")))).StatusCode);
    }

    [Fact]
    public async Task Feed_AnswersNotModified_UntilTheProgramChanges()
    {
        var (owner, _) = await factory.CreateUserAsync();
        var trip = await TripAsync(owner, "Torino", "Mole Antonelliana");
        var url = await CreateLinkAsync(owner);
        var calendar = factory.CreateClient();

        var first = await calendar.GetAsync(url);
        var etag = first.Headers.ETag!;
        Assert.True(first.Headers.CacheControl is { NoCache: true, Private: true });

        var again = new HttpRequestMessage(HttpMethod.Get, url);
        again.Headers.IfNoneMatch.Add(etag);
        Assert.Equal(HttpStatusCode.NotModified, (await calendar.SendAsync(again)).StatusCode);

        // Una nuova tappa cambia il file.
        await Read<TripDto>(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[1].Id}/stops", new { name = "Museo Egizio", latitude = 45.0684, longitude = 7.6844 }));
        var changed = new HttpRequestMessage(HttpMethod.Get, url);
        changed.Headers.IfNoneMatch.Add(etag);
        var response = await calendar.SendAsync(changed);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.NotEqual(etag, response.Headers.ETag);
        Assert.Contains("Museo Egizio", await response.Content.ReadAsStringAsync());

        Assert.Equal(HttpStatusCode.OK, (await calendar.SendAsync(new HttpRequestMessage(HttpMethod.Head, url))).StatusCode);
    }

    [Fact]
    public async Task Feed_IsInTheLanguageOfThePerson()
    {
        var (owner, _) = await factory.CreateUserAsync();
        var trip = await TripAsync(owner, "Torino", "Mole Antonelliana");
        await Read<TripDto>(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/lodgings", new { name = "Hotel Porta Nuova", latitude = 45.0625, longitude = 7.6781, checkIn = "2027-03-10", nights = 1 }));
        (await owner.PatchAsJsonAsync("/api/me", new { locale = "en" })).EnsureSuccessStatusCode();

        var ics = await factory.CreateClient().GetStringAsync(await CreateLinkAsync(owner));
        Assert.Contains("SUMMARY:Stay: Hotel Porta Nuova", ics);
        Assert.Contains("DESCRIPTION:Trip: Torino", ics);
    }

    [Fact]
    public async Task NewLink_ReplacesTheOldOne_AndRevokingStopsIt()
    {
        var (owner, _) = await factory.CreateUserAsync();
        Assert.Null((await Read<CalendarFeedDto>(await owner.GetAsync("/api/me/calendar"))).Url);

        var first = await CreateLinkAsync(owner);
        Assert.Equal(first, (await Read<CalendarFeedDto>(await owner.GetAsync("/api/me/calendar"))).Url);
        var second = await CreateLinkAsync(owner);
        Assert.NotEqual(first, second);
        var calendar = factory.CreateClient();
        Assert.Equal(HttpStatusCode.NotFound, (await calendar.GetAsync(first)).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await calendar.GetAsync(second)).StatusCode);

        Assert.Null((await Read<CalendarFeedDto>(await owner.DeleteAsync("/api/me/calendar"))).Url);
        Assert.Null((await Read<CalendarFeedDto>(await owner.GetAsync("/api/me/calendar"))).Url);
        Assert.Equal(HttpStatusCode.NotFound, (await calendar.GetAsync(second)).StatusCode);

        // Un link nuovo dopo il ritiro non riattiva nessuno dei precedenti.
        var third = await CreateLinkAsync(owner);
        Assert.NotEqual(second, third);
        Assert.Equal(HttpStatusCode.NotFound, (await calendar.GetAsync(first)).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await calendar.GetAsync(second)).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await calendar.GetAsync(third)).StatusCode);
    }

    [Fact]
    public async Task Link_StopsWorking_ForBlockedOrLongAbsentPeople()
    {
        var (owner, user) = await factory.CreateUserAsync();
        var url = await CreateLinkAsync(owner);
        var calendar = factory.CreateClient();

        await UpdateUserAsync(user.Id, u => u.IsActive = false);
        Assert.Equal(HttpStatusCode.NotFound, (await calendar.GetAsync(url)).StatusCode);
        await UpdateUserAsync(user.Id, u => u.IsActive = true);
        Assert.Equal(HttpStatusCode.OK, (await calendar.GetAsync(url)).StatusCode);

        // Nessun accesso con Authelia da più di 90 giorni: forse è stato tolto dal gruppo in lldap.
        await UpdateUserAsync(user.Id, u => u.IdentityCheckedAt = factory.Clock.GetUtcNow().AddDays(-91));
        Assert.Equal(HttpStatusCode.NotFound, (await calendar.GetAsync(url)).StatusCode);
        // Al primo accesso riparte, con lo stesso link.
        await UpdateUserAsync(user.Id, u => u.IdentityCheckedAt = factory.Clock.GetUtcNow());
        Assert.Equal(HttpStatusCode.OK, (await calendar.GetAsync(url)).StatusCode);
    }

    [Fact]
    public async Task Link_NeedsTheRightKey_AndTheManagementNeedsLogin()
    {
        var (owner, _) = await factory.CreateUserAsync();
        var url = await CreateLinkAsync(owner);
        var anonymous = factory.CreateClient();

        Assert.Equal(HttpStatusCode.NotFound, (await anonymous.GetAsync(url[..^5] + (url[^5] == '0' ? "1" : "0") + ".ics")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await anonymous.GetAsync(url[..url.LastIndexOf('/')] + "/nonesadecimale.ics")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await anonymous.GetAsync($"/api/calendar/{Guid.NewGuid():N}/{new string('A', 64)}.ics")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await anonymous.GetAsync("/api/me/calendar")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await anonymous.PostAsync("/api/me/calendar", null)).StatusCode);
    }

    [Fact]
    public void Feed_WithoutTrips_IsAnEmptyCalendar()
    {
        var ics = System.Text.Encoding.UTF8.GetString(IcsWriter.WriteFeed("Travel Planner", [], ExportTexts.For("it"), TimeSpan.FromHours(1)));
        Assert.StartsWith("BEGIN:VCALENDAR\r\n", ics);
        Assert.DoesNotContain("BEGIN:VEVENT", ics);
        Assert.EndsWith("END:VCALENDAR\r\n", ics);
    }
}
