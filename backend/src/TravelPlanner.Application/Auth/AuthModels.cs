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
    /// <summary>Authelia ha riconosciuto la persona, ma non è nel gruppo di Travel Planner.</summary>
    Unauthorized,

    /// <summary>La persona ha annullato su Authelia.</summary>
    Cancelled,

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
