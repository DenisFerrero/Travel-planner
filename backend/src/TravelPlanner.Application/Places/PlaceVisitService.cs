using Microsoft.EntityFrameworkCore;
using TravelPlanner.Application.Abstractions;

namespace TravelPlanner.Application.Places;

/// <summary>Viaggio in cui si è stati in un luogo: <see cref="Date"/> è la giornata della tappa.</summary>
public record PlaceTripVisitDto(Guid TripId, string TripName, DateOnly Date);

/// <summary>Riassunto di un luogo salvato: media dei voti alle tappe che lo riguardano e viaggi in cui ci si è stati.</summary>
public record PlaceVisitsDto(Guid PlaceId, double? Rating, int RatingCount, List<PlaceTripVisitDto> Trips);

/// <summary>
/// Collega i luoghi salvati di un utente alle tappe visitate o votate dei viaggi a cui partecipa. I luoghi sono di
/// ciascuno, le tappe del viaggio: una tappa riguarda un luogo se ne è stata creata, se ha lo stesso riferimento
/// OpenStreetMap o se ha lo stesso nome a meno di 100 m. Contano solo i viaggi di cui l'utente fa parte adesso, così
/// voti e frasi non escono dal gruppo che li ha scritti.
/// </summary>
public class PlaceVisitService(IAppDbContext db)
{
    public const double SamePlaceMeters = 100;

    public async Task<List<PlaceVisitsDto>> ListAsync(Guid userId, CancellationToken ct = default)
    {
        var places = await db.Places.AsNoTracking().Where(p => p.OwnerId == userId)
            .Select(p => new { p.Id, p.Name, p.OsmRef, p.Location })
            .ToListAsync(ct);
        if (places.Count == 0)
            return [];

        var tripIds = db.TripMembers.Where(m => m.UserId == userId).Select(m => m.TripId);
        var stops = await (
                from s in db.Stops.AsNoTracking()
                join d in db.TripDays on s.DayId equals d.Id
                join t in db.Trips on d.TripId equals t.Id
                where tripIds.Contains(t.Id) && (s.VisitedAt != null || db.StopReviews.Any(r => r.StopId == s.Id))
                select new
                {
                    s.Id,
                    s.PlaceId,
                    s.Name,
                    s.Location,
                    TripId = t.Id,
                    TripName = t.Name,
                    d.Date,
                    // Riferimento del luogo da cui è nata la tappa, anche se è di un altro partecipante (non esce da qui).
                    OsmRef = db.Places.Where(p => p.Id == s.PlaceId).Select(p => p.OsmRef).FirstOrDefault(),
                })
            .ToListAsync(ct);
        if (stops.Count == 0)
            return [];

        var stopIds = stops.Select(s => s.Id).ToList();
        var ratings = (await db.StopReviews.AsNoTracking().Where(r => stopIds.Contains(r.StopId)).Select(r => new { r.StopId, r.Rating }).ToListAsync(ct))
            .ToLookup(r => r.StopId, r => r.Rating);

        var result = new List<PlaceVisitsDto>();
        foreach (var place in places)
        {
            var name = Normalize(place.Name);
            var matches = stops.Where(s =>
                s.PlaceId == place.Id
                || place.OsmRef is not null && s.OsmRef == place.OsmRef
                || Normalize(s.Name) == name && GeoMath.DistanceMeters(place.Location.Y, place.Location.X, s.Location.Y, s.Location.X) <= SamePlaceMeters).ToList();
            if (matches.Count == 0)
                continue;
            var votes = matches.SelectMany(s => ratings[s.Id]).ToList();
            var trips = matches.GroupBy(s => s.TripId)
                .Select(g => new PlaceTripVisitDto(g.Key, g.First().TripName, g.Min(s => s.Date)))
                .OrderByDescending(v => v.Date)
                .ToList();
            result.Add(new PlaceVisitsDto(place.Id, votes.Count == 0 ? null : Math.Round(votes.Average(), 1), votes.Count, trips));
        }
        return result;
    }

    private static string Normalize(string name) => name.Trim().ToLowerInvariant();
}
