using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Domain.Notifications;

public enum NotificationKind
{
    /// <summary>Qualcuno ha cambiato il programma (tappe, giornate, pernottamenti, dati del viaggio).</summary>
    TripChanged,

    /// <summary>Sei stato aggiunto al viaggio.</summary>
    MemberAdded,

    /// <summary>Il tuo ruolo nel viaggio è cambiato.</summary>
    RoleChanged,

    /// <summary>Non partecipi più al viaggio.</summary>
    MemberRemoved,

    /// <summary>Spesa nuova, modificata o eliminata che ti riguarda (l'hai pagata o la dividi).</summary>
    ExpenseAdded,
    ExpenseChanged,
    ExpenseDeleted,

    /// <summary>Rimborso segnato come pagato, da te o a te.</summary>
    SettlementAdded,

    /// <summary>Nuovo documento nel viaggio.</summary>
    AttachmentAdded,

    /// <summary>Il viaggio è stato eliminato.</summary>
    TripDeleted,

    /// <summary>Sei incaricato di una voce delle liste (da fare o bagagli).</summary>
    ChecklistAssigned,

    /// <summary>Le spese hanno appena superato il 90% del budget previsto (importo: il budget del gruppo).</summary>
    BudgetAlmostReached,

    /// <summary>Le spese hanno appena superato il budget previsto (importo: il budget del gruppo).</summary>
    BudgetExceeded,

    /// <summary>Nuova proposta da votare (oggetto: la domanda).</summary>
    ProposalAdded,

    /// <summary>Proposta chiusa (oggetto: la domanda; dettaglio: l'opzione scelta).</summary>
    ProposalClosed,

    /// <summary>Voci nuove nel diario: una sola notifica per autore, che le conta finché non viene letta.</summary>
    DiaryAdded,

    /// <summary>
    /// Pioggia prevista sulle tappe all'aperto di una giornata (dal server, senza autore). Oggetto: la data
    /// (yyyy-MM-dd); dettaglio: l'ora da cui piove (HH:mm); conteggio: le tappe; importo: la probabilità massima.
    /// </summary>
    RainExpected,

    /// <summary>
    /// Promemoria dei conti ancora aperti a viaggio finito (nessun autore). Importo: il saldo nella valuta del viaggio,
    /// negativo se devi dare, positivo se devi ricevere; conteggio: i rimborsi che ti riguardano; soggetto: l'altra
    /// persona se il rimborso è uno solo.
    /// </summary>
    DebtReminder,

    /// <summary>
    /// Ritardo di una tratta con biglietto, a chi la fa. Oggetto: numero o compagnia (può mancare); importo: i minuti
    /// (negativi = in anticipo, 0 = di nuovo in orario); dettaglio: l'ora d'arrivo a destinazione (HH:mm, locale);
    /// <see cref="Notification.Place"/>: la destinazione (null se è la Casa).
    /// </summary>
    JourneyDelayed,
}

/// <summary>
/// Notifica nell'app per un utente. Nomi di viaggio e autore sono copiati, così la notifica resta leggibile anche
/// se il viaggio viene eliminato. Il testo lo compone l'app dalla lingua scelta.
/// </summary>
public class Notification
{
    public const int SubjectMaxLength = 200;

    public Guid Id { get; set; } = Guid.CreateVersion7();

    public Guid UserId { get; set; }

    /// <summary>Viaggio a cui si riferisce; null se è stato eliminato.</summary>
    public Guid? TripId { get; set; }

    public required string TripName { get; set; }

    public NotificationKind Kind { get; set; }

    public Guid? ActorId { get; set; }

    public required string ActorName { get; set; }

    /// <summary>Elemento a cui si riferisce, quando serve a riconoscerlo (la tratta in ritardo).</summary>
    public Guid? EntityId { get; set; }

    /// <summary>Descrizione della spesa o nome del documento.</summary>
    public string? Subject { get; set; }

    /// <summary>Secondo testo, es. l'opzione scelta di una proposta.</summary>
    public string? Detail { get; set; }

    /// <summary>Luogo citato dalla notifica (destinazione di uno spostamento in ritardo).</summary>
    public string? Place { get; set; }

    public decimal? Amount { get; set; }

    public string? Currency { get; set; }

    /// <summary>Nuovo ruolo (aggiunta al viaggio o cambio di ruolo).</summary>
    public TripRole? Role { get; set; }

    /// <summary>
    /// Modifiche (o voci del diario) raccolte in questa notifica finché non viene letta (solo
    /// <see cref="NotificationKind.TripChanged"/> e <see cref="NotificationKind.DiaryAdded"/>).
    /// </summary>
    public int Count { get; set; } = 1;

    public DateTimeOffset CreatedAt { get; set; }

    public DateTimeOffset? ReadAt { get; set; }

    /// <summary>
    /// <see cref="CreatedAt"/> dell'ultima versione mandata come notifica push (o scartata perché l'utente non ha
    /// dispositivi, o dopo troppi tentativi): una notifica che si somma a un'altra cambia data e si manda di nuovo.
    /// </summary>
    public DateTimeOffset? PushedAt { get; set; }

    /// <summary>
    /// <see cref="CreatedAt"/> della versione a cui si riferiscono <see cref="PushAttempts"/>, <see cref="PushRetryAt"/>
    /// e <see cref="PushedTo"/>: se la notifica cresce nel frattempo, i tentativi ripartono da zero.
    /// </summary>
    public DateTimeOffset? PushAttemptAt { get; set; }

    /// <summary>Invii non riusciti per un errore temporaneo del servizio push.</summary>
    public int PushAttempts { get; set; }

    /// <summary>Prossimo tentativo dopo un errore temporaneo.</summary>
    public DateTimeOffset? PushRetryAt { get; set; }

    /// <summary>Dispositivi (<see cref="PushTarget.Id"/>) che hanno già ricevuto questa versione: non la ricevono due volte.</summary>
    public List<Guid> PushedTo { get; set; } = [];
}
