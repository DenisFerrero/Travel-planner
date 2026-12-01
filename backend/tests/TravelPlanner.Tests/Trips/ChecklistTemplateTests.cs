using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Trips;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Trips;

public class ChecklistTemplateTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private const string Templates = "/api/checklist-templates";

    private static async Task<T> Read<T>(HttpResponseMessage response)
    {
        Assert.True(response.IsSuccessStatusCode, await response.Content.ReadAsStringAsync());
        return (await response.Content.ReadFromJsonAsync<T>(ApiJson.Options))!;
    }

    private static object Mountain(string name = "Montagna") => new
    {
        name,
        items = new object[]
        {
            new { kind = "Packing", text = "Scarponi", notes = "Già impermeabilizzati" },
            new { kind = "Todo", text = "Prenotare il rifugio", dueDaysBefore = 30 },
            new { kind = "Packing", text = "Documento d'identità", perPerson = true },
            // Ripetuta con maiuscole e spazi diversi: resta una.
            new { kind = "Packing", text = " scarponi " },
        },
    };

    [Fact]
    public async Task Templates_ArePersonal_AndKeepTodosFirst()
    {
        var (owner, _) = await factory.CreateUserAsync();
        var (other, _) = await factory.CreateUserAsync();

        var created = await Read<ChecklistTemplateDto>(await owner.PostAsJsonAsync(Templates, Mountain()));
        Assert.Equal("Montagna", created.Name);
        Assert.Equal(["Prenotare il rifugio", "Scarponi", "Documento d'identità"], created.Items.Select(i => i.Text));
        Assert.Equal(30, created.Items[0].DueDaysBefore);
        Assert.Equal("Già impermeabilizzati", created.Items[1].Notes);
        Assert.True(created.Items[2].PerPerson);

        var conflict = await owner.PostAsJsonAsync(Templates, Mountain("MONTAGNA"));
        Assert.Equal(HttpStatusCode.Conflict, conflict.StatusCode);

        Assert.Empty((await other.GetFromJsonAsync<List<ChecklistTemplateDto>>(Templates, ApiJson.Options))!);
        Assert.Equal(HttpStatusCode.NotFound, (await other.PutAsJsonAsync($"{Templates}/{created.Id}", Mountain("Mia"))).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await other.DeleteAsync($"{Templates}/{created.Id}")).StatusCode);

        var renamed = await Read<ChecklistTemplateDto>(await owner.PutAsJsonAsync($"{Templates}/{created.Id}",
            new { name = "Montagna d'estate", items = new[] { new { kind = "Packing", text = "Crema solare" } } }));
        Assert.Equal("Crema solare", Assert.Single(renamed.Items).Text);
        var mine = (await owner.GetFromJsonAsync<List<ChecklistTemplateDto>>(Templates, ApiJson.Options))!;
        Assert.Equal("Montagna d'estate", Assert.Single(mine).Name);

        Assert.Equal(HttpStatusCode.NoContent, (await owner.DeleteAsync($"{Templates}/{created.Id}")).StatusCode);
        Assert.Empty((await owner.GetFromJsonAsync<List<ChecklistTemplateDto>>(Templates, ApiJson.Options))!);
    }

    [Fact]
    public async Task Validation_IsTranslated()
    {
        var (owner, _) = await factory.CreateUserAsync();
        owner.DefaultRequestHeaders.AcceptLanguage.Add(new StringWithQualityHeaderValue("en"));

        var empty = await owner.PostAsJsonAsync(Templates, new { name = " ", items = Array.Empty<object>() });
        Assert.Equal(HttpStatusCode.BadRequest, empty.StatusCode);
        var body = await empty.Content.ReadAsStringAsync();
        Assert.Contains("The name is required (at most 80 characters).", body);
        Assert.Contains("Add at least one item to the template.", body);

        var wrong = await owner.PostAsJsonAsync(Templates, new
        {
            name = "Errori",
            items = new object[]
            {
                new { kind = "Packing", text = "Ombrello", dueDaysBefore = 3 },
                new { kind = "Todo", text = "Biglietti", dueDaysBefore = 400 },
                new { kind = "Todo", text = "Passaporto", perPerson = true },
            },
        });
        body = await wrong.Content.ReadAsStringAsync();
        Assert.Equal(HttpStatusCode.BadRequest, wrong.StatusCode);
        // Lo stesso errore su due voci compare una volta sola.
        Assert.Single(body.Split("A due date is only for to-dos").Skip(1));
        Assert.Contains("An item for everyone is only used in packing.", body);
    }

    [Fact]
    public async Task Batch_SkipsItemsAlreadyInTheLists_AndRepeatedRequests()
    {
        var (owner, _) = await factory.CreateUserAsync();
        var trip = await Read<TripDto>(await owner.PostAsJsonAsync("/api/trips", new { name = "Dolomiti", startDate = "2027-07-10", endDate = "2027-07-14" }));
        var url = $"/api/trips/{trip.Id}/checklist";
        await Read<TripDto>(await owner.PostAsJsonAsync(url, new { kind = "Packing", text = "Scarponi" }));

        var first = Guid.NewGuid();
        var batch = new
        {
            items = new object[]
            {
                new { id = first, kind = "Todo", text = "Prenotare il rifugio", dueDate = "2027-06-10" },
                new { id = Guid.NewGuid(), kind = "Packing", text = "SCARPONI" },
                new { id = Guid.NewGuid(), kind = "Packing", text = "Documento d'identità", perPerson = true },
                // "Scarponi" fra le cose da fare è un'altra voce.
                new { id = Guid.NewGuid(), kind = "Todo", text = "Scarponi" },
            },
        };
        trip = await Read<TripDto>(await owner.PostAsJsonAsync($"{url}/batch", batch));
        Assert.Equal(["Prenotare il rifugio", "Scarponi"], trip.Checklist.Where(i => i.Kind == ChecklistKind.Todo).Select(i => i.Text));
        Assert.Equal(["Scarponi", "Documento d'identità"], trip.Checklist.Where(i => i.Kind == ChecklistKind.Packing).Select(i => i.Text));
        Assert.Equal([0, 1], trip.Checklist.Where(i => i.Kind == ChecklistKind.Packing).Select(i => i.Position));
        Assert.Equal(new DateOnly(2027, 6, 10), trip.Checklist.Single(i => i.Id == first).DueDate);

        // La coda offline può inviare due volte la stessa richiesta.
        trip = await Read<TripDto>(await owner.PostAsJsonAsync($"{url}/batch", batch));
        Assert.Equal(4, trip.Checklist.Count);
    }

    [Fact]
    public async Task Batch_IsAllOrNothing_AndOnlyForEditors()
    {
        var (owner, _) = await factory.CreateUserAsync();
        var (viewer, viewerUser) = await factory.CreateUserAsync();
        var trip = await Read<TripDto>(await owner.PostAsJsonAsync("/api/trips", new { name = "Berlino", startDate = "2027-03-01", endDate = "2027-03-03" }));
        trip = await Read<TripDto>(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = viewerUser.Email, role = "Viewer" }));
        var url = $"/api/trips/{trip.Id}/checklist/batch";

        var invalid = await owner.PostAsJsonAsync(url, new
        {
            items = new object[] { new { kind = "Todo", text = "Biglietti" }, new { kind = "Todo", text = "" } },
        });
        Assert.Equal(HttpStatusCode.BadRequest, invalid.StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await owner.PostAsJsonAsync(url, new { items = Array.Empty<object>() })).StatusCode);
        trip = (await owner.GetFromJsonAsync<TripDto>($"/api/trips/{trip.Id}", ApiJson.Options))!;
        Assert.Empty(trip.Checklist);

        var forbidden = await viewer.PostAsJsonAsync(url, new { items = new object[] { new { kind = "Todo", text = "Biglietti" } } });
        Assert.Equal(HttpStatusCode.Forbidden, forbidden.StatusCode);
    }
}
