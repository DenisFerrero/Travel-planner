using System.Net;
using System.Net.Http.Json;
using TravelPlanner.Application.Notifications;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Notifications;
using TravelPlanner.Domain.Trips;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Trips;

/// <summary>M24: budget previsto del viaggio.</summary>
public class TripBudgetTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static async Task<TripDto> Read(HttpResponseMessage response)
    {
        Assert.True(response.IsSuccessStatusCode, await response.Content.ReadAsStringAsync());
        return (await response.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
    }

    private static async Task<List<NotificationDto>> NotificationsAsync(HttpClient client) =>
        (await client.GetFromJsonAsync<NotificationsPageDto>("/api/notifications", ApiJson.Options))!.Items;

    /// <summary>Viaggio con un'altra partecipante (ruolo indicato).</summary>
    private async Task<(HttpClient Owner, HttpClient Other, Guid OwnerId, TripDto Trip)> SharedTripAsync(string role = "Editor")
    {
        var (owner, ownerUser) = await factory.CreateUserAsync();
        var (other, otherUser) = await factory.CreateUserAsync();
        var trip = await Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Lisbona", startDate = "2027-06-02", endDate = "2027-06-05" }));
        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = otherUser.Email, role }));
        return (owner, other, ownerUser.Id, trip);
    }

    [Fact]
    public async Task Budget_IsSavedValidatedAndRemoved()
    {
        var (owner, viewer, _, trip) = await SharedTripAsync("Viewer");
        var url = $"/api/trips/{trip.Id}/budget";
        Assert.Null(trip.Budget);

        // Solo chi modifica il viaggio; importi positivi con due decimali, niente budget per i rimborsi.
        Assert.Equal(HttpStatusCode.Forbidden, (await viewer.PutAsJsonAsync(url, new { total = 500m })).StatusCode);
        var invalid = await owner.PutAsJsonAsync(url, new { total = -1m, categories = new[] { new { category = "Settlement", amount = 10m } } });
        Assert.Equal(HttpStatusCode.BadRequest, invalid.StatusCode);
        var body = await invalid.Content.ReadAsStringAsync();
        Assert.Contains("total", body);
        Assert.Contains("categories", body);
        Assert.Equal(HttpStatusCode.BadRequest, (await owner.PutAsJsonAsync(url, new { total = 10.555m })).StatusCode);

        trip = await Read(await owner.PutAsJsonAsync(url, new
        {
            total = 600m, perPerson = true,
            categories = new[] { new { category = "Food", amount = 150m }, new { category = "Lodging", amount = 300m } },
        }));
        var budget = Assert.IsType<TripBudget>(trip.Budget);
        Assert.Equal((600m, true), (budget.Total, budget.PerPerson));
        Assert.Equal([ExpenseCategory.Lodging, ExpenseCategory.Food], budget.Categories.Select(c => c.Category));
        Assert.Equal(1200m, budget.GroupTotal(trip.Members.Count));
        Assert.Equal(600m, (await viewer.GetFromJsonAsync<TripDto>($"/api/trips/{trip.Id}", ApiJson.Options))!.Budget!.Total);

        // Senza totale vale la somma delle categorie.
        trip = await Read(await owner.PutAsJsonAsync(url, new { categories = new[] { new { category = "Food", amount = 150m } } }));
        Assert.Equal(150m, trip.Budget!.GroupTotal(2));

        trip = await Read(await owner.PutAsJsonAsync(url, new { }));
        Assert.Null(trip.Budget);
    }

    [Fact]
    public async Task Budget_ConflictWhenSomeoneElseChangedIt_AndCopiedWithTheTrip()
    {
        var (owner, editor, _, trip) = await SharedTripAsync();
        var url = $"/api/trips/{trip.Id}/budget";
        var seen = trip.Version;
        trip = await Read(await editor.PutAsJsonAsync(url, new { total = 900m }));

        var conflict = await owner.PutAsJsonAsync(url, new { total = 1000m, baseVersion = seen });
        Assert.Equal(HttpStatusCode.Conflict, conflict.StatusCode);
        Assert.Equal(1000m, (await Read(await owner.PutAsJsonAsync(url, new { total = 1000m, baseVersion = trip.Version }))).Budget!.Total);

        var copy = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/copy", new { startDate = "2028-06-02" }));
        Assert.Equal(1000m, copy.Budget!.Total);
    }

    [Fact]
    public async Task Expenses_NotifyOnceWhenCrossing90PercentAndTheBudget()
    {
        var (owner, editor, ownerId, trip) = await SharedTripAsync();
        var expenses = $"/api/trips/{trip.Id}/expenses";
        // 50 € a persona, quindi 100 € per il gruppo di due.
        await Read(await owner.PutAsJsonAsync($"/api/trips/{trip.Id}/budget", new { total = 50m, perPerson = true }));

        object Expense(decimal amount, string category = "Food") => new { description = "Spesa", category, amount, paidByUserId = ownerId };
        List<NotificationKind> BudgetKinds(List<NotificationDto> items) =>
            [.. items.Where(n => n.Kind is NotificationKind.BudgetAlmostReached or NotificationKind.BudgetExceeded).Select(n => n.Kind)];

        await Read(await owner.PostAsJsonAsync(expenses, Expense(80m)));
        Assert.Empty(BudgetKinds(await NotificationsAsync(editor)));

        // I rimborsi non contano nello speso.
        await Read(await owner.PostAsJsonAsync(expenses, new { description = "Rimborso", category = "Settlement", amount = 50m, paidByUserId = ownerId,
            splitBetween = new[] { trip.Members.Single(m => m.UserId != ownerId).UserId } }));
        Assert.Empty(BudgetKinds(await NotificationsAsync(editor)));

        await Read(await owner.PostAsJsonAsync(expenses, Expense(12m)));
        var almost = (await NotificationsAsync(editor)).Single(n => n.Kind == NotificationKind.BudgetAlmostReached);
        Assert.Equal((100m, "EUR"), (almost.Amount, almost.Currency));

        // Sopra il 90% una spesa in più non avvisa di nuovo; superato il budget sì, una volta.
        await Read(await owner.PostAsJsonAsync(expenses, Expense(1m)));
        await Read(await owner.PostAsJsonAsync(expenses, Expense(10m)));
        await Read(await owner.PostAsJsonAsync(expenses, Expense(5m)));
        Assert.Equal([NotificationKind.BudgetExceeded, NotificationKind.BudgetAlmostReached], BudgetKinds(await NotificationsAsync(editor)));
        // Chi registra la spesa non riceve la propria notifica.
        Assert.Empty(BudgetKinds(await NotificationsAsync(owner)));
    }
}
