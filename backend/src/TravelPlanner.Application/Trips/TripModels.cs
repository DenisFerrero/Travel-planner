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

/// <summary>
/// Viaggio completo con partecipanti, giornate e tappe. <see cref="Role"/> è il ruolo dell'utente corrente,
/// <see cref="DebtReminderDays"/> ogni quanti giorni gli si ricordano i conti aperti a viaggio finito (0 = mai).
/// <see cref="Journeys"/>: spostamenti porta a porta con gli orari calcolati; <see cref="JourneyDefaults"/>: anticipi
/// del viaggio in uso.
/// </summary>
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
    List<TripDayDto> Days,
    List<LodgingDto> Lodgings,
    List<ExpenseDto> Expenses,
    List<AttachmentDto> Attachments,
    List<ChecklistItemDto> Checklist,
    TripBudget? Budget,
    List<ProposalDto> Proposals,
    List<JourneyDto> Journeys,
    List<StopReviewDto>? Reviews = null,
    List<DiaryEntryDto>? Diary = null,
    bool PhotosByPerson = false,
    int? DebtReminderDays = null,
    JourneyDefaults? JourneyDefaults = null,
    List<TripCountryDto>? Countries = null);

/// <summary>Voto di un partecipante a una tappa (1–5) con la frase facoltativa.</summary>
public record StopReviewDto(Guid StopId, PersonDto User, int Rating, string? Comment, DateTimeOffset UpdatedAt);

/// <summary>Voce del diario di una giornata.</summary>
public record DiaryEntryDto(Guid Id, Guid DayId, PersonDto Author, string Text, DateTimeOffset CreatedAt, DateTimeOffset UpdatedAt);

/// <summary>"Ci siamo stati": quando e chi l'ha segnato (null se non partecipa più o è stato eliminato).</summary>
public record StopVisitDto(Guid? UserId, DateTimeOffset At);

/// <summary>Voto personale: <see cref="Rating"/> da 1 a 5, <see cref="Comment"/> facoltativo.</summary>
public record StopReviewInput(int? Rating, string? Comment);

/// <summary>Voce nuova (con <see cref="DayId"/> e, da offline, l'<see cref="Id"/> scelto dall'app) o modificata.</summary>
public record DiaryEntryInput(Guid? Id, Guid? DayId, string? Text);

/// <summary>Proposta da votare. <see cref="Winner"/>: opzione scelta alla chiusura; <see cref="StopId"/>: tappa creata da lei.</summary>
public record ProposalDto(
    Guid Id,
    string Question,
    Guid? DayId,
    DateOnly? Deadline,
    bool MultipleChoice,
    PersonDto CreatedBy,
    DateTimeOffset CreatedAt,
    DateTimeOffset? ClosedAt,
    PersonDto? ClosedBy,
    Guid? Winner,
    Guid? StopId,
    List<ProposalOptionDto> Options);

/// <summary>Opzione di una proposta: un luogo se ha le coordinate. <see cref="Votes"/>: chi l'ha votata.</summary>
public record ProposalOptionDto(
    Guid Id,
    string Text,
    double? Latitude,
    double? Longitude,
    string? Address,
    PlaceCategory? Category,
    string? Note,
    PersonDto CreatedBy,
    List<PersonDto> Votes);

/// <summary>
/// Voce delle liste. <see cref="DoneBy"/>: chi ha fatto una voce del gruppo; <see cref="CheckedBy"/>: chi ha già
/// spuntato una voce "per ognuno".
/// </summary>
public record ChecklistItemDto(
    Guid Id,
    ChecklistKind Kind,
    string Text,
    string? Notes,
    PersonDto? Assignee,
    DateOnly? DueDate,
    bool PerPerson,
    int Position,
    PersonDto? DoneBy,
    DateTimeOffset? DoneAt,
    List<PersonDto> CheckedBy,
    DateTimeOffset CreatedAt);

/// <summary>Pernottamento: notti da <see cref="CheckIn"/> a <see cref="CheckOut"/> escluso.</summary>
public record LodgingDto(
    Guid Id,
    Guid? PlaceId,
    string Name,
    double Latitude,
    double Longitude,
    string? Address,
    DateOnly CheckIn,
    int Nights,
    DateOnly CheckOut,
    string? Notes);

/// <summary>
/// Punto di partenza o di arrivo effettivo della giornata. <see cref="Suggested"/> = scelto in automatico dai
/// pernottamenti. <see cref="Minute"/>: partenza oppure arrivo previsto. <see cref="Leg"/>: per l'arrivo, la tratta
/// dall'ultima tappa (la tratta verso la prima tappa sta nella tappa).
/// </summary>
/// <see cref="JourneyId"/>: il punto è il luogo d'arrivo di uno spostamento arrivato nella notte o il giorno prima.
public record DayAnchorDto(string Name, double Latitude, double Longitude, Guid? LodgingId, bool Suggested, int Minute, LegDto? Leg, Guid? JourneyId = null);

public record TripMemberDto(Guid UserId, string Email, string DisplayName, TripRole Role);

/// <summary>
/// Giornata. Gli orari sono "HH:mm" e minuti dalla mezzanotte nell'ora del luogo in cui si è quel giorno, il cui fuso
/// IANA è <see cref="TimeZone"/> (dopo un volo Roma–Lisbona è Europe/Lisbon anche se il viaggio è in Europe/Rome).
/// <see cref="Start"/> e <see cref="End"/> sono i punti effettivi,
/// <see cref="StartSetting"/> ed <see cref="EndSetting"/> le impostazioni scelte (Auto = consigliati da pernottamenti e
/// spostamenti). <see cref="Journeys"/>: spostamenti che partono o arrivano nella giornata, con la loro posizione tra
/// le tappe. Se la giornata comincia con l'arrivo di uno spostamento, gli orari partono da
/// <see cref="EarliestStartMinute"/> quando è dopo l'ora scelta.
/// </summary>
public record TripDayDto(
    Guid Id,
    DateOnly Date,
    string? Title,
    string? Notes,
    string StartTime,
    TravelMode DefaultMode,
    List<StopDto> Stops,
    DayAnchorDto? Start,
    DayAnchorDto? End,
    DayAnchor StartSetting,
    DayAnchor EndSetting,
    DayDelayDto? Delay = null,
    List<DayJourneyDto>? Journeys = null,
    int? EarliestStartMinute = null,
    string? TimeZone = null);

/// <summary>Ritardo del gruppo: dalla tappa <see cref="FromStopId"/> in poi gli orari sono spostati di <see cref="Minutes"/>.</summary>
public record DayDelayDto(Guid FromStopId, int Minutes);

/// <summary>Ritardo da indicare: tappa da cui vale e minuti rispetto al programma (0 = in orario).</summary>
public record DayDelayInput(Guid? FromStopId, int? Minutes);

/// <summary>
/// Tappa con gli orari calcolati: <see cref="ArrivalMinute"/> e <see cref="DepartureMinute"/> sono minuti dalla
/// mezzanotte della giornata (oltre 1440 = giorno dopo). <see cref="TimeZone"/>: fuso della tappa se è diverso da
/// quello della giornata (dopo uno spostamento a metà giornata verso un altro fuso).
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
    OpeningDto? Opening,
    StopVisitDto? Visit = null,
    bool Outdoor = false,
    string? TimeZone = null);

/// <summary>
/// Confronto tra la visita e gli orari di apertura (presente solo se gli orari sono riconosciuti).
/// <see cref="Status"/>: open, closed, beforeOpening, closesDuringVisit, afterClosing.
/// </summary>
public record OpeningDto(string Status, string? Hours, int? OpensAt, int? ClosesAt)
{
    public static OpeningDto From(OpeningCheck check) => new(check.Status switch
    {
        OpeningStatus.Open => "open",
        OpeningStatus.Closed => "closed",
        OpeningStatus.BeforeOpening => "beforeOpening",
        OpeningStatus.ClosesDuringVisit => "closesDuringVisit",
        _ => "afterClosing",
    }, check.Hours, check.OpensAt, check.ClosesAt);
}

/// <summary>
/// Dati generali del viaggio. <see cref="ConfirmRemovedDays"/>: chi accorcia il viaggio ha visto cosa si perde con le
/// giornate tolte (diario, note, notti dei pernottamenti e spostamenti che partirebbero dopo la fine) e cosa resta senza giornata (spese, documenti, proposte,
/// foto); senza conferma il server rifiuta.
/// </summary>
public record TripInput(string? Name, string? Description, DateOnly? StartDate, DateOnly? EndDate, string? TimeZone, string? Currency,
    bool? ConfirmRemovedDays = null, long? BaseVersion = null);

/// <summary>Link al gestore di spese esterno; null o vuoto lo toglie.</summary>

/// <summary>Galleria delle foto per persona (true) o per giornata.</summary>
public record PhotoGroupingInput(bool ByPerson);

/// <summary>Ogni quanti giorni ricordare i conti aperti a viaggio finito: 0 (mai), 3, 7 o 14.</summary>
public record DebtRemindersInput(int? Days);

/// <summary>
/// Budget previsto: <see cref="Total"/> e/o <see cref="Categories"/>, nella valuta del viaggio, a persona se
/// <see cref="PerPerson"/>. Senza totale né categorie il budget si toglie.
/// </summary>
public record BudgetInput(decimal? Total, bool? PerPerson, List<CategoryBudget>? Categories, long? BaseVersion = null);

public record MemberInput(string? Email, TripRole? Role);

public record MemberRoleInput(TripRole? Role);

/// <summary><see cref="Start"/> ed <see cref="End"/> null = invariati.</summary>
/// <see cref="BaseVersion"/>: versione del viaggio su cui l'utente ha fatto la modifica (per riconoscere i conflitti).
public record DayInput(string? Title, string? Notes, string? StartTime, TravelMode? DefaultMode = null, DayAnchorInput? Start = null, DayAnchorInput? End = null, long? BaseVersion = null);

/// <summary>
/// Punto di partenza o arrivo: Auto (consigliato dai pernottamenti), None, Lodging (<see cref="LodgingId"/>)
/// oppure Custom (nome e coordinate, o un luogo salvato con <see cref="PlaceId"/>).
/// </summary>
public record DayAnchorInput(AnchorKind? Kind, Guid? LodgingId = null, Guid? PlaceId = null, string? Name = null, double? Latitude = null, double? Longitude = null);

/// <summary>Pernottamento da un luogo salvato (<see cref="PlaceId"/>) oppure da nome e coordinate.</summary>
public record LodgingInput(
    Guid? PlaceId,
    string? Name,
    double? Latitude,
    double? Longitude,
    string? Address,
    DateOnly? CheckIn,
    int? Nights,
    string? Notes,
    long? BaseVersion = null);

/// <summary>
/// Mezzo della tratta verso la tappa (null = quello della giornata), alternativa scelta e punti di passaggio
/// (<see cref="Via"/> null = invariati, vuoto = nessuno).
/// </summary>
public record LegInput(TravelMode? Mode, int? Option, List<WaypointInput>? Via = null, long? BaseVersion = null);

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
/// <param name="Outdoor">Tappa all'aperto (per gli avvisi di pioggia); assente = invariato.</param>
public record StopUpdateInput(string? Name, int? DurationMinutes, string? FixedTime, string? Notes, string? OpeningHours = null, long? BaseVersion = null,
    bool? Outdoor = null);

/// <summary>Giornata dello stesso viaggio con cui scambiare il programma.</summary>
public record DaySwapInput(Guid? OtherDayId, long? BaseVersion = null);

/// <summary>Sposta una tappa: <see cref="DayId"/> assente = stessa giornata, <see cref="Position"/> assente = in fondo.</summary>
public record StopMoveInput(Guid? DayId, int? Position);

/// <summary>Tutte le tappe della giornata nel nuovo ordine.</summary>
public record DayOrderInput(List<Guid>? StopIds);

public record TripChangeDto(long Version, string Entity, Guid EntityId, string Op, Guid UserId, DateTimeOffset CreatedAt);

public record TripChangesDto(long Version, List<TripChangeDto> Changes, bool HasMore);
