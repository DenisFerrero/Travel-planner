using System.Net.Http.Json;
using TravelPlanner.Application.Notifications;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Notifications;
using TravelPlanner.Domain.Trips;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Trips;

public class NotificationTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static async Task<TripDto> Read(HttpResponseMessage response)
    {
        Assert.True(response.IsSuccessStatusCode, await response.Content.ReadAsStringAsync());
        return (await response.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
    }

    private static async Task<NotificationsPageDto> ListAsync(HttpClient client, string query = "") =>
        (await client.GetFromJsonAsync<NotificationsPageDto>($"/api/notifications{query}", ApiJson.Options))!;

    private static async Task<int> UnreadAsync(HttpClient client) =>
        (await client.GetFromJsonAsync<UnreadCountDto>("/api/notifications/unread", ApiJson.Options))!.Count;

    /// <summary>Viaggio con un'altra partecipante (Editor).</summary>
    private async Task<(HttpClient Owner, HttpClient Editor, Guid EditorId, TripDto Trip)> SharedTripAsync()
    {
        var (owner, _) = await factory.CreateUserAsync();
        var (editor, editorUser) = await factory.CreateUserAsync();
        var trip = await Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Napoli", startDate = "2027-05-01", endDate = "2027-05-02" }));
        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = editorUser.Email, role = "Editor" }));
        return (owner, editor, editorUser.Id, trip);
    }

    private static Task<HttpResponseMessage> AddStopAsync(HttpClient client, TripDto trip, string name) =>
        client.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/stops", new { name, latitude = 40.85, longitude = 14.25 });

    [Fact]
    public async Task PlanChanges_AreGroupedPerAuthor_UntilRead()
    {
        var (owner, editor, _, trip) = await SharedTripAsync();

        var added = Assert.Single((await ListAsync(editor)).Items);
        Assert.Equal((NotificationKind.MemberAdded, TripRole.Editor, "Napoli"), (added.Kind, added.Role, added.TripName));

        await Read(await AddStopAsync(owner, trip, "Castel dell'Ovo"));
        await Read(await AddStopAsync(owner, trip, "Spaccanapoli"));

        var page = await ListAsync(editor);
        Assert.Equal(2, page.UnreadCount);
        var changed = page.Items[0];
        Assert.Equal((NotificationKind.TripChanged, 2, trip.Id), (changed.Kind, changed.Count, changed.TripId));
        Assert.False(string.IsNullOrEmpty(changed.ActorName));
        // Chi modifica non riceve notifiche delle proprie modifiche.
        Assert.Empty((await ListAsync(owner)).Items);

        // Aprendo il viaggio si segnano come lette; una modifica successiva ne apre una nuova.
        var read = await (await editor.PostAsJsonAsync("/api/notifications/read", new { tripId = trip.Id })).Content.ReadFromJsonAsync<UnreadCountDto>(ApiJson.Options);
        Assert.Equal(0, read!.Count);
        await Read(await AddStopAsync(owner, trip, "Museo di Capodimonte"));
        page = await ListAsync(editor);
        Assert.Equal(1, page.UnreadCount);
        Assert.Equal([1, 2], page.Items.Where(n => n.Kind == NotificationKind.TripChanged).Select(n => n.Count));
    }

    [Fact]
    public async Task Expenses_NotifyOnlyThoseInvolved()
    {
        var (owner, editor, editorId, trip) = await SharedTripAsync();
        var ownerId = trip.Members.Single(m => m.Role == TripRole.Owner).UserId;
        await editor.PostAsJsonAsync("/api/notifications/read", new { });

        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses", new
        {
            description = "Pizza da Michele", category = "Food", amount = 24.5m, currency = "EUR", paidByUserId = ownerId, splitBetween = new[] { ownerId, editorId },
        }));
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses", new
        {
            description = "Souvenir", category = "Shopping", amount = 8m, currency = "EUR", paidByUserId = ownerId, splitBetween = new[] { ownerId },
        }));

        var expense = Assert.Single((await ListAsync(editor)).Items, n => !n.Read);
        Assert.Equal((NotificationKind.ExpenseAdded, "Pizza da Michele", 24.5m, "EUR"), (expense.Kind, expense.Subject, expense.Amount, expense.Currency));
        Assert.Equal(1, await UnreadAsync(editor));
    }

    [Fact]
    public async Task RemovedMembers_AndDeletedTrips_KeepTheirNotification()
    {
        var (owner, editor, editorId, trip) = await SharedTripAsync();
        var (third, thirdUser) = await factory.CreateUserAsync();
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = thirdUser.Email, role = "Viewer" }));

        Assert.True((await owner.DeleteAsync($"/api/trips/{trip.Id}/members/{editorId}")).IsSuccessStatusCode);
        Assert.Equal(NotificationKind.MemberRemoved, (await ListAsync(editor)).Items[0].Kind);

        Assert.True((await owner.DeleteAsync($"/api/trips/{trip.Id}")).IsSuccessStatusCode);
        var deleted = (await ListAsync(third)).Items[0];
        Assert.Equal((NotificationKind.TripDeleted, null, "Napoli"), (deleted.Kind, deleted.TripId, deleted.TripName));
        // Le notifiche precedenti dello stesso viaggio restano, senza collegamento.
        Assert.All((await ListAsync(third)).Items, n => Assert.Null(n.TripId));
    }

    [Fact]
    public async Task Pages_AndMarkRead_AreLimitedToTheUser()
    {
        var (owner, editor, editorId, trip) = await SharedTripAsync();
        var ownerId = trip.Members.Single(m => m.Role == TripRole.Owner).UserId;
        for (var i = 0; i < 3; i++)
            await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses", new
            {
                description = $"Caffè {i}", category = "Food", amount = 1.2m, currency = "EUR", paidByUserId = ownerId, splitBetween = new[] { ownerId, editorId },
            }));

        var first = await ListAsync(editor, "?limit=2");
        Assert.Equal(2, first.Items.Count);
        Assert.True(first.HasMore);
        var before = Uri.EscapeDataString(first.Items[^1].CreatedAt.ToString("O"));
        var second = await ListAsync(editor, $"?limit=2&before={before}&beforeId={first.Items[^1].Id}");
        Assert.Equal(2, second.Items.Count);
        Assert.False(second.HasMore);

        // Segnare come lette le notifiche di un altro non ha effetto.
        await owner.PostAsJsonAsync("/api/notifications/read", new { ids = first.Items.Select(n => n.Id) });
        Assert.Equal(4, await UnreadAsync(editor));
        await editor.PostAsJsonAsync("/api/notifications/read", new { ids = new[] { first.Items[0].Id } });
        Assert.Equal(3, await UnreadAsync(editor));
    }
}
