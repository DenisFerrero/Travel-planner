using TravelPlanner.Domain.Places;

namespace TravelPlanner.Application.Places;

public record PlaceDto(
    Guid Id,
    string Name,
    double Latitude,
    double Longitude,
    string? Address,
    PlaceCategory Category,
    string? OsmRef,
    string? OpeningHours,
    string? Website,
    string? Phone,
    string? Notes,
    int? DefaultVisitMinutes,
    string[] Tags,
    Guid[] CollectionIds,
    DateTimeOffset CreatedAt,
    DateTimeOffset UpdatedAt,
    double? DistanceMeters = null);

public record PlaceInput(
    string? Name,
    double? Latitude,
    double? Longitude,
    string? Address,
    PlaceCategory? Category,
    string? OsmRef,
    string? OpeningHours,
    string? Website,
    string? Phone,
    string? Notes,
    int? DefaultVisitMinutes,
    string[]? Tags,
    Guid[]? CollectionIds);

/// <summary>Filtri per l'elenco dei luoghi. Tutti facoltativi e combinabili.</summary>
public record PlaceQuery(
    string? Search = null,
    PlaceCategory? Category = null,
    string? Tag = null,
    Guid? CollectionId = null,
    double? MinLon = null,
    double? MinLat = null,
    double? MaxLon = null,
    double? MaxLat = null,
    double? NearLat = null,
    double? NearLon = null,
    double? RadiusKm = null,
    int? Limit = null);

public record CollectionDto(Guid Id, string Name, string? Description, string Color, int PlaceCount, DateTimeOffset CreatedAt);

public record CollectionInput(string? Name, string? Description, string? Color);

public record TagDto(Guid Id, string Name, int PlaceCount);
