using System.Net;
using System.Text;
using Microsoft.Extensions.Time.Testing;
using TravelPlanner.Application.Routing;
using TravelPlanner.Domain.Trips;
using TravelPlanner.Infrastructure.Routing;

namespace TravelPlanner.Tests.Routing;

public class RoutingProviderTests
{
    private static readonly GeoPoint PortaNuova = new(45.0625, 7.6786);
    private static readonly GeoPoint PiazzaCastello = new(45.0710, 7.6855);

    [Fact]
    public void Polyline_DecodesGoogleReferenceExample()
    {
        var points = Polyline.Decode("_p~iF~ps|U_ulLnnqC_mqNvxq`@", 5);

        Assert.Equal([[38.5, -120.2], [40.7, -120.95], [43.252, -126.453]], points);
    }

    [Fact]
    public async Task Valhalla_MapsRouteAndAlternates_WithMainStreets()
    {
        var shape = Encode([[45.0625, 7.6786], [45.071, 7.6855]], 6);
        var body = $$"""
            {
              "trip": {
                "legs": [{ "shape": "{{shape}}", "maneuvers": [
                  { "street_names": ["Via Roma"], "length": 0.8 },
                  { "street_names": ["Piazza San Carlo"], "length": 0.2 },
                  { "length": 0.01 }
                ]}],
                "summary": { "length": 1.05, "time": 812.4 }
              },
              "alternates": [
                { "trip": { "legs": [{ "shape": "{{shape}}", "maneuvers": [{ "street_names": ["Via Lagrange"], "length": 1.1 }] }],
                            "summary": { "length": 1.12, "time": 870 } } }
              ]
            }
            """;
        var handler = new StubHandler(HttpStatusCode.OK, body);
        var provider = new ValhallaRoutingProvider(new HttpClient(handler) { BaseAddress = new Uri("http://valhalla.test/") });

        var options = await provider.RouteAsync(TravelMode.Walk, [PortaNuova, PiazzaCastello]);

        Assert.Contains("\"costing\":\"pedestrian\"", handler.LastBody);
        Assert.Equal(2, options.Count);
        Assert.Equal(812, options[0].DurationSeconds);
        Assert.Equal(1050, options[0].DistanceMeters);
        Assert.Equal("Via Roma, Piazza San Carlo", options[0].Summary);
        Assert.Equal([45.0625, 7.6786], options[0].Path[0]);
        Assert.Equal("Via Lagrange", options[1].Summary);
    }

    [Fact]
    public async Task Valhalla_NoRoute_ReturnsEmpty_ServerError_Throws()
    {
        var noRoute = new ValhallaRoutingProvider(new HttpClient(new StubHandler(HttpStatusCode.BadRequest, "{\"error_code\":442}")) { BaseAddress = new Uri("http://v/") });
        Assert.Empty(await noRoute.RouteAsync(TravelMode.Car, [PortaNuova, PiazzaCastello]));

        var broken = new ValhallaRoutingProvider(new HttpClient(new StubHandler(HttpStatusCode.ServiceUnavailable, "")) { BaseAddress = new Uri("http://v/") });
        await Assert.ThrowsAsync<RoutingUnavailableException>(() => broken.RouteAsync(TravelMode.Car, [PortaNuova, PiazzaCastello]));

        // Una pagina al posto dei dati (proxy, riavvio) vale come servizio fermo: si stima, non un errore 500.
        var page = new ValhallaRoutingProvider(new HttpClient(new StubHandler(HttpStatusCode.OK, "<html>Manutenzione</html>")) { BaseAddress = new Uri("http://v/") });
        await Assert.ThrowsAsync<RoutingUnavailableException>(() => page.RouteAsync(TravelMode.Car, [PortaNuova, PiazzaCastello]));
        await Assert.ThrowsAsync<RoutingUnavailableException>(() => page.MatrixAsync(TravelMode.Car, [PortaNuova, PiazzaCastello]));
    }

    private sealed class SilentHandler : HttpMessageHandler
    {
        protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct)
        {
            await Task.Delay(Timeout.Infinite, ct);
            throw new InvalidOperationException();
        }
    }

    [Fact]
    public async Task AbandonedRequest_IsNotAFailureOfTheService_ButATimeoutIs()
    {
        // R4-11: chi chiudeva l'app mentre si calcolava un percorso spegneva i percorsi per tutti.
        HttpClient Client(TimeSpan timeout) => new(new SilentHandler()) { BaseAddress = new Uri("http://v/"), Timeout = timeout };
        var day = new DateOnly(2027, 4, 10);
        var at = new DateTime(2027, 4, 10, 9, 0, 0);

        using var gone = new CancellationTokenSource(50);
        var patient = Client(TimeSpan.FromMinutes(1));
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => new ValhallaRoutingProvider(patient).RouteAsync(TravelMode.Car, [PortaNuova, PiazzaCastello], gone.Token));
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => new ValhallaRoutingProvider(patient).MatrixAsync(TravelMode.Car, [PortaNuova, PiazzaCastello], gone.Token));

        var slow = Client(TimeSpan.FromMilliseconds(50));
        await Assert.ThrowsAsync<RoutingUnavailableException>(() => new ValhallaRoutingProvider(slow).RouteAsync(TravelMode.Car, [PortaNuova, PiazzaCastello], CancellationToken.None));
    }

    [Theory]
    [InlineData("<html>Bad gateway</html>")]
    [InlineData("")]
    [InlineData("null")]
    [InlineData("{\"trip\":")]
    public async Task UnreadableAnswer_IsAnUnavailableService_NotAnError(string body)
    {
        // R4-13: diventava un errore 500 dell'API invece di una stima.
        HttpClient Client() => new(new StubHandler(HttpStatusCode.OK, body)) { BaseAddress = new Uri("http://v/") };
        var valhalla = new ValhallaRoutingProvider(Client());
        await Assert.ThrowsAsync<RoutingUnavailableException>(() => valhalla.RouteAsync(TravelMode.Walk, [PortaNuova, PiazzaCastello]));
        await Assert.ThrowsAsync<RoutingUnavailableException>(() => valhalla.MatrixAsync(TravelMode.Walk, [PortaNuova, PiazzaCastello]));
    }

    [Fact]
    public async Task Valhalla_Matrix_MapsSecondsAndUnreachableCells()
    {
        const string body = """
            { "sources_to_targets": [
                [ { "time": 0, "distance": 0 }, { "time": 862.4, "distance": 1.2 } ],
                [ { "time": 870, "distance": 1.2 }, { "time": null, "distance": null } ] ] }
            """;
        var handler = new StubHandler(HttpStatusCode.OK, body);
        var provider = new ValhallaRoutingProvider(new HttpClient(handler) { BaseAddress = new Uri("http://v/") });

        var matrix = await provider.MatrixAsync(TravelMode.Bike, [PortaNuova, PiazzaCastello]);

        Assert.Contains("\"costing\":\"bicycle\"", handler.LastBody);
        Assert.Equal(862, matrix[0][1]);
        Assert.Equal(870, matrix[1][0]);
        Assert.Null(matrix[1][1]);
    }

    private static string OtpResponse(DateTimeOffset start, bool withTransit = true)
    {
        long Ms(int minutes) => start.AddMinutes(minutes).ToUnixTimeMilliseconds();
        var transitLeg = withTransit
            ? $$"""
              ,{ "mode": "TRAM", "startTime": {{Ms(6)}}, "endTime": {{Ms(14)}}, "distance": 2100, "transitLeg": true, "headsign": "Gerbido",
                 "from": { "name": "Porta Nuova" }, "to": { "name": "Castello" }, "route": { "shortName": "4", "longName": "Falchera - Mirafiori" },
                 "legGeometry": { "points": "_p~iF~ps|U" } }
              """
            : "";
        return $$"""
            { "data": { "plan": { "itineraries": [
              { "duration": 1080, "legs": [
                { "mode": "WALK", "startTime": {{Ms(0)}}, "endTime": {{Ms(5)}}, "distance": 350.4, "transitLeg": false,
                  "from": { "name": "Origine" }, "to": { "name": "Porta Nuova" }, "legGeometry": { "points": "_p~iF~ps|U" } }
                {{transitLeg}}
              ]}
            ] } } }
            """;
    }

    [Fact]
    public async Task Otp_MapsItineraryToLocalMinutes()
    {
        var rome = TimeZoneInfo.FindSystemTimeZoneById("Europe/Rome");
        var departure = new DateTime(2026, 12, 3, 10, 30, 0);
        var start = new DateTimeOffset(departure, rome.GetUtcOffset(departure));
        var handler = new StubHandler(HttpStatusCode.OK, OtpResponse(start));
        var provider = new OtpTransitProvider(new HttpClient(handler) { BaseAddress = new Uri("http://otp.test/") }, new FakeTimeProvider(new DateTimeOffset(2026, 11, 29, 8, 0, 0, TimeSpan.Zero)));

        var options = await provider.PlanAsync(PortaNuova, PiazzaCastello, new DateOnly(2026, 12, 3), departure, "Europe/Rome");

        Assert.Contains("\"date\":\"2026-12-03\"", handler.LastBody);
        Assert.Contains("\"time\":\"10:30\"", handler.LastBody);
        var option = Assert.Single(options);
        Assert.Equal("Tram 4", option.Summary);
        Assert.Equal(630, option.StartMinute);
        Assert.Equal(644, option.EndMinute);
        Assert.False(option.Indicative);
        var tram = option.Steps![1];
        Assert.Equal("4", tram.Line);
        Assert.Equal("Gerbido", tram.Headsign);
        Assert.Equal(636, tram.StartMinute);
        Assert.Null(option.Steps[0].Line);
    }

    [Fact]
    public async Task Otp_OutsideFeedCalendar_RetriesOnSameWeekdayAndMarksIndicative()
    {
        // Viaggio ad aprile 2027, feed valido solo nelle prossime settimane: la prima risposta è solo a piedi.
        var rome = TimeZoneInfo.FindSystemTimeZoneById("Europe/Rome");
        var departure = new DateTime(2027, 4, 10, 10, 30, 0); // sabato
        var representative = new DateTime(2026, 12, 5, 10, 30, 0); // primo sabato da oggi (domenica 29/11)
        var handler = new SequenceHandler(
            OtpResponse(new DateTimeOffset(departure, rome.GetUtcOffset(departure)), withTransit: false),
            OtpResponse(new DateTimeOffset(representative, rome.GetUtcOffset(representative))));
        var provider = new OtpTransitProvider(new HttpClient(handler) { BaseAddress = new Uri("http://otp.test/") }, new FakeTimeProvider(new DateTimeOffset(2026, 11, 29, 8, 0, 0, TimeSpan.Zero)));
        var farAway = new GeoPoint(45.1100, 7.6400);

        var options = await provider.PlanAsync(PortaNuova, farAway, new DateOnly(2027, 4, 10), departure, "Europe/Rome");

        Assert.Contains("\"date\":\"2026-12-05\"", handler.Bodies[1]);
        var option = Assert.Single(options);
        Assert.True(option.Indicative);
        // I minuti restano riferiti alla giornata del viaggio.
        Assert.Equal(630, option.StartMinute);
    }

    [Theory]
    [InlineData("2027-04-10", "2026-11-29", "2026-12-05")]
    [InlineData("2027-04-11", "2026-11-29", "2026-11-29")]
    [InlineData("2027-04-12", "2026-11-29", "2026-11-30")]
    public void Otp_RepresentativeDate_IsNextSameWeekday(string date, string today, string expected)
    {
        Assert.Equal(DateOnly.Parse(expected), OtpTransitProvider.RepresentativeDate(DateOnly.Parse(date), DateOnly.Parse(today)));
    }

    [Fact]
    public void Estimate_UsesDetourFactorAndModeSpeed()
    {
        var walk = RouteEstimator.Estimate(TravelMode.Walk, PortaNuova, PiazzaCastello);
        var bike = RouteEstimator.Estimate(TravelMode.Bike, PortaNuova, PiazzaCastello);

        // ~1,1 km in linea d'aria → ~1,45 km stimati: ~19 minuti a piedi, ~6 in bici.
        Assert.InRange(walk.DistanceMeters, 1350, 1550);
        Assert.InRange(walk.DurationSeconds / 60, 17, 21);
        Assert.InRange(bike.DurationSeconds / 60, 5, 7);
        Assert.Equal(2, walk.Path.Length);

        // In auto in città come prima; Barcellona-Madrid (~505 km in linea d'aria) in circa 8 ore, non 26.
        Assert.InRange(RouteEstimator.Estimate(TravelMode.Car, PortaNuova, PiazzaCastello).DurationSeconds / 60, 8, 9);
        var long_ = RouteEstimator.Estimate(TravelMode.Car, new GeoPoint(41.4036, 2.1744), new GeoPoint(40.4140, -3.6940));
        Assert.InRange(long_.DurationSeconds / 3600.0, 7.5, 8.8);
    }

    /// <summary>Codifica di riferimento (algoritmo Google) per costruire risposte realistiche.</summary>
    private static string Encode(double[][] points, int precision)
    {
        var factor = Math.Pow(10, precision);
        var sb = new StringBuilder();
        long prevLat = 0, prevLon = 0;
        foreach (var p in points)
        {
            long lat = (long)Math.Round(p[0] * factor), lon = (long)Math.Round(p[1] * factor);
            foreach (var delta in new[] { lat - prevLat, lon - prevLon })
            {
                var v = delta < 0 ? ~(delta << 1) : delta << 1;
                while (v >= 0x20)
                {
                    sb.Append((char)((0x20 | (v & 0x1F)) + 63));
                    v >>= 5;
                }
                sb.Append((char)(v + 63));
            }
            (prevLat, prevLon) = (lat, lon);
        }
        return sb.ToString();
    }

    private class StubHandler(HttpStatusCode status, string body) : HttpMessageHandler
    {
        public string LastBody { get; private set; } = "";

        protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            LastBody = request.Content is null ? "" : await request.Content.ReadAsStringAsync(cancellationToken);
            return new HttpResponseMessage(status) { Content = new StringContent(body, Encoding.UTF8, "application/json") };
        }
    }

    private class SequenceHandler(params string[] bodies) : HttpMessageHandler
    {
        public List<string> Bodies { get; } = [];

        protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            Bodies.Add(await request.Content!.ReadAsStringAsync(cancellationToken));
            return new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent(bodies[Bodies.Count - 1], Encoding.UTF8, "application/json") };
        }
    }
}
