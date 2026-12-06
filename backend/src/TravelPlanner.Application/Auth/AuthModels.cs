namespace TravelPlanner.Application.Auth;

/// <summary>
/// Profilo dell'utente. <see cref="Home"/> e <see cref="Documents"/>: la sua Casa e i suoi documenti, che vede solo lui
/// (i documenti solo in /api/me; altrove null).
/// </summary>
public record UserDto(Guid Id, string Email, string DisplayName, string Locale, string Role, TravelPlanner.Application.Trips.HomeDto? Home = null,
    List<TravelDocumentDto>? Documents = null);

/// <summary>Documento per viaggiare: tipo, paese (ISO 3166-1 alpha-2), scadenza.</summary>
public record TravelDocumentDto(TravelPlanner.Domain.Users.TravelDocumentKind Kind, string Country, DateOnly ExpiresOn);

public record AuthTokens(
    string AccessToken,
    DateTimeOffset AccessTokenExpiresAt,
    string RefreshToken,
    DateTimeOffset RefreshTokenExpiresAt,
    UserDto User);

/// <summary>Motivo per cui l'accesso con Authelia non è andato a buon fine (parametro "login_error" per l'app).</summary>
public enum LoginError
{
    /// <summary>
    /// La persona non è nel gruppo di Travel Planner: lo dice Travel Planner leggendo i gruppi, oppure Authelia stessa
    /// con la regola di accesso del servizio ("access_denied").
    /// </summary>
    Unauthorized,

    /// <summary>Accesso iniziato da troppo tempo o già concluso.</summary>
    Expired,

    /// <summary>Account bloccato dall'amministratore in Travel Planner.</summary>
    Disabled,

    /// <summary>Authelia non risponde.</summary>
    Unavailable,

    Failed,
}

public enum AuthError
{
    InvalidLoginCode,
    InvalidRefreshToken,

    /// <summary>
    /// Lo stesso refresh token è appena stato ruotato da un'altra richiesta (es. due schede del browser aperte insieme):
    /// non è un furto né una sessione chiusa, si riprova con il token nuovo (sul web il cookie è già aggiornato).
    /// </summary>
    RefreshInProgress,
}

public record AuthResult(AuthTokens? Tokens, AuthError? Error)
{
    public static AuthResult Success(AuthTokens tokens) => new(tokens, null);

    public static AuthResult Failure(AuthError error) => new(null, error);
}
