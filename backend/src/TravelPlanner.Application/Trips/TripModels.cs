using System.Text.Json;
using TravelPlanner.Application.Routing;
using TravelPlanner.Domain.Places;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Trips;

public record TripSummaryDto(
    Guid Id,
    string Name,
    DateOnly StartDate,
    DateOnly EndDate,
    TripRole Role,
    int MemberCount,
    int StopCount,
    long Version,
    DateTimeOffset UpdatedAt);

/// <summary>Viaggio completo con partecipanti, giornate e tappe. <see cref="Role"/> è il ruolo dell'utente corrente.</summary>
public record TripDto(
    Guid Id,
    string Name,
    string? Description,
    DateOnly StartDate,
    DateOnly EndDate,
    string TimeZone,
    string Currency,
    TripRole Role,
    long Version,
    List<TripMemberDto> Members,
    List<TripDayDto> Days);

public record TripMemberDto(Guid UserId, string Email, string DisplayName, TripRole Role);

/// <summary>Giornata. Gli orari sono "HH:mm" locali del viaggio.</summary>
public record TripDayDto(Guid Id, DateOnly Date, string? Title, string? Notes, string StartTime, TravelMode DefaultMode, List<StopDto> Stops);

/// <summary>
/// Tappa con gli orari calcolati: <see cref="ArrivalMinute"/> e <see cref="DepartureMinute"/> sono minuti dalla
/// mezzanotte della giornata (oltre 1440 = giorno dopo).
/// </summary>
public record StopDto(
    Guid Id,
    Guid DayId,
    Guid? PlaceId,
    string Name,
    double Latitude,
    double Longitude,
    string? Address,
    PlaceCategory Category,
    string? OpeningHours,
    int SortOrder,
    int DurationMinutes,
    string? FixedTime,
    string? Notes,
    int ArrivalMinute,
    int DepartureMinute,
    int WaitMinutes,
    int LateMinutes,
    LegDto? Leg,
    OpeningDto? Opening);

/// <summary>
/// Confronto tra la visita e gli orari di apertura (presente solo se gli orari sono riconosciuti).
/// <see cref="Status"/>: open, closed, beforeOpening, closesDuringVisit, afterClosing.
/// </summary>
public record OpeningDto(string Status, string? Hours, int? OpensAt, int? ClosesAt);

public record TripInput(string? Name, string? Description, DateOnly? StartDate, DateOnly? EndDate, string? TimeZone, string? Currency);

public record MemberInput(string? Email, TripRole? Role);

public record MemberRoleInput(TripRole? Role);

public record DayInput(string? Title, string? Notes, string? StartTime, TravelMode? DefaultMode = null);

/// <summary>
/// Mezzo della tratta verso la tappa (null = quello della giornata), alternativa scelta e punti di passaggio
/// (<see cref="Via"/> null = invariati, vuoto = nessuno).
/// </summary>
public record LegInput(TravelMode? Mode, int? Option, List<WaypointInput>? Via = null);

public record WaypointInput(double Latitude, double Longitude);

/// <summary>Nuova tappa da un luogo salvato (<see cref="PlaceId"/>) oppure da nome e coordinate.</summary>
public record StopCreateInput(
    Guid? PlaceId,
    string? Name,
    double? Latitude,
    double? Longitude,
    string? Address,
    PlaceCategory? Category,
    int? DurationMinutes,
    string? FixedTime,
    string? Notes,
    int? Position);

/// <summary><see cref="OpeningHours"/> nel formato OpenStreetMap (es. "Tu-Su 09:00-19:00"); vuoto = nessun orario.</summary>
public record StopUpdateInput(string? Name, int? DurationMinutes, string? FixedTime, string? Notes, string? OpeningHours = null);

/// <summary>Sposta una tappa: <see cref="DayId"/> assente = stessa giornata, <see cref="Position"/> assente = in fondo.</summary>
public record StopMoveInput(Guid? DayId, int? Position);

/// <summary>Tutte le tappe della giornata nel nuovo ordine.</summary>
public record DayOrderInput(List<Guid>? StopIds);

public record TripChangeDto(long Version, string Entity, Guid EntityId, string Op, JsonElement? Data, Guid UserId, DateTimeOffset CreatedAt);

public record TripChangesDto(long Version, List<TripChangeDto> Changes, bool HasMore);
