using TravelPlanner.Domain.Places;
using TravelPlanner.Domain.Routing;

namespace TravelPlanner.Domain.Trips;

/// <summary>
/// Copia di una tappa eliminata, per poterla recuperare entro <see cref="KeepFor"/>. Sta a parte dal registro delle
/// modifiche, che non contiene mai contenuti e dura più a lungo.
/// </summary>
public class DeletedStop
{
    public static readonly TimeSpan KeepFor = TimeSpan.FromDays(30);

    /// <summary>Identificativo della tappa: recuperata torna con lo stesso.</summary>
    public Guid StopId { get; set; }

    public Guid TripId { get; set; }

    /// <summary>Giornata in cui stava; può non esserci più.</summary>
    public Guid DayId { get; set; }

    public Guid? DeletedByUserId { get; set; }

    public DateTimeOffset DeletedAt { get; set; }

    /// <summary>Chi aveva votato la tappa: eliminando un account si trovano così le copie con un suo voto.</summary>
    public List<Guid> ReviewedBy { get; set; } = [];

    public required StopCopy Content { get; set; }
}

/// <summary>Dati della tappa, voti e collegamenti al momento dell'eliminazione.</summary>
/// <param name="PreviousStopId">Tappa che la precedeva: recuperata torna subito dopo, se c'è ancora.</param>
/// <param name="JourneyIds">Spostamenti messi subito dopo la tappa.</param>
public record StopCopy(
    string Name,
    double Latitude,
    double Longitude,
    string? Address,
    PlaceCategory Category,
    string? OpeningHours,
    Guid? PlaceId,
    int SortOrder,
    Guid? PreviousStopId,
    int DurationMinutes,
    TimeOnly? FixedTime,
    TravelMode? ArrivalMode,
    int RouteOption,
    List<Waypoint> Via,
    string? Notes,
    DateTimeOffset? VisitedAt,
    Guid? VisitedByUserId,
    bool? Outdoor,
    List<StopReviewCopy> Reviews,
    List<Guid> ExpenseIds,
    List<Guid> AttachmentIds,
    List<Guid> ProposalIds,
    List<Guid> PhotoIds,
    List<Guid> JourneyIds);

public record StopReviewCopy(Guid UserId, int Rating, string? Comment, DateTimeOffset UpdatedAt);
