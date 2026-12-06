using TravelPlanner.Application.Routing;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Trips;

/// <summary>
/// Partenza o arrivo di una tratta. La Casa di un partecipante (<see cref="HomeUserId"/>) arriva sempre senza
/// posizione né indirizzo: la conoscono solo la persona e il server.
/// </summary>
public record JourneyPointDto(string Name, double? Latitude, double? Longitude, string? Address, string TimeZone, Guid? HomeUserId = null);

/// <summary>Ora calcolata: data e ora "HH:mm" locali del luogo (fuso <see cref="TimeZone"/>) e lo stesso istante.</summary>
public record JourneyTimeDto(DateOnly Date, string Time, string TimeZone, DateTimeOffset At);

/// <summary>
/// Tratta di uno spostamento: i dati inseriti (orari del biglietto, partenza fissa, anticipi scelti) e gli orari
/// calcolati (<see cref="Departure"/>, <see cref="Arrival"/>). <see cref="Advance"/>, <see cref="Exit"/> e
/// <see cref="MinConnection"/> sono i margini effettivi (scelti o predefiniti). <see cref="Direction"/>: Fixed (orario
/// del biglietto o partenza fissa), Backward (all'indietro da una tratta fissa dopo), Forward (in avanti).
/// <see cref="Route"/>: percorso calcolato delle tratte libere (senza la linea se tocca la Casa di qualcuno).
/// Parcheggi e noleggi: tariffa e orari come testo, "dove ho lasciato l'auto" (piano, posto, ticket, note) e la sosta
/// dell'andata a cui rimanda una di ritorno (<see cref="PairedLegId"/>). <see cref="NeedsTimes"/>: biglietto ancora senza
/// orari (durata stimata).
/// </summary>
public record JourneyLegDto(
    Guid Id,
    int Position,
    JourneyLegKind Kind,
    JourneyLegFamily Family,
    JourneyPointDto From,
    JourneyPointDto To,
    List<Guid> PassengerIds,
    Guid? DriverId,
    DateOnly? DepartureDate,
    string? DepartureTime,
    DateOnly? ArrivalDate,
    string? ArrivalTime,
    string? Carrier,
    string? Number,
    string? BookingCode,
    string? Seats,
    string? Terminal,
    string? Notes,
    int? AdvanceMinutes,
    int? ExitMinutes,
    int? MinConnectionMinutes,
    bool CheckedBaggage,
    int DelayMinutes,
    int? DurationMinutes,
    bool Shuttle,
    int? ShuttleMinutes,
    JourneyTimeDto? Departure,
    JourneyTimeDto? Arrival,
    int ScheduledMinutes,
    ScheduleDirection Direction,
    int Advance,
    int Exit,
    int MinConnection,
    int LateMinutes,
    int WaitMinutes,
    int? ConnectionMinutes,
    bool ShortConnection,
    LegDto? Route,
    string? Rate = null,
    string? OpeningHours = null,
    string? ParkingLevel = null,
    string? ParkingSpot = null,
    string? ParkingTicket = null,
    string? ParkingNote = null,
    Guid? PairedLegId = null,
    bool NeedsTimes = false,
    int? CheckInHours = null,
    string? CheckInUrl = null,
    string? BaggageAllowance = null,
    Dictionary<Guid, DateTimeOffset>? DoneBy = null);

/// <summary>
/// Spostamento di una persona (<see cref="UserId"/> null = chi fa solo le tratte di tutti): da quando uscire
/// (<see cref="LeaveBy"/>) a quando si è liberi a destinazione (<see cref="Ready"/>).
/// </summary>
public record JourneyPersonDto(Guid? UserId, Guid FirstLegId, Guid LastLegId, JourneyTimeDto LeaveBy, JourneyTimeDto Departure, JourneyTimeDto Arrival,
    JourneyTimeDto Ready);

public record JourneyPlacementDto(Guid DayId, Guid? AfterStopId);

/// <summary>
/// Spostamento porta a porta con le tratte in ordine e gli orari calcolati. Per il gruppo: da <see cref="Origin"/>
/// (entro <see cref="LeaveBy"/>, partenza <see cref="Departure"/>) a <see cref="Destination"/> (arrivo
/// <see cref="Arrival"/>, liberi da <see cref="Ready"/>). <see cref="MeetingLegId"/>: prima tratta comune dopo quelle
/// personali, con l'ora del ritrovo <see cref="MeetingAt"/>. <see cref="Anchored"/>: ha biglietti o una partenza fissa
/// (altrimenti gli orari dipendono dalla giornata). Senza tratte i campi calcolati sono null.
/// </summary>
public record JourneyDto(
    Guid Id,
    string? Title,
    string? Notes,
    DateOnly Date,
    string? MeetingNote,
    string? MeetingTime,
    JourneyPlacementDto? Placement,
    List<JourneyLegDto> Legs,
    JourneyPointDto? Origin,
    JourneyPointDto? Destination,
    JourneyTimeDto? LeaveBy,
    JourneyTimeDto? Departure,
    JourneyTimeDto? Arrival,
    JourneyTimeDto? Ready,
    Guid? MeetingLegId,
    JourneyTimeDto? MeetingAt,
    List<JourneyPersonDto> People,
    bool Anchored);

/// <summary>
/// Spostamento visto da una giornata. Minuti dalla mezzanotte della giornata nell'ora locale di ciascun luogo
/// (partenza nell'ora dell'origine, arrivo in quella della destinazione; negativi = giorno prima, oltre 1440 = dopo).
/// <see cref="Position"/>: quante tappe vengono prima del blocco. <see cref="Inbound"/>: partito in una giornata
/// precedente (sta in cima); <see cref="Continues"/>: arriva in una giornata successiva (chiude la giornata).
/// <see cref="Placed"/>: posizione scelta a mano. <see cref="ApproachLeg"/>: tratta della giornata dall'ultima tappa
/// (o dalla partenza) all'origine, con l'arrivo <see cref="ApproachArrivalMinute"/>; <see cref="LateMinutes"/>: quanto
/// dopo <see cref="LeaveByMinute"/> ci si arriva.
/// </summary>
public record DayJourneyDto(
    Guid JourneyId,
    int Position,
    bool Inbound,
    bool Continues,
    bool Placed,
    int LeaveByMinute,
    int DepartureMinute,
    int ArrivalMinute,
    int ReadyMinute,
    LegDto? ApproachLeg = null,
    int? ApproachArrivalMinute = null,
    int LateMinutes = 0);

/// <summary>
/// Partenza o arrivo di una tratta: un luogo (nome e coordinate) oppure la propria Casa (<see cref="HomeUserId"/> =
/// sé stessi). Per lasciare la Casa di un altro partecipante su una tratta già salvata basta rimandare il suo id.
/// </summary>
public record JourneyPointInput(string? Name, double? Latitude, double? Longitude, string? Address = null, Guid? HomeUserId = null);

/// <summary>
/// Tratta da salvare. Orari locali "HH:mm"; i fusi si ricavano dalle coordinate. <see cref="Id"/> scelto dall'app
/// (per non creare doppioni se la richiesta si ripete); <see cref="Position"/> solo aggiungendo (null = in fondo).
/// <see cref="PassengerIds"/> vuoto = tutti. Una tratta con biglietto si può salvare senza orari (tutti e quattro
/// assenti): resta da completare. <see cref="DelayMinutes"/> assente = resta quello di prima.
/// </summary>
public record JourneyLegInput(
    Guid? Id,
    JourneyLegKind? Kind,
    JourneyPointInput? From,
    JourneyPointInput? To,
    List<Guid>? PassengerIds = null,
    Guid? DriverId = null,
    DateOnly? DepartureDate = null,
    string? DepartureTime = null,
    DateOnly? ArrivalDate = null,
    string? ArrivalTime = null,
    string? Carrier = null,
    string? Number = null,
    string? BookingCode = null,
    string? Seats = null,
    string? Terminal = null,
    string? Notes = null,
    int? AdvanceMinutes = null,
    int? ExitMinutes = null,
    int? MinConnectionMinutes = null,
    bool? CheckedBaggage = null,
    int? DelayMinutes = null,
    int? DurationMinutes = null,
    bool? Shuttle = null,
    int? ShuttleMinutes = null,
    int? Position = null,
    long? BaseVersion = null,
    string? Rate = null,
    string? OpeningHours = null,
    string? ParkingLevel = null,
    string? ParkingSpot = null,
    string? ParkingTicket = null,
    string? ParkingNote = null,
    Guid? PairedLegId = null,
    int? CheckInHours = null,
    string? CheckInUrl = null,
    string? BaggageAllowance = null);

/// <summary>
/// Spostamento da creare (con le prime tratte) o i suoi dati generali da modificare. <see cref="Date"/> serve solo
/// senza biglietti né partenze fisse; <see cref="MeetingTime"/> "HH:mm", vuoto = calcolata.
/// </summary>
public record JourneyInput(
    Guid? Id,
    string? Title = null,
    string? Notes = null,
    DateOnly? Date = null,
    string? MeetingNote = null,
    string? MeetingTime = null,
    List<JourneyLegInput>? Legs = null,
    long? BaseVersion = null);

/// <summary>Posizione del blocco: dopo la tappa <see cref="AfterStopId"/> della giornata (null = in cima); <see cref="DayId"/> null = predefinita.</summary>
public record JourneyPlacementInput(Guid? DayId, Guid? AfterStopId);

/// <summary>
/// Bozza del ritorno: id scelto dall'app, giorno (null = ultimo del viaggio) e titolo (null = "Partenza → Arrivo").
/// </summary>
/// <summary>
/// Ritorno da creare nel giorno <see cref="Date"/>. Se il ritorno ha un solo biglietto se ne possono dare già gli orari
/// (locali di ciascun luogo, partenza nel giorno del ritorno) e il numero, facoltativi.
/// </summary>
public record JourneyReverseInput(Guid? Id, DateOnly? Date = null, string? Title = null, string? DepartureTime = null, DateOnly? ArrivalDate = null,
    string? ArrivalTime = null, string? Number = null);

/// <summary>Ritardo annunciato di una tratta con biglietto, in minuti (negativo = in anticipo, 0 = in orario).</summary>
public record LegDelayInput(int? Minutes);

/// <summary>
/// Passo fatto (o non più) da chi chiama. <see cref="At"/>: quando, se segnato senza rete (non prima di due giorni fa né
/// dopo adesso); assente = adesso.
/// </summary>
public record LegProgressInput(bool? Done, DateTimeOffset? At = null);

/// <summary>Paese toccato dal viaggio (ISO 3166-1 alpha-2) con un luogo del viaggio lì, per gli avvisi sui documenti.</summary>
public record TripCountryDto(string Code, string Place);

/// <summary>Documento per viaggiare da salvare: tipo, paese che lo rilascia (ISO 3166-1 alpha-2), scadenza.</summary>
public record TravelDocumentInput(TravelPlanner.Domain.Users.TravelDocumentKind? Kind, string? Country, DateOnly? ExpiresOn);

/// <summary>Nuova posizione della tratta nello spostamento, da 0.</summary>
public record JourneyLegMoveInput(int? Position);

/// <summary>Anticipi del viaggio in minuti; un valore assente torna a quello predefinito.</summary>
public record JourneyDefaultsInput(
    int? FlightAdvance = null,
    int? LongHaulAdvance = null,
    int? TrainAdvance = null,
    int? FerryAdvance = null,
    int? FlightExit = null,
    int? BaggageExit = null,
    int? FerryExit = null,
    int? Shuttle = null,
    int? FlightConnection = null,
    int? TrainConnection = null)
{
    public JourneyDefaults ToDefaults()
    {
        var d = JourneyDefaults.Standard;
        return new JourneyDefaults(FlightAdvance ?? d.FlightAdvance, LongHaulAdvance ?? d.LongHaulAdvance, TrainAdvance ?? d.TrainAdvance,
            FerryAdvance ?? d.FerryAdvance, FlightExit ?? d.FlightExit, BaggageExit ?? d.BaggageExit, FerryExit ?? d.FerryExit, Shuttle ?? d.Shuttle,
            FlightConnection ?? d.FlightConnection, TrainConnection ?? d.TrainConnection);
    }
}

/// <summary>Casa della persona (solo a lei): nome, posizione, indirizzo e fuso.</summary>
public record HomeDto(string Name, double Latitude, double Longitude, string? Address, string TimeZone);

/// <summary>Casa da salvare: da un luogo salvato (<see cref="PlaceId"/>) oppure da nome e coordinate.</summary>
public record HomeInput(Guid? PlaceId, string? Name, double? Latitude, double? Longitude, string? Address);
