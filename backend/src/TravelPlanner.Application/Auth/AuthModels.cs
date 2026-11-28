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
