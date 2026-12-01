namespace TravelPlanner.Application.Auth;

public record UserDto(Guid Id, string Email, string DisplayName, string Locale, string Role);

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
}

public record AuthResult(AuthTokens? Tokens, AuthError? Error)
{
    public static AuthResult Success(AuthTokens tokens) => new(tokens, null);

    public static AuthResult Failure(AuthError error) => new(null, error);
}
