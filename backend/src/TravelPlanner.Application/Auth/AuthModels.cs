namespace TravelPlanner.Application.Auth;

public record UserDto(Guid Id, string Email, string DisplayName, string Locale, string Role);

public record AuthTokens(
    string AccessToken,
    DateTimeOffset AccessTokenExpiresAt,
    string RefreshToken,
    DateTimeOffset RefreshTokenExpiresAt,
    UserDto User);

public enum OtpRequestResult
{
    Sent,
    InvalidEmail,
    Throttled,

    /// <summary>Il server di posta non ha accettato l'email: il codice non vale e si può richiederne subito un altro.</summary>
    EmailFailed,
}

public enum AuthError
{
    InvalidEmail,
    InvalidOrExpiredCode,
    InvalidRefreshToken,
}

public record AuthResult(AuthTokens? Tokens, AuthError? Error)
{
    public static AuthResult Success(AuthTokens tokens) => new(tokens, null);

    public static AuthResult Failure(AuthError error) => new(null, error);
}
