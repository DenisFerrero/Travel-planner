using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text;
using System.Xml.Linq;
using TravelPlanner.Application.Exports;
using TravelPlanner.Application.Trips;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Trips;

public class ExportTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static async Task<TripDto> Read(HttpResponseMessage response)
    {
        Assert.True(response.IsSuccessStatusCode, await response.Content.ReadAsStringAsync());
        return (await response.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
    }

    /// <summary>Viaggio a Torino di due giorni: due tappe il primo giorno, un pernottamento di due notti.</summary>
    private async Task<(HttpClient Owner, TripDto Trip)> TripAsync()
    {
        var (owner, _) = await factory.CreateUserAsync();
        var trip = await Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Torino, d'inverno", startDate = "2027-01-15", endDate = "2027-01-16" }));
        var day = trip.Days[0].Id;
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/lodgings", new { name = "Hotel Porta Nuova", latitude = 45.0625, longitude = 7.6781, checkIn = "2027-01-15", nights = 2 }));
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{day}/stops", new { name = "Mole Antonelliana", latitude = 45.0690, longitude = 7.6933, address = "Via Montebello, 20", notes = "Biglietti; ascensore panoramico" }));
        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{day}/stops", new { name = "Museo Egizio", latitude = 45.0684, longitude = 7.6844, durationMinutes = 150 }));
        return (owner, trip);
    }

    private static async Task<string> LinkAsync(HttpClient client, Guid tripId, string format)
    {
        var response = await client.PostAsync($"/api/trips/{tripId}/export/{format}/link", null);
        Assert.True(response.IsSuccessStatusCode, await response.Content.ReadAsStringAsync());
        return (await response.Content.ReadFromJsonAsync<ExportLinkDto>(ApiJson.Options))!.Url;
    }

    private async Task<HttpResponseMessage> OpenAsync(string url)
    {
        var response = await factory.CreateClient().GetAsync(url);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        return response;
    }

    [Theory]
    [InlineData(632, "10:32")]
    [InlineData(1440 + 15, "00:15 (+1)")]
    [InlineData(3 * 1440 + 632, "10:32 (+3)")]
    public void ClockWithDays_ShowsDaysAfterTheDay(int minute, string expected)
    {
        // C-34: una tappa lontana a piedi fa finire la giornata giorni dopo, non "alle 10:32".
        Assert.Equal(expected, ExportTexts.ClockWithDays(minute));
    }

    [Fact]
    public async Task Calendar_HasOneEventPerStopAndLodging_InUtc()
    {
        var (owner, trip) = await TripAsync();

        var response = await OpenAsync(await LinkAsync(owner, trip.Id, "ics"));
        Assert.Equal("text/calendar", response.Content.Headers.ContentType!.MediaType);
        Assert.Equal("torino-d-inverno.ics", response.Content.Headers.ContentDisposition!.FileNameStar);
        var ics = await response.Content.ReadAsStringAsync();

        Assert.StartsWith("BEGIN:VCALENDAR\r\n", ics);
        Assert.Equal(3, ics.Split("BEGIN:VEVENT").Length - 1);
        // Torino in inverno = UTC+1; la prima tappa (dopo la tratta dall'hotel) dura un'ora.
        var arrival = new DateTime(2027, 1, 15, 0, 0, 0, DateTimeKind.Utc).AddMinutes(trip.Days[0].Stops[0].ArrivalMinute - 60);
        Assert.Contains($"DTSTART:{arrival:yyyyMMdd'T'HHmmss'Z'}\r\nDTEND:{arrival.AddHours(1):yyyyMMdd'T'HHmmss'Z'}\r\nSUMMARY:Mole Antonelliana", ics);
        Assert.Contains("LOCATION:Via Montebello\\, 20", ics);
        Assert.Contains("Biglietti\\; ascensore panoramico", ics.Replace("\r\n ", ""));
        Assert.Contains("DTSTART;VALUE=DATE:20270115\r\nDTEND;VALUE=DATE:20270117\r\nSUMMARY:Pernottamento: Hotel Porta Nuova", ics);
        Assert.All(ics.Split("\r\n"), line => Assert.True(Encoding.UTF8.GetByteCount(line) <= 75, line));
    }

    [Fact]
    public async Task Gpx_HasWaypointsAndOneTrackPerDayWithLegs()
    {
        var (owner, trip) = await TripAsync();

        var response = await OpenAsync(await LinkAsync(owner, trip.Id, "gpx"));
        var gpx = XDocument.Parse(await response.Content.ReadAsStringAsync());
        XNamespace ns = "http://www.topografix.com/GPX/1/1";

        var names = gpx.Root!.Elements(ns + "wpt").Select(w => w.Element(ns + "name")!.Value).ToList();
        Assert.Equal(["Mole Antonelliana", "Museo Egizio", "Hotel Porta Nuova"], names);
        // Primo giorno: hotel → Mole → Egizio → hotel; il secondo non ha tappe e non ha traccia.
        var track = Assert.Single(gpx.Root.Elements(ns + "trk"));
        Assert.StartsWith("Giorno 1", track.Element(ns + "name")!.Value);
        Assert.Equal(3, track.Elements(ns + "trkseg").Count());
    }

    [Fact]
    public async Task Pdf_IsGenerated_InTheLanguageOfTheRequest()
    {
        var (owner, trip) = await TripAsync();
        owner.DefaultRequestHeaders.AcceptLanguage.Add(new StringWithQualityHeaderValue("en"));

        var url = await LinkAsync(owner, trip.Id, "pdf");
        Assert.Contains("lang=en", url);
        var response = await OpenAsync(url);
        Assert.Equal("application/pdf", response.Content.Headers.ContentType!.MediaType);
        var bytes = await response.Content.ReadAsByteArrayAsync();
        Assert.Equal("%PDF", Encoding.ASCII.GetString(bytes, 0, 4));
    }

    [Fact]
    public async Task Pdf_IncludesChecklistAndBudget()
    {
        var (owner, trip) = await TripAsync();
        var me = trip.Members.Single().UserId;
        var checklist = $"/api/trips/{trip.Id}/checklist";
        await Read(await owner.PostAsJsonAsync(checklist, new { kind = "Todo", text = "Prenotare la Mole", assigneeUserId = me, dueDate = "2027-01-10" }));
        trip = await Read(await owner.PostAsJsonAsync(checklist, new { kind = "Todo", text = "Comprare la Torino Card" }));
        await Read(await owner.PutAsync($"{checklist}/{trip.Checklist.Single(i => i.Text == "Comprare la Torino Card").Id}/done/{me}", null));
        await Read(await owner.PostAsJsonAsync(checklist, new { kind = "Packing", text = "Documento d'identità", perPerson = true, notes = "Anche la tessera sanitaria" }));
        await Read(await owner.PutAsJsonAsync($"/api/trips/{trip.Id}/budget", new { total = 400m, categories = new[] { new { category = "Food", amount = 150m } } }));
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses", new { description = "Bicerin", category = "Food", amount = 180m, paidByUserId = me }));

        var bytes = await (await OpenAsync(await LinkAsync(owner, trip.Id, "pdf"))).Content.ReadAsByteArrayAsync();
        Assert.Equal("%PDF", Encoding.ASCII.GetString(bytes, 0, 4));
    }

    [Fact]
    public async Task Links_AreOnlyForParticipants_AndCannotBeAltered()
    {
        var (owner, trip) = await TripAsync();
        var (stranger, _) = await factory.CreateUserAsync();

        Assert.Equal(HttpStatusCode.NotFound, (await stranger.PostAsync($"/api/trips/{trip.Id}/export/ics/link", null)).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await owner.PostAsync($"/api/trips/{trip.Id}/export/docx/link", null)).StatusCode);

        var url = await LinkAsync(owner, trip.Id, "ics");
        var anonymous = factory.CreateClient();
        Assert.Equal(HttpStatusCode.Forbidden, (await anonymous.GetAsync(url.Replace("/ics?", "/pdf?"))).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await anonymous.GetAsync(url.Replace("lang=it", "lang=en"))).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await anonymous.GetAsync(url.Replace(trip.Id.ToString(), Guid.NewGuid().ToString()))).StatusCode);
    }

    [Theory]
    [InlineData("Torino, d'inverno", "torino-d-inverno")]
    [InlineData("Città & Mare 2027!", "citta-mare-2027")]
    [InlineData("東京", "viaggio")]
    public void FileName_IsSafe(string name, string expected) => Assert.Equal(expected, TripExportService.FileName(name));
}
