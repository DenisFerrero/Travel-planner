using System.Net;
using System.Net.Http.Json;
using TravelPlanner.Application.Memories;
using TravelPlanner.Application.Notifications;
using TravelPlanner.Application.Places;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Notifications;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Trips;

public class DiaryTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static async Task<T> Read<T>(HttpResponseMessage response)
    {
        Assert.True(response.IsSuccessStatusCode, await response.Content.ReadAsStringAsync());
        return (await response.Content.ReadFromJsonAsync<T>(ApiJson.Options))!;
    }

    private static Task<TripDto> Read(HttpResponseMessage response) => Read<TripDto>(response);

    /// <summary>Torino con Anna (proprietaria) e Bea (ruolo indicato); la Mole nasce da un luogo salvato di Anna.</summary>
    private async Task<(HttpClient Anna, Guid AnnaId, HttpClient Bea, Guid BeaId, TripDto Trip, Guid PlaceId)> TripAsync(string role = "Viewer")
    {
        var (anna, annaUser) = await factory.CreateUserAsync();
        var (bea, beaUser) = await factory.CreateUserAsync();
        var place = await Read<PlaceDto>(await anna.PostAsJsonAsync("/api/places",
            new { name = "Mole Antonelliana", latitude = 45.0690, longitude = 7.6933, osmRef = "W12345", category = "Sight" }));
        var trip = await Read(await anna.PostAsJsonAsync("/api/trips", new { name = "Torino in due", startDate = "2027-03-05", endDate = "2027-03-06" }));
        var day = trip.Days[0].Id;
        await Read(await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{day}/stops", new { placeId = place.Id }));
        await Read(await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{day}/stops", new { name = "Museo Egizio", latitude = 45.0684, longitude = 7.6844 }));
        trip = await Read(await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = beaUser.Email, role }));
        return (anna, annaUser.Id, bea, beaUser.Id, trip, place.Id);
    }

    [Fact]
    public async Task Visit_IsForEditors_AndReviewsArePersonal()
    {
        var (anna, annaId, bea, beaId, trip, _) = await TripAsync();
        var mole = trip.Days[0].Stops[0];
        var visit = $"/api/trips/{trip.Id}/stops/{mole.Id}/visit";

        // "Ci siamo stati" è del gruppo: lo segna chi modifica; ripeterlo non cambia chi l'ha segnato.
        Assert.Equal(HttpStatusCode.Forbidden, (await bea.PutAsync(visit, null)).StatusCode);
        trip = await Read(await anna.PutAsync(visit, null));
        var at = trip.Days[0].Stops[0].Visit!.At;
        Assert.Equal(annaId, trip.Days[0].Stops[0].Visit!.UserId);
        trip = await Read(await anna.PutAsync(visit, null));
        Assert.Equal(at, trip.Days[0].Stops[0].Visit!.At);
        Assert.Null(trip.Days[0].Stops[1].Visit);

        // Il voto è personale, anche per chi è in sola lettura, e solo per sé.
        var beaReview = $"/api/trips/{trip.Id}/stops/{mole.Id}/reviews/{beaId}";
        Assert.Equal(HttpStatusCode.Forbidden, (await bea.PutAsJsonAsync($"/api/trips/{trip.Id}/stops/{mole.Id}/reviews/{annaId}", new { rating = 1 })).StatusCode);
        var invalid = await bea.PutAsJsonAsync(beaReview, new { rating = 6, comment = new string('x', 281) });
        Assert.Equal(HttpStatusCode.BadRequest, invalid.StatusCode);
        var body = await invalid.Content.ReadAsStringAsync();
        Assert.Contains("rating", body);
        Assert.Contains("comment", body);

        await Read(await bea.PutAsJsonAsync(beaReview, new { rating = 3, comment = "  " }));
        trip = await Read(await bea.PutAsJsonAsync(beaReview, new { rating = 5, comment = "Vista bellissima" }));
        trip = await Read(await anna.PutAsJsonAsync($"/api/trips/{trip.Id}/stops/{mole.Id}/reviews/{annaId}", new { rating = 4 }));
        Assert.Equal([(beaId, 5, "Vista bellissima"), (annaId, 4, null)], trip.Reviews!.Select(r => (r.User.UserId, r.Rating, r.Comment)));

        trip = await Read(await bea.DeleteAsync(beaReview));
        trip = await Read(await bea.DeleteAsync(beaReview));
        Assert.Equal([annaId], trip.Reviews!.Select(r => r.User.UserId));
        trip = await Read(await anna.DeleteAsync(visit));
        Assert.Null(trip.Days[0].Stops[0].Visit);

        // Né la spunta né i voti sono modifiche al programma: nessuna notifica per Bea.
        var page = (await bea.GetFromJsonAsync<NotificationsPageDto>("/api/notifications", ApiJson.Options))!;
        Assert.DoesNotContain(page.Items, n => n.Kind == NotificationKind.TripChanged && n.CreatedAt > at);
    }

    [Fact]
    public async Task Diary_IsWrittenByEveryone_AndChangedOnlyByTheAuthor()
    {
        var (anna, _, bea, beaId, trip, _) = await TripAsync();
        var day = trip.Days[0].Id;
        var url = $"/api/trips/{trip.Id}/diary";

        Assert.Equal(HttpStatusCode.BadRequest, (await bea.PostAsJsonAsync(url, new { dayId = Guid.NewGuid(), text = "Ciao" })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await bea.PostAsJsonAsync(url, new { dayId = day, text = " " })).StatusCode);

        // Una voce scritta offline arriva con il suo id: un secondo invio non la duplica.
        var id = Guid.NewGuid();
        await Read(await bea.PostAsJsonAsync(url, new { id, dayId = day, text = "Bicerin al Caffè al Bicerin" }));
        trip = await Read(await bea.PostAsJsonAsync(url, new { id, dayId = day, text = "Bicerin al Caffè al Bicerin" }));
        var entry = Assert.Single(trip.Diary!);
        Assert.Equal((id, day, beaId), (entry.Id, entry.DayId, entry.Author.UserId));
        Assert.Equal(HttpStatusCode.Conflict, (await anna.PostAsJsonAsync(url, new { id, dayId = day, text = "Altro" })).StatusCode);

        Assert.Equal(HttpStatusCode.Forbidden, (await anna.PutAsJsonAsync($"{url}/{id}", new { text = "Cambiato" })).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await anna.DeleteAsync($"{url}/{id}")).StatusCode);
        trip = await Read(await bea.PutAsJsonAsync($"{url}/{id}", new { text = "Bicerin e gianduiotti" }));
        Assert.Equal("Bicerin e gianduiotti", trip.Diary!.Single().Text);

        // Le voci nuove di Bea diventano una sola notifica per Anna, che le conta.
        await Read(await bea.PostAsJsonAsync(url, new { dayId = trip.Days[1].Id, text = "Pioggia, Museo del Cinema" }));
        var page = (await anna.GetFromJsonAsync<NotificationsPageDto>("/api/notifications", ApiJson.Options))!;
        var diary = Assert.Single(page.Items, n => n.Kind == NotificationKind.DiaryAdded);
        Assert.Equal(2, diary.Count);

        trip = await Read(await bea.DeleteAsync($"{url}/{id}"));
        trip = await Read(await bea.DeleteAsync($"{url}/{id}"));
        Assert.Equal(["Pioggia, Museo del Cinema"], trip.Diary!.Select(e => e.Text));

        // Copiando il viaggio non si copiano spunte, voti e diario.
        await Read(await anna.PutAsync($"/api/trips/{trip.Id}/stops/{trip.Days[0].Stops[0].Id}/visit", null));
        var copy = await Read(await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/copy", new { startDate = "2028-03-05" }));
        Assert.All(copy.Days.SelectMany(d => d.Stops), s => Assert.Null(s.Visit));
        Assert.Empty(copy.Diary!);
        Assert.Empty(copy.Reviews!);
    }

    [Fact]
    public async Task PlaceVisits_ComeOnlyFromOwnTrips()
    {
        var (anna, annaId, bea, beaId, trip, placeId) = await TripAsync("Editor");
        var mole = trip.Days[0].Stops[0];
        await Read(await bea.PutAsync($"/api/trips/{trip.Id}/stops/{mole.Id}/visit", null));
        await Read(await anna.PutAsJsonAsync($"/api/trips/{trip.Id}/stops/{mole.Id}/reviews/{annaId}", new { rating = 4 }));
        await Read(await bea.PutAsJsonAsync($"/api/trips/{trip.Id}/stops/{mole.Id}/reviews/{beaId}", new { rating = 5 }));

        // Un altro gruppo, senza Anna, alla stessa Mole: il suo voto non deve arrivare ad Anna.
        var (carla, carlaUser) = await factory.CreateUserAsync();
        var other = await Read(await carla.PostAsJsonAsync("/api/trips", new { name = "Gita di Carla", startDate = "2027-05-01", endDate = "2027-05-01" }));
        other = await Read(await carla.PostAsJsonAsync($"/api/trips/{other.Id}/days/{other.Days[0].Id}/stops",
            new { name = "Mole Antonelliana", latitude = 45.0690, longitude = 7.6933 }));
        await Read(await carla.PutAsJsonAsync($"/api/trips/{other.Id}/stops/{other.Days[0].Stops[0].Id}/reviews/{carlaUser.Id}", new { rating = 1 }));

        var visits = (await anna.GetFromJsonAsync<List<PlaceVisitsDto>>("/api/places/visits", ApiJson.Options))!;
        var summary = Assert.Single(visits);
        Assert.Equal((placeId, 4.5, 2), (summary.PlaceId, summary.Rating, summary.RatingCount));
        Assert.Equal([(trip.Id, "Torino in due", new DateOnly(2027, 3, 5))], summary.Trips.Select(v => (v.TripId, v.TripName, v.Date)));

        // Bea ha salvato la Mole per conto suo (stesso nome, pochi metri): la riconosce dal nome e dalla posizione.
        var beaPlace = await Read<PlaceDto>(await bea.PostAsJsonAsync("/api/places", new { name = "mole antonelliana ", latitude = 45.0691, longitude = 7.6932 }));
        var beaVisits = (await bea.GetFromJsonAsync<List<PlaceVisitsDto>>("/api/places/visits", ApiJson.Options))!;
        Assert.Equal((beaPlace.Id, 4.5), (Assert.Single(beaVisits).PlaceId, beaVisits[0].Rating));

        // Carla vede solo il suo voto.
        var carlaPlace = await Read<PlaceDto>(await carla.PostAsJsonAsync("/api/places", new { name = "Mole Antonelliana", latitude = 45.0690, longitude = 7.6933 }));
        var carlaVisits = (await carla.GetFromJsonAsync<List<PlaceVisitsDto>>("/api/places/visits", ApiJson.Options))!;
        Assert.Equal((carlaPlace.Id, 1.0, 1), (Assert.Single(carlaVisits).PlaceId, carlaVisits[0].Rating, carlaVisits[0].RatingCount));
    }

    [Fact]
    public async Task MemoryPage_ShowsDiaryAndReviews_OnlyWithTheOption()
    {
        var (anna, annaId, bea, beaId, trip, _) = await TripAsync();
        var mole = trip.Days[0].Stops[0];
        await Read(await anna.PutAsync($"/api/trips/{trip.Id}/stops/{mole.Id}/visit", null));
        await Read(await anna.PutAsJsonAsync($"/api/trips/{trip.Id}/stops/{mole.Id}/reviews/{annaId}", new { rating = 4 }));
        await Read(await bea.PutAsJsonAsync($"/api/trips/{trip.Id}/stops/{mole.Id}/reviews/{beaId}", new { rating = 5, comment = "Ascensore da brividi" }));
        await Read(await bea.PostAsJsonAsync($"/api/trips/{trip.Id}/diary", new { dayId = trip.Days[0].Id, text = "Giornata di sole sul Po" }));

        var settings = await Read<MemorySettingsDto>(await anna.PutAsJsonAsync($"/api/trips/{trip.Id}/memory", new { days = 30, language = "it" }));
        Assert.False(settings.Link!.IncludeDiary);
        var html = WebUtility.HtmlDecode(await factory.CreateClient().GetStringAsync(settings.Link.Url));
        Assert.DoesNotContain("Ascensore da brividi", html);
        Assert.DoesNotContain("Giornata di sole sul Po", html);
        Assert.DoesNotContain("Ci siamo stati", html);

        settings = await Read<MemorySettingsDto>(await anna.PutAsJsonAsync($"/api/trips/{trip.Id}/memory", new { includeDiary = true }));
        Assert.True(settings.Link!.IncludeDiary);
        html = WebUtility.HtmlDecode(await factory.CreateClient().GetStringAsync(settings.Link.Url));
        Assert.Contains("Ci siamo stati – 4,5 su 5 (2 voti)", html);
        Assert.Contains("“Ascensore da brividi”", html);
        Assert.Contains("Giornata di sole sul Po", html);
        Assert.Contains("Diario", html);
        // Solo il nome di battesimo, mai le email.
        Assert.DoesNotContain("@", html.Split("<body>")[1].Split("<script")[0]);
    }
}
