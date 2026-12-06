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

    private static string Stamp(DateTime utc) => utc.ToString("yyyyMMdd'T'HHmmss'Z'");

    [Fact]
    public async Task Calendar_StopsAfterAFlight_AreInTheLocalTimeOfThePlace()
    {
        // Viaggio nel fuso di Roma con un volo all'alba per Lisbona: la giornata si svolge a Lisbona (UTC+1 in aprile,
        // Roma è UTC+2) e la tappa delle 11:00 è alle 11:00 di Lisbona, non di Roma.
        var (owner, _) = await factory.CreateUserAsync();
        var trip = await Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Roma e Lisbona", startDate = "2027-04-10", endDate = "2027-04-12", timeZone = "Europe/Rome" }));
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/stops", new { name = "Colosseo", latitude = 41.8902, longitude = 12.4922 }));
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/journeys", new
        {
            legs = new[]
            {
                new
                {
                    kind = "Flight",
                    from = new { name = "Roma Fiumicino", latitude = 41.8003, longitude = 12.2389 },
                    to = new { name = "Lisbona Humberto Delgado", latitude = 38.7742, longitude = -9.1342 },
                    departureDate = "2027-04-11",
                    departureTime = "06:00",
                    arrivalDate = "2027-04-11",
                    arrivalTime = "07:50",
                },
            },
        }));
        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[1].Id}/stops",
            new { name = "Torre di Belém", latitude = 38.6916, longitude = -9.2160, fixedTime = "11:00" }));

        Assert.Equal("Europe/Rome", trip.Days[0].TimeZone);
        Assert.Equal("Europe/Lisbon", trip.Days[1].TimeZone);
        var rome = trip.Days[0].Stops[0];
        var belem = trip.Days[1].Stops[0];
        Assert.True(belem.ArrivalMinute >= 11 * 60);

        var ics = await (await OpenAsync(await LinkAsync(owner, trip.Id, "ics"))).Content.ReadAsStringAsync();
        // L'arrivo (dalle 11:00 in poi, conta la tratta dall'aeroporto) è nell'ora di Lisbona, UTC+1 in aprile.
        Assert.Contains($"DTSTART:{Stamp(new DateTime(2027, 4, 11, 0, 0, 0, DateTimeKind.Utc).AddMinutes(belem.ArrivalMinute - 60))}\r\n", ics);
        Assert.Contains($"DTSTART:{Stamp(new DateTime(2027, 4, 10, 0, 0, 0, DateTimeKind.Utc).AddMinutes(rome.ArrivalMinute - 120))}\r\n", ics);
        // Lo spostamento resta nei fusi dei suoi aeroporti, porta a porta: in aeroporto 2 ore prima (le 4:00 di Roma, 2:00 UTC),
        // liberi mezz'ora dopo l'arrivo (le 8:20 di Lisbona, 7:20 UTC).
        Assert.Contains("DTSTART:20270411T020000Z\r\nDTEND:20270411T072000Z\r\n", ics);
    }

    [Theory]
    // Ultima domenica di marzo: alle 2 si passa all'ora legale (UTC+2).
    [InlineData("2027-03-28", 2)]
    // Ultima domenica di ottobre: alle 3 si torna all'ora solare (UTC+1).
    [InlineData("2027-10-31", 1)]
    public async Task Calendar_OnTheDayTheClocksChange_KeepsTheClockTime(string date, int offsetHours)
    {
        var (owner, _) = await factory.CreateUserAsync();
        var trip = await Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Cambio d'ora", startDate = date, endDate = date, timeZone = "Europe/Rome" }));
        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/stops",
            new { name = "Pantheon", latitude = 41.8986, longitude = 12.4769, fixedTime = "10:00" }));
        Assert.Equal(10 * 60, trip.Days[0].Stops[0].ArrivalMinute);

        var ics = await (await OpenAsync(await LinkAsync(owner, trip.Id, "ics"))).Content.ReadAsStringAsync();
        var day = DateOnly.Parse(date, System.Globalization.CultureInfo.InvariantCulture).ToDateTime(TimeOnly.MinValue, DateTimeKind.Utc);
        Assert.Contains($"DTSTART:{Stamp(day.AddHours(10 - offsetHours))}\r\n", ics);
    }

    [Fact]
    public async Task Calendar_EscapesLineBreaksAndControlCharacters()
    {
        // Un \r isolato nel nome non deve diventare una nuova riga (con proprietà aggiunte) nel calendario.
        var (owner, _) = await factory.CreateUserAsync();
        var trip = await Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Iniezione", startDate = "2027-05-10", endDate = "2027-05-10" }));
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/stops",
            new { name = "Mole\rURL:https://example.org\u0007" + (char)0x2028 + "BEGIN:VALARM", latitude = 45.0690, longitude = 7.6933, notes = "Una\r\nDue\nTre\tquattro" }));

        var ics = await (await OpenAsync(await LinkAsync(owner, trip.Id, "ics"))).Content.ReadAsStringAsync();
        var unfolded = ics.Replace("\r\n ", "");
        Assert.Contains("SUMMARY:Mole\\nURL:https://example.org\\nBEGIN:VALARM\r\n", unfolded, StringComparison.Ordinal);
        Assert.Contains("Una\\nDue\\nTre\tquattro", unfolded, StringComparison.Ordinal);
        Assert.DoesNotContain((char)7, ics);
        Assert.DoesNotContain((char)0x2028, ics);
        // Le uniche interruzioni di riga sono i CRLF del formato.
        Assert.DoesNotContain("\r", ics.Replace("\r\n", ""), StringComparison.Ordinal);
        Assert.DoesNotContain("\n", ics.Replace("\r\n", ""), StringComparison.Ordinal);
        Assert.DoesNotContain(ics.Split("\r\n"), l => l.StartsWith("BEGIN:VALARM", StringComparison.Ordinal));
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
