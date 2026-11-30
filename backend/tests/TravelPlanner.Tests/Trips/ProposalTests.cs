using System.Net;
using System.Net.Http.Json;
using TravelPlanner.Application.Notifications;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Notifications;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Trips;

public class ProposalTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static async Task<TripDto> Read(HttpResponseMessage response)
    {
        Assert.True(response.IsSuccessStatusCode, await response.Content.ReadAsStringAsync());
        return (await response.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
    }

    /// <summary>Viaggio con un'altra partecipante (ruolo indicato).</summary>
    private async Task<(HttpClient Owner, Guid OwnerId, HttpClient Other, Guid OtherId, TripDto Trip)> SharedTripAsync(string role = "Viewer")
    {
        var (owner, ownerUser) = await factory.CreateUserAsync();
        var (other, otherUser) = await factory.CreateUserAsync();
        var trip = await Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Lisbona", startDate = "2027-06-02", endDate = "2027-06-04" }));
        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = otherUser.Email, role }));
        return (owner, ownerUser.Id, other, otherUser.Id, trip);
    }

    private static object Dinner(Guid dayId) => new
    {
        question = "Dove ceniamo sabato?",
        dayId,
        deadline = "2027-06-01",
        options = new object[]
        {
            new { text = "Time Out Market", latitude = 38.7070, longitude = -9.1459, address = "Av. 24 de Julho 49", category = "Restaurant" },
            new { text = "Cucinare in appartamento" },
        },
    };

    [Fact]
    public async Task ViewerProposesAndVotes_OwnerClosesAndAddsTheStop()
    {
        var (owner, ownerId, other, otherId, trip) = await SharedTripAsync();
        var url = $"/api/trips/{trip.Id}/proposals";
        var day = trip.Days[1];

        // Anche chi è in sola lettura propone, aggiunge opzioni e vota.
        trip = await Read(await other.PostAsJsonAsync(url, Dinner(day.Id)));
        var proposal = Assert.Single(trip.Proposals);
        Assert.Equal((day.Id, new DateOnly(2027, 6, 1), false), (proposal.DayId, proposal.Deadline!.Value, proposal.MultipleChoice));
        Assert.Equal(["Time Out Market", "Cucinare in appartamento"], proposal.Options.Select(o => o.Text));
        Assert.Equal(otherId, proposal.CreatedBy.UserId);

        var page = (await owner.GetFromJsonAsync<NotificationsPageDto>("/api/notifications", ApiJson.Options))!;
        Assert.Equal("Dove ceniamo sabato?", Assert.Single(page.Items, n => n.Kind == NotificationKind.ProposalAdded).Subject);

        trip = await Read(await other.PostAsJsonAsync($"{url}/{proposal.Id}/options", new { text = "Cervejaria Ramiro", latitude = 38.7206, longitude = -9.1355 }));
        proposal = trip.Proposals.Single();
        var (market, home, ramiro) = (proposal.Options[0].Id, proposal.Options[1].Id, proposal.Options[2].Id);

        trip = await Read(await owner.PutAsJsonAsync($"{url}/{proposal.Id}/votes/{ownerId}", new { optionIds = new[] { market } }));
        trip = await Read(await other.PutAsJsonAsync($"{url}/{proposal.Id}/votes/{otherId}", new { optionIds = new[] { ramiro } }));
        // Cambio di voto: sostituisce il precedente.
        trip = await Read(await other.PutAsJsonAsync($"{url}/{proposal.Id}/votes/{otherId}", new { optionIds = new[] { market } }));
        proposal = trip.Proposals.Single();
        Assert.Equal([2, 0, 0], proposal.Options.Select(o => o.Votes.Count));

        // Voto singolo; si vota solo per sé.
        var two = await other.PutAsJsonAsync($"{url}/{proposal.Id}/votes/{otherId}", new { optionIds = new[] { market, home } });
        Assert.Equal(HttpStatusCode.BadRequest, two.StatusCode);
        var forOthers = await other.PutAsJsonAsync($"{url}/{proposal.Id}/votes/{ownerId}", new { optionIds = new[] { home } });
        Assert.Equal(HttpStatusCode.Forbidden, forOthers.StatusCode);

        // Chi è in sola lettura non trasforma la scelta in tappa.
        trip = await Read(await owner.PutAsJsonAsync($"{url}/{proposal.Id}/close", new { optionId = market }));
        proposal = trip.Proposals.Single();
        Assert.Equal((market, ownerId), (proposal.Winner!.Value, proposal.ClosedBy!.UserId));
        var closed = (await other.GetFromJsonAsync<NotificationsPageDto>("/api/notifications", ApiJson.Options))!.Items.Single(n => n.Kind == NotificationKind.ProposalClosed);
        Assert.Equal(("Dove ceniamo sabato?", "Time Out Market"), (closed.Subject, closed.Detail));
        var lateVote = await other.PutAsJsonAsync($"{url}/{proposal.Id}/votes/{otherId}", new { optionIds = new[] { home } });
        Assert.Equal(HttpStatusCode.Conflict, lateVote.StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await other.PostAsJsonAsync($"{url}/{proposal.Id}/stop", new { })).StatusCode);

        trip = await Read(await owner.PostAsJsonAsync($"{url}/{proposal.Id}/stop", new { }));
        var stop = Assert.Single(trip.Days[1].Stops);
        Assert.Equal(("Time Out Market", 38.7070), (stop.Name, stop.Latitude));
        Assert.Equal(stop.Id, trip.Proposals.Single().StopId);
        Assert.Equal(HttpStatusCode.Conflict, (await owner.PostAsJsonAsync($"{url}/{proposal.Id}/stop", new { })).StatusCode);
    }

    [Fact]
    public async Task OnlyCreatorOrEditorsManage_AndOptionsStayAtLeastTwo()
    {
        var (owner, _, other, _, trip) = await SharedTripAsync();
        var url = $"/api/trips/{trip.Id}/proposals";
        trip = await Read(await owner.PostAsJsonAsync(url, Dinner(trip.Days[0].Id)));
        var proposal = trip.Proposals.Single();

        Assert.Equal(HttpStatusCode.Forbidden, (await other.PutAsJsonAsync($"{url}/{proposal.Id}/close", new { optionId = proposal.Options[0].Id })).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await other.DeleteAsync($"{url}/{proposal.Id}")).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await other.PutAsJsonAsync($"{url}/{proposal.Id}", new { question = "Altro?" })).StatusCode);
        var lastTwo = await owner.DeleteAsync($"{url}/{proposal.Id}/options/{proposal.Options[1].Id}");
        Assert.Equal(HttpStatusCode.BadRequest, lastTwo.StatusCode);

        // Chi ha aggiunto un'opzione la può togliere.
        trip = await Read(await other.PostAsJsonAsync($"{url}/{proposal.Id}/options", new { text = "Pizza" }));
        var pizza = trip.Proposals.Single().Options.Last().Id;
        trip = await Read(await other.DeleteAsync($"{url}/{proposal.Id}/options/{pizza}"));
        Assert.Equal(2, trip.Proposals.Single().Options.Count);

        // Modifica con controllo dei conflitti, poi chiusura e riapertura.
        var version = trip.Version;
        trip = await Read(await owner.PutAsJsonAsync($"{url}/{proposal.Id}", new { question = "Dove ceniamo domenica?", multipleChoice = true, baseVersion = version }));
        Assert.Equal(("Dove ceniamo domenica?", true, (Guid?)null), (trip.Proposals.Single().Question, trip.Proposals.Single().MultipleChoice, trip.Proposals.Single().DayId));
        trip = await Read(await owner.PutAsJsonAsync($"{url}/{proposal.Id}/close", new { optionId = proposal.Options[1].Id }));
        // Testo libero: non diventa una tappa.
        var notPlace = await owner.PostAsJsonAsync($"{url}/{proposal.Id}/stop", new { dayId = trip.Days[0].Id });
        Assert.Equal(HttpStatusCode.BadRequest, notPlace.StatusCode);
        trip = await Read(await owner.DeleteAsync($"{url}/{proposal.Id}/close"));
        Assert.Null(trip.Proposals.Single().ClosedAt);

        trip = await Read(await owner.DeleteAsync($"{url}/{proposal.Id}"));
        Assert.Empty(trip.Proposals);
    }

    [Fact]
    public async Task Validation_IsTranslated_AndRepeatedCreateIsIgnored()
    {
        var (owner, _, _, _, trip) = await SharedTripAsync();
        var url = $"/api/trips/{trip.Id}/proposals";

        var oneOption = await owner.PostAsJsonAsync(url, new { question = "Dove?", options = new[] { new { text = "Qui" } } });
        Assert.Equal(HttpStatusCode.BadRequest, oneOption.StatusCode);
        Assert.Contains("almeno due opzioni", await oneOption.Content.ReadAsStringAsync());

        using var request = new HttpRequestMessage(HttpMethod.Post, url) { Content = JsonContent.Create(new { question = " ", options = new[] { new { text = "A" }, new { text = "B" } } }) };
        request.Headers.AcceptLanguage.ParseAdd("es");
        Assert.Contains("Escribe la pregunta", await (await owner.SendAsync(request)).Content.ReadAsStringAsync());

        var id = Guid.CreateVersion7();
        var body = new { id, question = "Museo o spiaggia?", options = new[] { new { text = "Museo" }, new { text = "Spiaggia" } } };
        await Read(await owner.PostAsJsonAsync(url, body));
        trip = await Read(await owner.PostAsJsonAsync(url, body));
        Assert.Single(trip.Proposals);
    }
}
