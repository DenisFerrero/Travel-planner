using NetTopologySuite.Geometries;
using TravelPlanner.Domain.Places;
using TravelPlanner.Domain.Users;

namespace TravelPlanner.Domain.Trips;

/// <summary>Ruolo di un partecipante. L'ordine conta: ogni ruolo include i permessi dei precedenti.</summary>
public enum TripRole
{
    Viewer,
    Editor,
    Owner,
}

/// <summary>Mezzo con cui si raggiunge una tappa dalla precedente.</summary>
public enum TravelMode
{
    Walk,
    Bike,
    Car,
    Transit,
}

public class Trip
{
    /// <summary>
    /// Date ammesse: larghe, ma lontane dai limiti del calendario, dove i conti sui giorni prima e dopo fallirebbero.
    /// </summary>
    public static bool AllowsDates(DateOnly start, DateOnly end) => start.Year >= 1950 && end.Year <= 2100;

    public const int MaxDays = 60;

    public Guid Id { get; set; } = Guid.CreateVersion7();

    public required string Name { get; set; }

    public string? Description { get; set; }

    public DateOnly StartDate { get; set; }

    public DateOnly EndDate { get; set; }

    /// <summary>Fuso orario IANA della destinazione, es. "Europe/Rome": gli orari delle tappe sono locali.</summary>
    public string TimeZone { get; set; } = "Europe/Rome";

    /// <summary>Valuta ISO 4217 del budget.</summary>
    public string Currency { get; set; } = "EUR";

    /// <summary>Budget previsto, deciso insieme prima di partire; null se il gruppo non l'ha fissato.</summary>
    public TripBudget? Budget { get; set; }

    /// <summary>Ultimo avviso dato sul budget: lo stesso non si ripete.</summary>
    public BudgetAlert BudgetAlert { get; set; }

    /// <summary>
    /// Numero progressivo del viaggio, assegnato dal database: breve e stabile, dà il nome alla cartella dei file e
    /// all'album delle foto ("12 - Roma in primavera").
    /// </summary>
    public int Number { get; set; }

    /// <summary>Album Immich con le foto del viaggio, creato al primo caricamento.</summary>
    public string? PhotoAlbumId { get; set; }

    /// <summary>Nome dato all'album in Immich l'ultima volta: se non è più quello giusto, l'album va rinominato.</summary>
    public string? PhotoAlbumName { get; set; }

    /// <summary>Galleria delle foto divisa per chi le ha caricate invece che per giornata.</summary>
    public bool PhotosByPerson { get; set; }

    /// <summary>
    /// Versione del viaggio, incrementata a ogni modifica di viaggio, giornate, tappe o partecipanti.
    /// È il numero progressivo del registro modifiche usato da realtime e sincronizzazione offline.
    /// </summary>
    public long Version { get; set; }

    /// <summary>
    /// Ultima versione di cui il registro modifiche è stato ripulito (dopo un anno): una modifica fatta su una
    /// versione precedente non si può più confrontare con quelle degli altri e vale come conflitto.
    /// </summary>
    public long ChangesPrunedVersion { get; set; }

    public DateTimeOffset CreatedAt { get; set; }

    public DateTimeOffset UpdatedAt { get; set; }

    public List<TripMember> Members { get; set; } = [];

    public List<TripDay> Days { get; set; } = [];

    public List<Lodging> Lodgings { get; set; } = [];

    /// <summary>Spostamenti porta a porta (voli, treni, auto, navette…), con le loro tratte.</summary>
    public List<Journey> Journeys { get; set; } = [];

    /// <summary>Anticipi degli spostamenti scelti per il viaggio; null = quelli predefiniti.</summary>
    public JourneyDefaults? JourneyDefaults { get; set; }

    public List<Expense> Expenses { get; set; } = [];

    public List<Attachment> Attachments { get; set; } = [];

    /// <summary>Voci delle liste condivise (da fare e bagagli).</summary>
    public List<ChecklistItem> Checklist { get; set; } = [];

    /// <summary>Proposte da votare.</summary>
    public List<Proposal> Proposals { get; set; } = [];

    /// <summary>Voti personali alle tappe.</summary>
    public List<StopReview> Reviews { get; set; } = [];

    /// <summary>Voci del diario delle giornate.</summary>
    public List<DiaryEntry> Diary { get; set; } = [];
}

public class TripMember
{
    public Guid TripId { get; set; }

    public Guid UserId { get; set; }

    public User User { get; set; } = null!;

    public TripRole Role { get; set; }

    public DateTimeOffset AddedAt { get; set; }

    /// <summary>
    /// Ogni quanti giorni ricordargli i conti aperti a viaggio finito (<see cref="DebtReminderIntervals"/>), 0 = mai.
    /// Scelta personale: ognuno decide per sé, viaggio per viaggio.
    /// </summary>
    public int DebtReminderDays { get; set; } = DefaultDebtReminderDays;

    /// <summary>Ultimo promemoria dei conti inviato.</summary>
    public DateTimeOffset? DebtReminderSentAt { get; set; }

    public const int DefaultDebtReminderDays = 7;

    /// <summary>Intervalli che si possono scegliere per i promemoria dei conti (0 = spenti).</summary>
    public static readonly int[] DebtReminderIntervals = [0, 3, 7, 14];
}

public class TripDay
{
    public Guid Id { get; set; } = Guid.CreateVersion7();

    public Guid TripId { get; set; }

    public DateOnly Date { get; set; }

    public string? Title { get; set; }

    public string? Notes { get; set; }

    /// <summary>Ora di partenza della giornata, da cui si calcolano gli orari delle tappe.</summary>
    public TimeOnly StartTime { get; set; } = new(9, 0);

    /// <summary>Mezzo usato per le tratte della giornata che non ne indicano uno proprio.</summary>
    public TravelMode DefaultMode { get; set; } = TravelMode.Walk;

    /// <summary>Da dove si parte la mattina (predefinito: l'alloggio della notte prima).</summary>
    public DayAnchor StartAnchor { get; set; } = DayAnchor.Auto;

    /// <summary>Dove si arriva la sera (predefinito: l'alloggio della notte).</summary>
    public DayAnchor EndAnchor { get; set; } = DayAnchor.Auto;

    /// <summary>
    /// Ritardo del gruppo durante il viaggio ("siamo in ritardo"): da <see cref="DelayFromStopId"/> in poi si arriva
    /// <see cref="DelayMinutes"/> dopo il previsto (negativo = in anticipo). Il programma non cambia.
    /// </summary>
    public int DelayMinutes { get; set; }

    public Guid? DelayFromStopId { get; set; }

    public List<Stop> Stops { get; set; } = [];

    /// <summary>Ritardo da applicare alle tappe ordinate; null se non c'è o se la tappa non è più nella giornata.</summary>
    public (int Index, int Minutes)? DelayFor(IReadOnlyList<Stop> orderedStops)
    {
        if (DelayMinutes == 0 || DelayFromStopId is not { } from)
            return null;
        for (var i = 0; i < orderedStops.Count; i++)
            if (orderedStops[i].Id == from)
                return (i, DelayMinutes);
        return null;
    }
}

/// <summary>
/// Tappa di una giornata. Può nascere da un luogo salvato (<see cref="PlaceId"/>): nome e coordinate sono copiati,
/// così il viaggio resta integro se il luogo viene modificato o eliminato.
/// </summary>
public class Stop
{
    public Guid Id { get; set; } = Guid.CreateVersion7();

    public Guid DayId { get; set; }

    public Guid? PlaceId { get; set; }

    public required string Name { get; set; }

    /// <summary>Coordinate WGS84 (SRID 4326): X = longitudine, Y = latitudine.</summary>
    public required Point Location { get; set; }

    public string? Address { get; set; }

    public PlaceCategory Category { get; set; } = PlaceCategory.Other;

    public string? OpeningHours { get; set; }

    /// <summary>Posizione nella giornata, a partire da 0.</summary>
    public int SortOrder { get; set; }

    public int DurationMinutes { get; set; } = 60;

    /// <summary>Orario di arrivo vincolato (es. visita prenotata). Se assente l'orario si calcola dalle tappe precedenti.</summary>
    public TimeOnly? FixedTime { get; set; }

    /// <summary>Mezzo per arrivare qui dalla tappa precedente; null = mezzo predefinito della giornata.</summary>
    public TravelMode? ArrivalMode { get; set; }

    /// <summary>Alternativa di percorso scelta (0 = la prima proposta: più veloce, o primo itinerario utile).</summary>
    public int RouteOption { get; set; }

    /// <summary>Punti di passaggio scelti sulla mappa per la tratta verso questa tappa (solo a piedi, bici e auto).</summary>
    public List<Waypoint> Via { get; set; } = [];

    public string? Notes { get; set; }

    /// <summary>"Ci siamo stati": la tappa è stata visitata (spunta del gruppo, la mette chi può modificare).</summary>
    public DateTimeOffset? VisitedAt { get; set; }

    public Guid? VisitedByUserId { get; set; }

    /// <summary>All'aperto, scelto a mano (la pioggia la rovina); null = dalla categoria, vedi <see cref="OutdoorByDefault"/>.</summary>
    public bool? Outdoor { get; set; }

    /// <summary>Tappa all'aperto: scelta a mano o ricavata dalla categoria.</summary>
    public bool IsOutdoor => Outdoor ?? OutdoorByDefault(Category);

    /// <summary>Parchi e panorami sono all'aperto; per il resto (es. un monumento) si sceglie sulla tappa.</summary>
    public static bool OutdoorByDefault(PlaceCategory category) => category is PlaceCategory.Park or PlaceCategory.Viewpoint;
}

/// <summary>Voce del registro modifiche di un viaggio.</summary>
public class TripChange
{
    public long Id { get; set; }

    public Guid TripId { get; set; }

    /// <summary>Versione del viaggio prodotta dalla modifica. Più voci possono condividere la stessa versione.</summary>
    public long Version { get; set; }

    /// <summary>Tipo di entità: trip, tripsettings, member, day, daysettings, stop, lodging, journey, journeyleg, expense, attachment…</summary>
    public required string Entity { get; set; }

    public Guid EntityId { get; set; }

    /// <summary>Operazione: upsert oppure delete.</summary>
    public required string Op { get; set; }

    public Guid UserId { get; set; }

    public DateTimeOffset CreatedAt { get; set; }

    /// <summary>
    /// Quando la persona ha fatto la modifica: prima di <see cref="CreatedAt"/> se era in coda senza rete. Serve a
    /// riconoscere quale di due modifiche della stessa persona è la più recente.
    /// </summary>
    public DateTimeOffset MadeAt { get; set; }

    /// <summary>Richiesta che ha fatto la modifica: ripetuta dall'app (risposta persa) non si applica una seconda volta.</summary>
    public Guid? RequestKey { get; set; }
}

/// <summary>Punto di passaggio di una tratta (WGS84).</summary>
public record Waypoint(double Latitude, double Longitude);
