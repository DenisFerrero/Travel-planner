using System.Security.Claims;
using TravelPlanner.Api.Auth;
using TravelPlanner.Api.Localization;
using TravelPlanner.Application.Auth;

namespace TravelPlanner.Api.Endpoints;

public record OtpRequestBody(string? Email);

/// <param name="UseCookie">Client web: il refresh token viene messo in un cookie HttpOnly invece che nel body.</param>
public record OtpVerifyBody(string? Email, string? Code, string? Device, bool UseCookie = false);

/// <param name="RefreshToken">Se assente si usa il cookie (client web).</param>
public record RefreshBody(string? RefreshToken, string? Device);

public record LogoutBody(string? RefreshToken);

public record BackgroundSessionBody(string? Device);

public record AuthResponse(
    string AccessToken,
    DateTimeOffset AccessTokenExpiresAt,
    string? RefreshToken,
    DateTimeOffset RefreshTokenExpiresAt,
    UserDto User);

public static class AuthEndpoints
{
    public const string RefreshCookieName = "tp_refresh";
    private const string RefreshCookiePath = "/api/auth";

    public static IEndpointRouteBuilder MapAuthEndpoints(this IEndpointRouteBuilder app)
    {
        var group = app.MapGroup("/api/auth")
            .WithTags("Auth")
            .RequireRateLimiting(RateLimitPolicies.Auth);

        group.MapPost("/otp/request", RequestOtp);
        group.MapPost("/otp/verify", VerifyOtp);
        group.MapPost("/refresh", Refresh);
        group.MapPost("/logout", Logout);
        group.MapPost("/background", Background).RequireAuthorization();

        return app;
    }

    private static async Task<IResult> RequestOtp(OtpRequestBody body, AuthService auth, HttpContext http, CancellationToken ct) =>
        await auth.RequestOtpAsync(body.Email, http.RequestLanguage(), ct) switch
        {
            OtpRequestResult.Sent => Results.Accepted(),
            OtpRequestResult.InvalidEmail => Results.ValidationProblem(
                new Dictionary<string, string[]> { ["email"] = ["Indirizzo email non valido."] }),
            OtpRequestResult.EmailFailed => Results.Problem(
                title: "Non è stato possibile inviare l'email con il codice. Riprova tra qualche minuto.",
                statusCode: StatusCodes.Status503ServiceUnavailable),
            _ => Results.Problem(
                title: "Troppe richieste di codice. Attendi prima di richiederne un altro.",
                statusCode: StatusCodes.Status429TooManyRequests),
        };

    private static async Task<IResult> VerifyOtp(OtpVerifyBody body, AuthService auth, HttpContext http, CancellationToken ct)
    {
        var result = await auth.VerifyOtpAsync(body.Email, body.Code, body.Device, ct);
        return ToResponse(result, http, body.UseCookie);
    }

    private static async Task<IResult> Refresh(RefreshBody? body, AuthService auth, HttpContext http, CancellationToken ct)
    {
        var fromCookie = string.IsNullOrEmpty(body?.RefreshToken);
        var token = fromCookie ? http.Request.Cookies[RefreshCookieName] : body!.RefreshToken;
        var result = await auth.RefreshAsync(token, body?.Device, ct);
        if (result.Error is not null && fromCookie)
            DeleteRefreshCookie(http);
        return ToResponse(result, http, fromCookie);
    }

    /// <summary>Refresh token separato per il lavoro in background dell'app (sempre nel body, mai in un cookie).</summary>
    private static async Task<IResult> Background(BackgroundSessionBody? body, ClaimsPrincipal user, AuthService auth, HttpContext http, CancellationToken ct) =>
        ToResponse(await auth.IssueBackgroundSessionAsync(user.GetUserId(), body?.Device, ct), http, useCookie: false);

    private static async Task<IResult> Logout(LogoutBody? body, AuthService auth, HttpContext http, CancellationToken ct)
    {
        await auth.LogoutAsync(body?.RefreshToken ?? http.Request.Cookies[RefreshCookieName], ct);
        DeleteRefreshCookie(http);
        return Results.NoContent();
    }

    private static IResult ToResponse(AuthResult result, HttpContext http, bool useCookie)
    {
        if (result.Tokens is not { } tokens)
        {
            return result.Error switch
            {
                AuthError.InvalidEmail => Results.ValidationProblem(
                    new Dictionary<string, string[]> { ["email"] = ["Indirizzo email non valido."] }),
                AuthError.InvalidOrExpiredCode => Results.Problem(
                    title: "Codice non valido o scaduto.", statusCode: StatusCodes.Status401Unauthorized),
                _ => Results.Problem(
                    title: "Sessione non valida. Effettua di nuovo l'accesso.", statusCode: StatusCodes.Status401Unauthorized),
            };
        }

        if (useCookie)
        {
            http.Response.Cookies.Append(RefreshCookieName, tokens.RefreshToken, new CookieOptions
            {
                HttpOnly = true,
                Secure = true,
                SameSite = SameSiteMode.Strict,
                Path = RefreshCookiePath,
                Expires = tokens.RefreshTokenExpiresAt,
            });
        }

        return Results.Ok(new AuthResponse(
            tokens.AccessToken,
            tokens.AccessTokenExpiresAt,
            useCookie ? null : tokens.RefreshToken,
            tokens.RefreshTokenExpiresAt,
            tokens.User));
    }

    private static void DeleteRefreshCookie(HttpContext http) =>
        http.Response.Cookies.Delete(RefreshCookieName, new CookieOptions { Path = RefreshCookiePath, Secure = true, HttpOnly = true });
}
