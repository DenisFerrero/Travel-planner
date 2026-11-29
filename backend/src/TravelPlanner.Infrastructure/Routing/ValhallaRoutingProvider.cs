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

    public async Task<IReadOnlyList<RouteOption>> RouteAsync(TravelMode mode, GeoPoint from, GeoPoint to, CancellationToken ct = default)
    {
        var request = new
        {
            locations = new[] { new { lat = from.Latitude, lon = from.Longitude }, new { lat = to.Latitude, lon = to.Longitude } },
            costing = mode switch
            {
                TravelMode.Bike => "bicycle",
                TravelMode.Car => "auto",
                _ => "pedestrian",
            },
            alternates = Alternates,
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

    internal record RouteResponse(Trip? Trip, List<Alternate>? Alternates);

    internal record Alternate(Trip? Trip);

    internal record Trip(List<Leg> Legs, Summary Summary);

    internal record Leg(string Shape, List<Maneuver>? Maneuvers);

    internal record Maneuver([property: JsonPropertyName("street_names")] string[]? StreetNames, double Length);

    internal record Summary(double Length, double Time);
}
