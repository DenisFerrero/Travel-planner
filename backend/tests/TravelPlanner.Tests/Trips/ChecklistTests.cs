using System.Net;
using System.Net.Http.Json;
using TravelPlanner.Application.Notifications;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Notifications;
using TravelPlanner.Domain.Trips;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Trips;

public class ChecklistTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static async Task<TripDto> Read(HttpResponseMessage response)
    {
        Assert.True(response.IsSuccessStatusCode, await response.Content.ReadAsStringAsync());
        return (await response.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
    }

    /// <summary>Viaggio con un'altra partecipante (ruolo indicato).</summary>
    private async Task<(HttpClient Owner, Guid OwnerId, HttpClient Other, Guid OtherId, TripDto Trip)> SharedTripAsync(string role = "Editor")
    {
        var (owner, ownerUser) = await factory.CreateUserAsync();
        var (other, otherUser) = await factory.CreateUserAsync();
        var trip = await Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Lisbona", startDate = "2027-06-02", endDate = "2027-06-04" }));
        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = otherUser.Email, role }));
        return (owner, ownerUser.Id, other, otherUser.Id, trip);
    }

    [Fact]
    public async Task Items_AreOrderedPerList_AndAssigneeIsNotified()
    {
        var (owner, _, other, otherId, trip) = await SharedTripAsync();
        var url = $"/api/trips/{trip.Id}/checklist";

        trip = await Read(await owner.PostAsJsonAsync(url, new { kind = "Todo", text = "Prenotare il fado", dueDate = "2027-05-20", assigneeUserId = otherId }));
        trip = await Read(await owner.PostAsJsonAsync(url, new { kind = "Todo", text = "Comprare la Lisboa Card" }));
        trip = await Read(await owner.PostAsJsonAsync(url, new { kind = "Packing", text = "Documento d'identità", perPerson = true }));

        var todo = trip.Checklist.Where(i => i.Kind == ChecklistKind.Todo).ToList();
        Assert.Equal(["Prenotare il fado", "Comprare la Lisboa Card"], todo.Select(i => i.Text));
        Assert.Equal([0, 1], todo.Select(i => i.Position));
        Assert.Equal((otherId, new DateOnly(2027, 5, 20)), (todo[0].Assignee!.UserId, todo[0].DueDate!.Value));
        Assert.Equal(0, trip.Checklist.Single(i => i.Kind == ChecklistKind.Packing).Position);

        var page = (await other.GetFromJsonAsync<NotificationsPageDto>("/api/notifications", ApiJson.Options))!;
        var assigned = Assert.Single(page.Items, n => n.Kind == NotificationKind.ChecklistAssigned);
        Assert.Equal("Prenotare il fado", assigned.Subject);

        trip = await Read(await owner.PutAsJsonAsync($"{url}/order", new { kind = "Todo", itemIds = new[] { todo[1].Id, todo[0].Id } }));
        Assert.Equal(["Comprare la Lisboa Card", "Prenotare il fado"], trip.Checklist.Where(i => i.Kind == ChecklistKind.Todo).Select(i => i.Text));
        var incomplete = await owner.PutAsJsonAsync($"{url}/order", new { kind = "Todo", itemIds = new[] { todo[1].Id } });
        Assert.Equal(HttpStatusCode.BadRequest, incomplete.StatusCode);

        trip = await Read(await owner.DeleteAsync($"{url}/{todo[1].Id}"));
        var left = Assert.Single(trip.Checklist, i => i.Kind == ChecklistKind.Todo);
        Assert.Equal(0, left.Position);
    }

    [Fact]
    public async Task Validation_IsTranslated()
    {
        var (owner, _, _, _, trip) = await SharedTripAsync();
        var url = $"/api/trips/{trip.Id}/checklist";

        var empty = await owner.PostAsJsonAsync(url, new { kind = "Todo", text = " " });
        Assert.Equal(HttpStatusCode.BadRequest, empty.StatusCode);
        Assert.Contains("Scrivi la voce", await empty.Content.ReadAsStringAsync());

        var dueOnPacking = await owner.PostAsJsonAsync(url, new { kind = "Packing", text = "Ombrello", dueDate = "2027-06-01" });
        Assert.Contains("dueDate", await dueOnPacking.Content.ReadAsStringAsync());
        var perPersonTodo = await owner.PostAsJsonAsync(url, new { kind = "Todo", text = "Check-in", perPerson = true });
        Assert.Contains("perPerson", await perPersonTodo.Content.ReadAsStringAsync());

        using var request = new HttpRequestMessage(HttpMethod.Post, url) { Content = JsonContent.Create(new { kind = "Todo", text = "" }) };
        request.Headers.AcceptLanguage.ParseAdd("es");
        var spanish = await owner.SendAsync(request);
        Assert.Contains("Escribe el elemento", await spanish.Content.ReadAsStringAsync());
    }

    [Fact]
    public async Task PerPersonItems_AreCheckedByEachOne_EvenReadOnly()
    {
        var (owner, ownerId, viewer, viewerId, trip) = await SharedTripAsync("Viewer");
        var url = $"/api/trips/{trip.Id}/checklist";
        trip = await Read(await owner.PostAsJsonAsync(url, new { kind = "Packing", text = "Documento d'identità", perPerson = true }));
        trip = await Read(await owner.PostAsJsonAsync(url, new { kind = "Packing", text = "Caricabatterie auto", assigneeUserId = viewerId }));
        trip = await Read(await owner.PostAsJsonAsync(url, new { kind = "Packing", text = "Adattatore" }));
        var (id, charger, adapter) = (trip.Checklist[0].Id, trip.Checklist[1].Id, trip.Checklist[2].Id);

        // Chi è in sola lettura non aggiunge voci, ma spunta le proprie e quelle di cui è incaricato.
        Assert.Equal(HttpStatusCode.Forbidden, (await viewer.PostAsJsonAsync(url, new { kind = "Packing", text = "Crema" })).StatusCode);
        trip = await Read(await viewer.PutAsync($"{url}/{id}/done/{viewerId}", null));
        trip = await Read(await owner.PutAsync($"{url}/{id}/done/{ownerId}", null));
        Assert.Equal(new[] { viewerId, ownerId }.Order(), trip.Checklist[0].CheckedBy.Select(p => p.UserId).Order());
        Assert.Null(trip.Checklist[0].DoneBy);

        trip = await Read(await viewer.PutAsync($"{url}/{charger}/done/{viewerId}", null));
        Assert.Equal(viewerId, trip.Checklist[1].DoneBy!.UserId);
        Assert.NotNull(trip.Checklist[1].DoneAt);
        Assert.Equal(HttpStatusCode.Forbidden, (await viewer.PutAsync($"{url}/{adapter}/done/{viewerId}", null)).StatusCode);
        // Si spunta solo per sé.
        Assert.Equal(HttpStatusCode.Forbidden, (await owner.PutAsync($"{url}/{id}/done/{viewerId}", null)).StatusCode);

        // Togliere la spunta due volte non dà errore.
        trip = await Read(await viewer.DeleteAsync($"{url}/{id}/done/{viewerId}"));
        trip = await Read(await viewer.DeleteAsync($"{url}/{id}/done/{viewerId}"));
        Assert.Equal(ownerId, Assert.Single(trip.Checklist[0].CheckedBy).UserId);
    }

    [Fact]
    public async Task OfflineRetry_DoesNotDuplicate_AndConflictsAreReported()
    {
        var (owner, _, editor, _, trip) = await SharedTripAsync();
        var url = $"/api/trips/{trip.Id}/checklist";
        var id = Guid.NewGuid();
        trip = await Read(await owner.PostAsJsonAsync(url, new { id, kind = "Todo", text = "Assicurazione di viaggio" }));
        var version = trip.Version;
        trip = await Read(await owner.PostAsJsonAsync(url, new { id, kind = "Todo", text = "Assicurazione di viaggio" }));
        Assert.Single(trip.Checklist);

        await Read(await editor.PutAsJsonAsync($"{url}/{id}", new { text = "Assicurazione annullamento", baseVersion = version }));
        var stale = await owner.PutAsJsonAsync($"{url}/{id}", new { text = "Assicurazione sanitaria", baseVersion = version });
        Assert.Equal(HttpStatusCode.Conflict, stale.StatusCode);
    }

    [Fact]
    public async Task CopiedTrip_KeepsOpenItems_WithoutPeople()
    {
        var (owner, ownerId, _, otherId, trip) = await SharedTripAsync();
        var url = $"/api/trips/{trip.Id}/checklist";
        trip = await Read(await owner.PostAsJsonAsync(url, new { kind = "Todo", text = "Prenotare il volo", dueDate = "2027-05-01", assigneeUserId = otherId }));
        trip = await Read(await owner.PostAsJsonAsync(url, new { kind = "Todo", text = "Già fatto" }));
        trip = await Read(await owner.PutAsync($"{url}/{trip.Checklist[1].Id}/done/{ownerId}", null));
        trip = await Read(await owner.PostAsJsonAsync(url, new { kind = "Packing", text = "Documento d'identità", perPerson = true }));
        trip = await Read(await owner.PutAsync($"{url}/{trip.Checklist.Single(i => i.PerPerson).Id}/done/{ownerId}", null));

        var copy = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/copy", new { startDate = "2027-07-02" }));

        Assert.Equal(["Prenotare il volo", "Documento d'identità"], copy.Checklist.Select(i => i.Text));
        var flight = copy.Checklist[0];
        Assert.Equal((null, new DateOnly(2027, 5, 31)), (flight.Assignee, flight.DueDate!.Value));
        Assert.Empty(copy.Checklist[1].CheckedBy);
    }
}
