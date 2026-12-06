using NetTopologySuite.Geometries;

namespace TravelPlanner.Domain.Trips;

/// <summary>
/// Pernottamento (hotel, appartamento, campeggio...) per una o più notti consecutive.
/// La notte di una data è quella che inizia la sera di quel giorno: check-in il 10 per 2 notti = notti del 10 e dell'11.
/// </summary>
public class Lodging
{
    public const int MaxNights = 60;

    public Guid Id { get; set; } = Guid.CreateVersion7();

    public Guid TripId { get; set; }

    /// <summary>Luogo salvato da cui è nato (nome e coordinate sono copiati, come per le tappe).</summary>
    public Guid? PlaceId { get; set; }

    public required string Name { get; set; }

    /// <summary>Coordinate WGS84 (SRID 4326): X = longitudine, Y = latitudine.</summary>
    public required Point Location { get; set; }

    public string? Address { get; set; }

    public DateOnly CheckIn { get; set; }

    public int Nights { get; set; } = 1;

    public string? Notes { get; set; }

    public DateOnly CheckOut => CheckIn.AddDays(Nights);

    public bool CoversNight(DateOnly night) => night >= CheckIn && night < CheckOut;
}

/// <summary>Come si sceglie il punto di partenza o di arrivo di una giornata.</summary>
public enum AnchorKind
{
    /// <summary>Consigliato dai pernottamenti (impostazione predefinita).</summary>
    Auto,

    /// <summary>Nessun punto: la giornata inizia o finisce alla prima/ultima tappa.</summary>
    None,

    /// <summary>Un pernottamento scelto.</summary>
    Lodging,

    /// <summary>Un punto qualsiasi, es. in un viaggio on the road.</summary>
    Custom,
}

/// <summary>Impostazione salvata del punto di partenza o di arrivo di una giornata.</summary>
public record DayAnchor(AnchorKind Kind, Guid? LodgingId = null, string? Name = null, double? Latitude = null, double? Longitude = null)
{
    public static readonly DayAnchor Auto = new(AnchorKind.Auto);
}

/// <summary>Punto di partenza o arrivo effettivo della giornata; <see cref="JourneyId"/>: luogo d'arrivo di uno spostamento.</summary>
public record ResolvedAnchor(string Name, double Latitude, double Longitude, Guid? LodgingId, bool Suggested, Guid? JourneyId = null);

public static class DayAnchors
{
    /// <summary>
    /// Partenza consigliata: l'alloggio della notte precedente e, il primo giorno, quello della sera stessa (si parte da
    /// lì dopo aver lasciato i bagagli). Gli spostamenti la cambiano in <c>DayLayout</c>.
    /// </summary>
    public static ResolvedAnchor? Start(TripDay day, IReadOnlyList<Lodging> lodgings) =>
        Resolve(day.StartAnchor, lodgings, () => Night(lodgings, day.Date.AddDays(-1)) ?? Night(lodgings, day.Date));

    /// <summary>Arrivo consigliato: l'alloggio in cui si dorme quella notte.</summary>
    public static ResolvedAnchor? End(TripDay day, IReadOnlyList<Lodging> lodgings) =>
        Resolve(day.EndAnchor, lodgings, () => Night(lodgings, day.Date));

    public static Lodging? Night(IReadOnlyList<Lodging> lodgings, DateOnly night) => lodgings.FirstOrDefault(l => l.CoversNight(night));

    private static ResolvedAnchor? Resolve(DayAnchor anchor, IReadOnlyList<Lodging> lodgings, Func<Lodging?> suggested)
    {
        switch (anchor.Kind)
        {
            case AnchorKind.None:
                return null;
            case AnchorKind.Custom when anchor is { Latitude: { } lat, Longitude: { } lon }:
                return new ResolvedAnchor(anchor.Name ?? "Punto di partenza", lat, lon, null, false);
            case AnchorKind.Lodging when lodgings.FirstOrDefault(l => l.Id == anchor.LodgingId) is { } chosen:
                return From(chosen, false);
            default:
                // Automatico, oppure un pernottamento che non esiste più.
                return suggested() is { } lodging ? From(lodging, true) : null;
        }
    }

    private static ResolvedAnchor From(Lodging l, bool suggested) => new(l.Name, l.Location.Y, l.Location.X, l.Id, suggested);
}
