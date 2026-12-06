using NetTopologySuite.Geometries;

namespace TravelPlanner.Domain.Trips;

/// <summary>
/// Tipo di una tratta di uno spostamento. Tre famiglie (<see cref="JourneyLegFamily"/>): con biglietto (orari fissi),
/// libere (durata calcolata o scritta a mano) e soste (una durata in un posto).
/// </summary>
public enum JourneyLegKind
{
    Flight,
    Train,
    Bus,
    Ferry,
    Walk,
    Car,
    Taxi,
    Transit,
    Bike,

    /// <summary>Qualcuno ci accompagna in auto.</summary>
    Lift,
    ParkingDrop,
    ParkingPickup,
    RentalPickup,
    RentalReturn,
    Security,
    BaggageClaim,
    Other,
}

public enum JourneyLegFamily
{
    /// <summary>Volo, treno, bus, traghetto: partenza e arrivo del biglietto, le àncore del calcolo.</summary>
    Ticketed,

    /// <summary>A piedi, in auto, in taxi, con i mezzi, in bici o accompagnati: si calcola la durata.</summary>
    Free,

    /// <summary>Parcheggio, noleggio, controlli, ritiro bagagli…: una durata in un posto.</summary>
    Stop,
}

public static class JourneyLegKinds
{
    public static JourneyLegFamily Family(this JourneyLegKind kind) => kind switch
    {
        JourneyLegKind.Flight or JourneyLegKind.Train or JourneyLegKind.Bus or JourneyLegKind.Ferry => JourneyLegFamily.Ticketed,
        JourneyLegKind.Walk or JourneyLegKind.Car or JourneyLegKind.Taxi or JourneyLegKind.Transit or JourneyLegKind.Bike or JourneyLegKind.Lift => JourneyLegFamily.Free,
        _ => JourneyLegFamily.Stop,
    };

    /// <summary>Mezzo con cui si calcola il percorso di una tratta libera.</summary>
    public static TravelMode RoutingMode(this JourneyLegKind kind) => kind switch
    {
        JourneyLegKind.Walk => TravelMode.Walk,
        JourneyLegKind.Bike => TravelMode.Bike,
        JourneyLegKind.Transit => TravelMode.Transit,
        _ => TravelMode.Car,
    };

    /// <summary>
    /// Soste "in stazione" (controlli, ritiro bagagli): stanno dentro l'anticipo o l'uscita della tratta con biglietto
    /// accanto, invece di aggiungere tempo.
    /// </summary>
    public static bool IsStation(this JourneyLegKind kind) => kind is JourneyLegKind.Security or JourneyLegKind.BaggageClaim;

    /// <summary>Soste con il parcheggio, dove può esserci una navetta.</summary>
    public static bool IsParking(this JourneyLegKind kind) => kind is JourneyLegKind.ParkingDrop or JourneyLegKind.ParkingPickup;

    /// <summary>Soste con l'auto a noleggio.</summary>
    public static bool IsRental(this JourneyLegKind kind) => kind is JourneyLegKind.RentalPickup or JourneyLegKind.RentalReturn;

    /// <summary>
    /// Sosta a cui rimanda una sosta di ritorno: riprendere l'auto (al parcheggio dove la si è lasciata), riconsegnare
    /// l'auto a noleggio (dove la si è ritirata). Null per le altre.
    /// </summary>
    public static JourneyLegKind? PairedKind(this JourneyLegKind kind) => kind switch
    {
        JourneyLegKind.ParkingPickup => JourneyLegKind.ParkingDrop,
        JourneyLegKind.RentalReturn => JourneyLegKind.RentalPickup,
        _ => null,
    };

    /// <summary>Tipo della tratta nel viaggio di ritorno: si lascia l'auto → si riprende, controlli ↔ ritiro bagagli.</summary>
    public static JourneyLegKind Reversed(this JourneyLegKind kind) => kind switch
    {
        JourneyLegKind.ParkingDrop => JourneyLegKind.ParkingPickup,
        JourneyLegKind.ParkingPickup => JourneyLegKind.ParkingDrop,
        JourneyLegKind.RentalPickup => JourneyLegKind.RentalReturn,
        JourneyLegKind.RentalReturn => JourneyLegKind.RentalPickup,
        JourneyLegKind.Security => JourneyLegKind.BaggageClaim,
        JourneyLegKind.BaggageClaim => JourneyLegKind.Security,
        _ => kind,
    };

    /// <summary>Durata stimata di una tratta con biglietto ancora senza orari, dalla distanza in linea d'aria.</summary>
    public static int EstimatedTicketMinutes(this JourneyLegKind kind, double kilometers) => Math.Max(15, (int)Math.Round(kind switch
    {
        JourneyLegKind.Flight => 40 + kilometers / 750 * 60,
        JourneyLegKind.Train => kilometers / 100 * 60,
        JourneyLegKind.Bus => kilometers / 60 * 60,
        _ => kilometers / 30 * 60,
    }));

    /// <summary>Durata predefinita di una sosta.</summary>
    public static int DefaultStopMinutes(this JourneyLegKind kind) => kind switch
    {
        JourneyLegKind.ParkingDrop or JourneyLegKind.ParkingPickup => 10,
        JourneyLegKind.RentalPickup => 30,
        JourneyLegKind.RentalReturn => 20,
        JourneyLegKind.Security => 30,
        JourneyLegKind.BaggageClaim => 20,
        _ => 15,
    };
}

/// <summary>
/// Spostamento porta a porta: tratte in ordine (taxi, volo, navetta…), con percorsi diversi per persona fino al
/// ritrovo. Gli orari si calcolano dalle tratte con biglietto (<see cref="JourneySchedule"/>); senza biglietti si
/// parte all'ora fissata su una tratta o, se manca, quando lo permette la giornata (<see cref="Date"/>).
/// </summary>
public class Journey
{
    public const int MaxPerTrip = 60;

    public const int MaxLegs = 20;

    public Guid Id { get; set; } = Guid.CreateVersion7();

    public Guid TripId { get; set; }

    /// <summary>Titolo facoltativo; senza, si mostra "Partenza → Arrivo".</summary>
    public string? Title { get; set; }

    public string? Notes { get; set; }

    /// <summary>
    /// Giornata dello spostamento: con biglietti o una partenza fissa è la data della prima, altrimenti la sceglie chi lo
    /// crea (si parte quando finiscono le tappe prima, o all'ora d'inizio della giornata).
    /// </summary>
    public DateOnly Date { get; set; }

    /// <summary>Indicazioni per il ritrovo (es. "davanti alla farmacia del terminal 1").</summary>
    public string? MeetingNote { get; set; }

    /// <summary>Ora del ritrovo scelta a mano (locale del luogo del ritrovo); null = calcolata.</summary>
    public TimeOnly? MeetingTime { get; set; }

    /// <summary>Posizione scelta nella giornata di partenza; null = predefinita.</summary>
    public JourneyPlacement? Placement { get; set; }

    public List<JourneyLeg> Legs { get; set; } = [];
}

/// <summary>
/// Dove sta il blocco dello spostamento nella giornata: subito dopo la tappa <see cref="AfterStopId"/>, o prima di tutte
/// (null). Vale solo nella giornata <see cref="DayId"/> e se la tappa è ancora lì; altrimenti si torna alla posizione
/// predefinita (dopo l'ultima tappa nel giorno della partenza, prima della prima in quello d'arrivo).
/// </summary>
public record JourneyPlacement(Guid DayId, Guid? AfterStopId);

/// <summary>
/// Tratta di uno spostamento. Partenza e arrivo sono un luogo (nome, posizione, indirizzo, fuso) o la Casa di un
/// partecipante (<see cref="FromHomeUserId"/>), di cui si conosce la posizione solo sul server. Le date e le ore sono
/// locali del rispettivo luogo, come sul biglietto.
/// </summary>
public class JourneyLeg
{
    /// <summary>Durata massima di una tratta con biglietto: oltre non è uno spostamento ma un pezzo di viaggio.</summary>
    public const int MaxHours = 72;

    public const string HomeName = "Casa";

    public Guid Id { get; set; } = Guid.CreateVersion7();

    public Guid JourneyId { get; set; }

    public int SortOrder { get; set; }

    public JourneyLegKind Kind { get; set; }

    public required string FromName { get; set; }

    /// <summary>Coordinate WGS84 (SRID 4326); null solo per la Casa di un partecipante.</summary>
    public Point? FromLocation { get; set; }

    public string? FromAddress { get; set; }

    /// <summary>Fuso IANA del luogo di partenza (per la Casa vale quello salvato con la Casa).</summary>
    public string FromTimeZone { get; set; } = "Europe/Rome";

    public Guid? FromHomeUserId { get; set; }

    public required string ToName { get; set; }

    public Point? ToLocation { get; set; }

    public string? ToAddress { get; set; }

    public string ToTimeZone { get; set; } = "Europe/Rome";

    public Guid? ToHomeUserId { get; set; }

    /// <summary>Chi fa questa tratta; vuoto = tutti. Prima del ritrovo ognuno ha le sue.</summary>
    public List<Guid> PassengerIds { get; set; } = [];

    /// <summary>In auto: chi guida (i passeggeri sono <see cref="PassengerIds"/>).</summary>
    public Guid? DriverId { get; set; }

    /// <summary>Con biglietto: partenza; tratta libera: partenza fissa facoltativa. Ora locale del luogo di partenza.</summary>
    public DateOnly? DepartureDate { get; set; }

    public TimeOnly? DepartureTime { get; set; }

    /// <summary>Con biglietto: arrivo, ora locale del luogo d'arrivo.</summary>
    public DateOnly? ArrivalDate { get; set; }

    public TimeOnly? ArrivalTime { get; set; }

    /// <summary>Compagnia, es. "Iberia" o "Renfe"; per un parcheggio o un noleggio, il gestore.</summary>
    public string? Carrier { get; set; }

    /// <summary>Numero del volo o del treno.</summary>
    public string? Number { get; set; }

    public string? BookingCode { get; set; }

    /// <summary>Posti, carrozza, cabina…</summary>
    public string? Seats { get; set; }

    public string? Terminal { get; set; }

    public string? Notes { get; set; }

    /// <summary>Quanto prima della partenza essere sul posto; null = predefinito del viaggio.</summary>
    public int? AdvanceMinutes { get; set; }

    /// <summary>Quanto dopo l'arrivo si è liberi; null = predefinito del viaggio.</summary>
    public int? ExitMinutes { get; set; }

    /// <summary>Coincidenza minima con la tratta con biglietto precedente; null = predefinita.</summary>
    public int? MinConnectionMinutes { get; set; }

    /// <summary>Bagaglio da stiva: all'arrivo si esce più tardi.</summary>
    public bool CheckedBaggage { get; set; }

    /// <summary>Ritardo annunciato: partenza e arrivo slittano di tanto (negativo = in anticipo).</summary>
    public int DelayMinutes { get; set; }

    /// <summary>Tratta libera: durata scritta a mano (null = calcolata); sosta: durata (null = predefinita).</summary>
    public int? DurationMinutes { get; set; }

    /// <summary>Parcheggio con navetta per il terminal (o dal terminal).</summary>
    public bool Shuttle { get; set; }

    /// <summary>Minuti di navetta; null = predefiniti del viaggio.</summary>
    public int? ShuttleMinutes { get; set; }

    /// <summary>Parcheggio o noleggio: tariffa come testo (es. "12 € al giorno"), senza calcolare il costo.</summary>
    public string? Rate { get; set; }

    /// <summary>Biglietto: quante ore prima della partenza apre il check-in online (null = nessuno).</summary>
    public int? CheckInHours { get; set; }

    /// <summary>Biglietto: dove fare il check-in online.</summary>
    public string? CheckInUrl { get; set; }

    /// <summary>Biglietto: franchigia bagagli come testo (es. "1 bagaglio a mano 8 kg + 1 in stiva 23 kg").</summary>
    public string? BaggageAllowance { get; set; }

    /// <summary>
    /// Chi ha segnato la tratta come fatta in Oggi, e quando. Personale (ognuno segna i propri passi): non cambia gli
    /// orari né si copia. Si carica sempre con la tratta.
    /// </summary>
    public List<JourneyLegProgress> Progress { get; set; } = [];

    /// <summary>Parcheggio o noleggio: orari dello sportello come testo (es. "6–24, consegna chiavi alla cassa").</summary>
    public string? OpeningHours { get; set; }

    /// <summary>"Dove ho lasciato l'auto" (solo lasciando l'auto al parcheggio): piano.</summary>
    public string? ParkingLevel { get; set; }

    /// <summary>Fila o posto.</summary>
    public string? ParkingSpot { get; set; }

    /// <summary>Numero del ticket del parcheggio.</summary>
    public string? ParkingTicket { get; set; }

    /// <summary>Indicazioni per ritrovare l'auto (le foto sono allegati collegati alla tratta).</summary>
    public string? ParkingNote { get; set; }

    /// <summary>
    /// Sosta a cui rimanda questa (vedi <see cref="JourneyLegKinds.PairedKind"/>), anche in un altro spostamento dello
    /// stesso viaggio: riprendendo l'auto si vedono i dati di dove la si è lasciata.
    /// </summary>
    public Guid? PairedLegId { get; set; }

    public JourneyLegFamily Family => Kind.Family();

    public bool IsTicketed => Family == JourneyLegFamily.Ticketed;

    /// <summary>Tratta con biglietto ancora senza orari (es. il ritorno appena creato): la durata è stimata.</summary>
    public bool NeedsTimes => IsTicketed && DepartureTime is null;

    /// <summary>Partenza fissa: quella del biglietto o quella scelta per una tratta libera (ritardo compreso).</summary>
    public DateTimeOffset? FixedDeparture =>
        DepartureDate is { } date && DepartureTime is { } time && Family != JourneyLegFamily.Stop
            ? Zoned(date, time, FromTimeZone).AddMinutes(DelayMinutes)
            : null;

    /// <summary>Arrivo del biglietto (ritardo compreso).</summary>
    public DateTimeOffset? FixedArrival =>
        IsTicketed && ArrivalDate is { } date && ArrivalTime is { } time ? Zoned(date, time, ToTimeZone).AddMinutes(DelayMinutes) : null;

    /// <summary>Data e ora locali di un fuso come istante; un'ora che non esiste (cambio dell'ora legale) slitta avanti.</summary>
    public static DateTimeOffset Zoned(DateOnly date, TimeOnly time, string timeZone)
    {
        var zone = TimeZoneInfo.TryFindSystemTimeZoneById(timeZone, out var z) ? z : TimeZoneInfo.Utc;
        var local = date.ToDateTime(time, DateTimeKind.Unspecified);
        if (zone.IsInvalidTime(local))
            local = local.AddHours(1);
        return new DateTimeOffset(local, zone.GetUtcOffset(local));
    }

    /// <summary>Istante nell'ora locale di un fuso.</summary>
    public static DateTimeOffset ToZone(DateTimeOffset instant, string timeZone) =>
        TimeZoneInfo.TryFindSystemTimeZoneById(timeZone, out var zone) ? TimeZoneInfo.ConvertTime(instant, zone) : instant.ToUniversalTime();
}

/// <summary>
/// Anticipi predefiniti del viaggio (minuti), modificabili nelle impostazioni del viaggio e, tratta per tratta,
/// sulla tratta. Un volo è intercontinentale oltre <see cref="LongHaulKilometers"/> in linea d'aria.
/// </summary>
public record JourneyDefaults(
    int FlightAdvance = 120,
    int LongHaulAdvance = 180,
    int TrainAdvance = 10,
    int FerryAdvance = 45,
    int FlightExit = 30,
    int BaggageExit = 15,
    int FerryExit = 20,
    int Shuttle = 15,
    int FlightConnection = 60,
    int TrainConnection = 10)
{
    public static readonly JourneyDefaults Standard = new();

    public const double LongHaulKilometers = 3500;

    public const int MaxMinutes = 600;

    public int Advance(JourneyLegKind kind, bool longHaul) => kind switch
    {
        JourneyLegKind.Flight => longHaul ? LongHaulAdvance : FlightAdvance,
        JourneyLegKind.Ferry => FerryAdvance,
        JourneyLegKind.Train or JourneyLegKind.Bus => TrainAdvance,
        _ => 0,
    };

    public int Exit(JourneyLegKind kind, bool checkedBaggage) => kind switch
    {
        JourneyLegKind.Flight => FlightExit + (checkedBaggage ? BaggageExit : 0),
        JourneyLegKind.Ferry => FerryExit + (checkedBaggage ? BaggageExit : 0),
        JourneyLegKind.Train or JourneyLegKind.Bus => checkedBaggage ? BaggageExit : 0,
        _ => 0,
    };

    public int Connection(JourneyLegKind kind) => kind == JourneyLegKind.Flight ? FlightConnection : kind.Family() == JourneyLegFamily.Ticketed ? TrainConnection : 0;

    /// <summary>Tutti i valori tra 0 e <see cref="MaxMinutes"/>.</summary>
    public bool IsValid() => new[] { FlightAdvance, LongHaulAdvance, TrainAdvance, FerryAdvance, FlightExit, BaggageExit, FerryExit, Shuttle, FlightConnection, TrainConnection }
        .All(v => v is >= 0 and <= MaxMinutes);
}

/// <summary>Passo di uno spostamento segnato come fatto da una persona in Oggi.</summary>
public class JourneyLegProgress
{
    public Guid LegId { get; set; }

    public Guid UserId { get; set; }

    public DateTimeOffset DoneAt { get; set; }
}
