using System.Globalization;
using System.Net.Http.Json;
using System.Text.Json.Serialization;
using TravelPlanner.Application.Places;
using TravelPlanner.Application.Routing;

namespace TravelPlanner.Infrastructure.Routing;

/// <summary>
/// Client GraphQL di OpenTripPlanner 2. Se la data del viaggio è fuori dal calendario del feed GTFS
/// (tipicamente valido per pochi mesi), ripete la ricerca nello stesso giorno della settimana più vicino
/// e segna l'itinerario come indicativo.
/// </summary>
public class OtpTransitProvider(HttpClient http, TimeProvider clock) : ITransitRoutingProvider
{
    public const int Itineraries = 4;

    /// <summary>Sotto questa distanza un itinerario solo a piedi è plausibile e non si cerca un'altra data.</summary>
    public const double WalkOnlyPlausibleMeters = 1000;

    private const string PlanQuery = """
        query Plan($from: InputCoordinates!, $to: InputCoordinates!, $date: String!, $time: String!, $n: Int!, $arriveBy: Boolean) {
          plan(from: $from, to: $to, date: $date, time: $time, numItineraries: $n, arriveBy: $arriveBy,
               transportModes: [{ mode: WALK }, { mode: TRANSIT }]) {
            itineraries {
              duration
              legs {
                mode startTime endTime distance transitLeg headsign
                from { name } to { name }
                route { shortName longName }
                legGeometry { points }
              }
            }
          }
        }
        """;

    public async Task<IReadOnlyList<RouteOption>> PlanAsync(GeoPoint from, GeoPoint to, DateOnly day, DateTime departure, string timeZone, CancellationToken ct = default,
        bool arriveBy = false)
    {
        var zone = TimeZoneInfo.FindSystemTimeZoneById(timeZone);
        var queryDate = DateOnly.FromDateTime(departure);
        var options = await QueryAsync(from, to, day, queryDate, queryDate, departure.TimeOfDay, zone, indicative: false, arriveBy, ct);
        if (options.Any(HasTransit) || GeoMath.DistanceMeters(from.Latitude, from.Longitude, to.Latitude, to.Longitude) < WalkOnlyPlausibleMeters)
            return options;

        var today = DateOnly.FromDateTime(TimeZoneInfo.ConvertTime(clock.GetUtcNow(), zone).DateTime);
        var representative = RepresentativeDate(queryDate, today);
        if (representative == queryDate)
            return options;
        var fallback = await QueryAsync(from, to, day, queryDate, representative, departure.TimeOfDay, zone, indicative: true, arriveBy, ct);
        return fallback.Any(HasTransit) ? fallback : options;
    }

    public async Task<bool> ProbeAsync(CancellationToken ct = default)
    {
        try
        {
            using var response = await http.PostAsJsonAsync("otp/gtfs/v1", new { query = "{ feeds { feedId } }" }, ct);
            return response.IsSuccessStatusCode;
        }
        catch (Exception e) when (e is HttpRequestException or TaskCanceledException)
        {
            return false;
        }
    }

    /// <summary>Lo stesso giorno della settimana, da oggi in avanti: gli orari del feed attuale valgono lì.</summary>
    internal static DateOnly RepresentativeDate(DateOnly date, DateOnly today)
    {
        var offset = ((int)date.DayOfWeek - (int)today.DayOfWeek + 7) % 7;
        return today.AddDays(offset);
    }

    private static bool HasTransit(RouteOption option) => option.Steps?.Any(s => s.Line is not null) == true;

    private async Task<List<RouteOption>> QueryAsync(GeoPoint from, GeoPoint to, DateOnly day, DateOnly departureDate, DateOnly queryDate, TimeSpan time, TimeZoneInfo zone, bool indicative, bool arriveBy, CancellationToken ct)
    {
        var request = new
        {
            query = PlanQuery,
            variables = new
            {
                from = new { lat = from.Latitude, lon = from.Longitude },
                to = new { lat = to.Latitude, lon = to.Longitude },
                date = queryDate.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture),
                time = $"{(int)time.TotalHours % 24:00}:{time.Minutes:00}",
                n = Itineraries,
                arriveBy,
            },
        };

        PlanResponse? body;
        try
        {
            using var response = await http.PostAsJsonAsync("otp/gtfs/v1", request, ct);
            if (!response.IsSuccessStatusCode)
                throw new RoutingUnavailableException($"OpenTripPlanner ha risposto {(int)response.StatusCode}.");
            body = await RoutingResponse.ReadAsync<PlanResponse>(response, "OpenTripPlanner", ct);
        }
        catch (Exception e) when (e is HttpRequestException or TaskCanceledException)
        {
            throw new RoutingUnavailableException("OpenTripPlanner non risponde.", e);
        }
        if (body?.Errors is { Count: > 0 } errors)
            throw new RoutingUnavailableException("Errore di OpenTripPlanner: " + errors[0].Message);

        // Minuti riferiti alla giornata della tappa, anche quando si è interrogata una data rappresentativa.
        var dayOffset = (departureDate.DayNumber - day.DayNumber) * 1440;
        int Minute(long epochMs)
        {
            var local = TimeZoneInfo.ConvertTime(DateTimeOffset.FromUnixTimeMilliseconds(epochMs), zone);
            var date = DateOnly.FromDateTime(local.DateTime);
            var minute = (date.DayNumber - queryDate.DayNumber) * 1440 + local.Hour * 60 + local.Minute;
            return minute + dayOffset;
        }

        return (body?.Data?.Plan?.Itineraries ?? [])
            .Select(it => ToOption(it, Minute, indicative))
            .OrderBy(o => o.EndMinute)
            .ToList();
    }

    internal static RouteOption ToOption(Itinerary itinerary, Func<long, int> minute, bool indicative)
    {
        var steps = itinerary.Legs.Select(l => new TransitStep(
            l.Mode,
            l.TransitLeg ? l.Route?.ShortName ?? l.Route?.LongName : null,
            l.TransitLeg ? l.Headsign : null,
            PlaceName(l.From),
            PlaceName(l.To),
            minute(l.StartTime),
            minute(l.EndTime),
            (int)Math.Round(l.Distance),
            Polyline.Decode(l.LegGeometry?.Points, 5))).ToList();

        // OTP può spezzare la stessa corsa in più tratti (si resta a bordo): nel riepilogo compare una volta.
        var lines = steps
            .Where(s => s.Line is not null)
            .Select(s => $"{ModeName(s.Mode)} {s.Line}")
            .Aggregate(new List<string>(), (list, line) =>
            {
                if (list.Count == 0 || list[^1] != line)
                    list.Add(line);
                return list;
            });
        return new RouteOption(
            (int)itinerary.Duration,
            steps.Sum(s => s.DistanceMeters),
            steps.SelectMany(s => s.Path).ToArray(),
            lines.Count > 0 ? string.Join(", poi ", lines) : "A piedi",
            steps,
            steps.Count > 0 ? steps[0].StartMinute : null,
            steps.Count > 0 ? steps[^1].EndMinute : null,
            indicative);
    }

    /// <summary>OTP chiama "Origin"/"Destination" i punti di partenza e arrivo: sono le tappe, il nome lo conosce l'app.</summary>
    private static string? PlaceName(Place? place) => place?.Name is "Origin" or "Destination" ? null : place?.Name;

    internal static string ModeName(string mode) => mode switch
    {
        "BUS" => "Bus",
        "TRAM" => "Tram",
        "SUBWAY" => "Metro",
        "RAIL" => "Treno",
        "FUNICULAR" => "Funicolare",
        "FERRY" => "Traghetto",
        "CABLE_CAR" or "GONDOLA" => "Funivia",
        _ => mode,
    };

    internal record PlanResponse(PlanData? Data, List<GraphQlError>? Errors);

    internal record GraphQlError(string Message);

    internal record PlanData(Plan? Plan);

    internal record Plan(List<Itinerary>? Itineraries);

    internal record Itinerary(long Duration, List<Leg> Legs);

    internal record Leg(
        string Mode,
        long StartTime,
        long EndTime,
        double Distance,
        bool TransitLeg,
        string? Headsign,
        Place? From,
        Place? To,
        Route? Route,
        Geometry? LegGeometry);

    internal record Place(string? Name);

    internal record Route(string? ShortName, string? LongName);

    internal record Geometry([property: JsonPropertyName("points")] string? Points);
}
