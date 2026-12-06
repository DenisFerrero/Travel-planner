namespace TravelPlanner.Domain.Users;

public enum UserRole
{
    User,
    Admin,
}

/// <summary>
/// Persona che è entrata almeno una volta con Authelia. Chi può entrare lo decidono i gruppi in lldap; <see cref="IsActive"/> permette all'amministratore di bloccare subito qualcuno.
/// </summary>
public class User
{
    public Guid Id { get; set; } = Guid.CreateVersion7();

    /// <summary>Email normalizzata (trim + minuscolo), univoca.</summary>
    public required string Email { get; set; }

    public required string DisplayName { get; set; }

    public string Locale { get; set; } = "it";

    public UserRole Role { get; set; } = UserRole.User;

    public bool IsActive { get; set; } = true;

    /// <summary>Identificativo dell'utente in Authelia (claim "sub"); nullo per gli account mai entrati con Authelia.</summary>
    public string? ExternalSubject { get; set; }

    /// <summary>
    /// Nome utente in lldap (claim "preferred_username"), che non cambia: se Authelia perde i suoi identificativi
    /// (database perso o rifatto) l'account si ricollega con questo.
    /// </summary>
    public string? ExternalUsername { get; set; }

    /// <summary>Ultimo accesso con Authelia, cioè l'ultima volta che gruppi ed email sono stati verificati.</summary>
    public DateTimeOffset? IdentityCheckedAt { get; set; }

    /// <summary>
    /// Calendario in abbonamento: la chiave del link è una firma di id e versione, così non si salva nessun segreto.
    /// Rigenerare o ritirare il link aumenta la versione e il link di prima smette di funzionare.
    /// </summary>
    public int CalendarFeedVersion { get; set; }

    public bool CalendarFeedEnabled { get; set; }

    /// <summary>
    /// Casa: da dove si parte per il primo spostamento di un viaggio e dove si torna. La posizione la vedono solo la
    /// persona e il server; agli altri partecipanti si mostra solo "parte da casa".
    /// </summary>
    public UserHome? Home { get; set; }

    public DateTimeOffset CreatedAt { get; set; }

    public DateTimeOffset? LastLoginAt { get; set; }

    /// <summary>
    /// Account eliminato: la riga resta solo perché spese, documenti e liste dei viaggi condivisi la citano, senza
    /// email, nome né collegamento ad Authelia ("Account eliminato" nell'app). Un nuovo accesso crea un account vuoto.
    /// </summary>
    public DateTimeOffset? DeletedAt { get; set; }

    /// <summary>Nome salvato al posto di quello vero; l'app mostra il suo testo tradotto.</summary>
    public const string DeletedName = "Account eliminato";
}

public enum TravelDocumentKind
{
    IdCard,
    Passport,
    Visa,

    /// <summary>Autorizzazione al viaggio (ESTA, eTA, ETIAS...).</summary>
    TravelAuthorization,
    DrivingLicence,
}

/// <summary>
/// Documento per viaggiare di una persona: tipo, paese che lo rilascia (ISO 3166-1 alpha-2) e scadenza, mai numeri. Lo
/// vede solo lei, per gli avvisi di scadenza e del passaporto nei suoi viaggi.
/// </summary>
public class TravelDocument
{
    public Guid Id { get; set; } = Guid.CreateVersion7();

    public Guid UserId { get; set; }

    public TravelDocumentKind Kind { get; set; }

    public string Country { get; set; } = "";

    public DateOnly ExpiresOn { get; set; }
}

/// <summary>Casa di una persona: nome, posizione (WGS84), indirizzo e fuso IANA ricavato dalla posizione.</summary>
public record UserHome(string Name, double Latitude, double Longitude, string? Address, string TimeZone);
