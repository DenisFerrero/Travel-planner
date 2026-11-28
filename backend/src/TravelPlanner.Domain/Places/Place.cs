using NetTopologySuite.Geometries;
using TravelPlanner.Domain.Users;

namespace TravelPlanner.Domain.Places;

public enum PlaceCategory
{
    Sight,
    Museum,
    Restaurant,
    Cafe,
    Bar,
    Shop,
    Park,
    Viewpoint,
    Accommodation,
    Transport,
    Other,
}

/// <summary>
/// Punto di interesse salvato da un utente, indipendente dai viaggi: in fase di costruzione di un viaggio
/// lo si sceglie dalle proprie collezioni.
/// </summary>
public class Place
{
    public Guid Id { get; set; } = Guid.CreateVersion7();

    public Guid OwnerId { get; set; }

    public User Owner { get; set; } = null!;

    public required string Name { get; set; }

    /// <summary>Coordinate WGS84 (SRID 4326): X = longitudine, Y = latitudine.</summary>
    public required Point Location { get; set; }

    public string? Address { get; set; }

    public PlaceCategory Category { get; set; } = PlaceCategory.Other;

    /// <summary>Riferimento all'elemento OpenStreetMap di origine, es. "node/123456".</summary>
    public string? OsmRef { get; set; }

    /// <summary>Orari nel formato OSM opening_hours, es. "Mo-Fr 09:00-18:00".</summary>
    public string? OpeningHours { get; set; }

    public string? Website { get; set; }

    public string? Phone { get; set; }

    public string? Notes { get; set; }

    /// <summary>Durata tipica della visita, usata come default quando il luogo diventa una tappa.</summary>
    public int? DefaultVisitMinutes { get; set; }

    public DateTimeOffset CreatedAt { get; set; }

    public DateTimeOffset UpdatedAt { get; set; }

    public List<Tag> Tags { get; set; } = [];

    public List<Collection> Collections { get; set; } = [];
}

public class Tag
{
    public Guid Id { get; set; } = Guid.CreateVersion7();

    public Guid OwnerId { get; set; }

    /// <summary>Nome normalizzato (trim + minuscolo), univoco per utente.</summary>
    public required string Name { get; set; }

    public List<Place> Places { get; set; } = [];
}

public class Collection
{
    public Guid Id { get; set; } = Guid.CreateVersion7();

    public Guid OwnerId { get; set; }

    public required string Name { get; set; }

    public string? Description { get; set; }

    /// <summary>Colore esadecimale #RRGGBB usato per i marker sulla mappa.</summary>
    public string Color { get; set; } = "#2F7F8A";

    public DateTimeOffset CreatedAt { get; set; }

    public List<Place> Places { get; set; } = [];
}
