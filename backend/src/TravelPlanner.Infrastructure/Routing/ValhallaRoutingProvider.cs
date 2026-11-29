using System.Net;
using System.Net.Http.Json;
using System.Text.Json.Serialization;
using TravelPlanner.Application.Routing;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Infrastructure.Routing;

/// <summary>Client di Valhalla (/route) con alternative e nomi delle vie principali per riconoscerle.</summary>
public class ValhallaRoutingProvider(HttpClient http) : IStreetRoutingProvider
{
    public const int Alternates = 2;

    public async Task<IReadOnlyList<RouteOption>> RouteAsync(TravelMode mode, IReadOnlyList<GeoPoint> locations, CancellationToken ct = default)
    {
        var request = new
        {
            // I punti intermedi sono di passaggio ("through"): niente sosta e nessuna inversione forzata.
            locations = locations.Select((p, i) => new { lat = p.Latitude, lon = p.Longitude, type = i == 0 || i == locations.Count - 1 ? "break" : "through" }),
            costing = Costing(mode),
            // Valhalla calcola alternative solo tra due punti.
            alternates = locations.Count == 2 ? Alternates : 0,
            units = "kilometers",
            language = "it-IT",
            directions_type = "maneuvers",
        };

        HttpResponseMessage response;
        try
        {
            response = await http.PostAsJsonAsync("route", request, ct);
        }
        catch (Exception e) when (e is HttpRequestException or TaskCanceledException)
        {
            throw new RoutingUnavailableException("Valhalla non risponde.", e);
        }

        using (response)
        {
            // 400: nessun percorso tra i punti (es. fuori dall'area coperta): non è un guasto del servizio.
            if (response.StatusCode == HttpStatusCode.BadRequest)
                return [];
            if (!response.IsSuccessStatusCode)
                throw new RoutingUnavailableException($"Valhalla ha risposto {(int)response.StatusCode}.");

            var body = await response.Content.ReadFromJsonAsync<RouteResponse>(ct)
                ?? throw new RoutingUnavailableException("Risposta di Valhalla vuota.");
            return new[] { body.Trip }
                .Concat(body.Alternates?.Select(a => a.Trip) ?? [])
                .Where(t => t is not null)
                .Select(t => ToOption(t!))
                .ToList();
        }
    }

    public async Task<int?[][]> MatrixAsync(TravelMode mode, IReadOnlyList<GeoPoint> points, CancellationToken ct = default)
    {
        var locations = points.Select(p => new { lat = p.Latitude, lon = p.Longitude }).ToList();
        var request = new { sources = locations, targets = locations, costing = Costing(mode), units = "kilometers" };

        HttpResponseMessage response;
        try
        {
            response = await http.PostAsJsonAsync("sources_to_targets", request, ct);
        }
        catch (Exception e) when (e is HttpRequestException or TaskCanceledException)
        {
            throw new RoutingUnavailableException("Valhalla non risponde.", e);
        }

        using (response)
        {
            if (!response.IsSuccessStatusCode)
                throw new RoutingUnavailableException($"Valhalla ha risposto {(int)response.StatusCode} alla matrice dei tempi.");
            var body = await response.Content.ReadFromJsonAsync<MatrixResponse>(ct);
            if (body?.SourcesToTargets is not { } rows || rows.Count != points.Count)
                throw new RoutingUnavailableException("Matrice dei tempi di Valhalla incompleta.");
            return rows.Select(row => row.Select(c => c.Time is { } t ? (int?)(int)Math.Round(t) : null).ToArray()).ToArray();
        }
    }

    private static string Costing(TravelMode mode) => mode switch
    {
        TravelMode.Bike => "bicycle",
        TravelMode.Car => "auto",
        _ => "pedestrian",
    };

    public async Task<bool> ProbeAsync(CancellationToken ct = default)
    {
        try
        {
            using var response = await http.GetAsync("status", ct);
            return response.IsSuccessStatusCode;
        }
        catch (Exception e) when (e is HttpRequestException or TaskCanceledException)
        {
            return false;
        }
    }

    internal static RouteOption ToOption(Trip trip)
    {
        var path = trip.Legs.SelectMany(l => Polyline.Decode(l.Shape, 6)).ToArray();
        // Le vie percorse più a lungo identificano l'alternativa ("via Corso Vittorio Emanuele II, Via Roma").
        var streets = trip.Legs
            .SelectMany(l => l.Maneuvers ?? [])
            .Where(m => m.StreetNames is { Length: > 0 })
            .GroupBy(m => m.StreetNames![0])
            .Select(g => (Name: g.Key, Length: g.Sum(m => m.Length)))
            .OrderByDescending(s => s.Length)
            .Take(2)
            .Select(s => s.Name)
            .ToList();
        return new RouteOption(
            (int)Math.Round(trip.Summary.Time),
            (int)Math.Round(trip.Summary.Length * 1000),
            path,
            streets.Count > 0 ? string.Join(", ", streets) : null);
    }

    internal record MatrixResponse([property: JsonPropertyName("sources_to_targets")] List<List<MatrixCell>>? SourcesToTargets);

    internal record MatrixCell(double? Time, double? Distance);

    internal record RouteResponse(Trip? Trip, List<Alternate>? Alternates);

    internal record Alternate(Trip? Trip);

    internal record Trip(List<Leg> Legs, Summary Summary);

    internal record Leg(string Shape, List<Maneuver>? Maneuvers);

    internal record Maneuver([property: JsonPropertyName("street_names")] string[]? StreetNames, double Length);

    internal record Summary(double Length, double Time);
}
