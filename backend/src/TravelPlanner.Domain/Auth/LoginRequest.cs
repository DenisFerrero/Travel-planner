namespace TravelPlanner.Domain.Auth;

/// <summary>Dove torna l'accesso dopo Authelia: l'app web (indirizzo controllato) o l'app Android (schema dell'app).</summary>
public enum LoginTarget
{
    Web,
    Android,
}

/// <summary>
/// Accesso in corso con OpenID Connect. Nasce all'avvio (state, nonce e verificatore PKCE, a scadenza breve); al
/// ritorno da Authelia riceve l'utente e un codice monouso che l'app scambia con i propri token. Dello state e del
/// codice si conserva solo l'hash; nonce e verificatore servono in chiaro per controllare la risposta di Authelia.
/// </summary>
public class LoginRequest
{
    public Guid Id { get; set; } = Guid.CreateVersion7();

    public required string StateHash { get; set; }

    public required string Nonce { get; set; }

    public required string CodeVerifier { get; set; }

    /// <summary>
    /// Challenge dell'app che ha avviato l'accesso (SHA-256 in base64url del suo verificatore, come in PKCE): allo
    /// scambio del codice monouso l'app deve presentare il verificatore. Così il codice vale solo per chi ha avviato
    /// l'accesso: un link con il codice di un altro (login CSRF sul web) o un codice intercettato da un'altra app
    /// con lo stesso schema su Android non bastano.
    /// </summary>
    public required string AppChallenge { get; set; }

    public LoginTarget Target { get; set; }

    /// <summary>Pagina dell'app web a cui tornare (solo per <see cref="LoginTarget.Web"/>).</summary>
    public string? ReturnUrl { get; set; }

    public DateTimeOffset CreatedAt { get; set; }

    public DateTimeOffset ExpiresAt { get; set; }

    /// <summary>Utente riconosciuto al ritorno da Authelia.</summary>
    public Guid? UserId { get; set; }

    public string? ExchangeCodeHash { get; set; }

    /// <summary>Quando Authelia ha risposto (lo state non vale più) o il codice è stato scambiato.</summary>
    public DateTimeOffset? CompletedAt { get; set; }

    public DateTimeOffset? ExchangedAt { get; set; }
}
