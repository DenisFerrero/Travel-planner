using System.Security.Claims;
using Microsoft.Extensions.Options;
using TravelPlanner.Api.Auth;
using TravelPlanner.Application.Auth;
using TravelPlanner.Domain.Auth;

namespace TravelPlanner.Api.Endpoints;

/// <param name="Code">Codice monouso ricevuto dall'app al ritorno da Authelia ("login_code").</param>
/// <param name="Verifier">Verificatore della challenge mandata a /oidc/start dalla stessa app.</param>
/// <param name="UseCookie">Client web: il refresh token viene messo in un cookie HttpOnly invece che nel body.</param>
public record LoginExchangeBody(string? Code, string? Verifier, string? Device, bool UseCookie = false);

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

        // Accesso con Authelia: l'app apre /oidc/start nel browser, Authelia torna su /oidc/callback, che rimanda
        // all'app con un codice monouso; l'app lo scambia con i token su /oidc/exchange. Nessun token negli indirizzi.
        // Il codice è legato all'app che ha avviato l'accesso: challenge a /oidc/start, verificatore a /oidc/exchange.
        group.MapGet("/oidc/start", StartLogin);
        group.MapGet("/oidc/callback", CompleteLogin);
        group.MapPost("/oidc/exchange", ExchangeLoginCode);
        group.MapPost("/refresh", Refresh);
        group.MapPost("/logout", Logout);
        group.MapPost("/background", Background).RequireAuthorization();

        return app;
    }

    /// <param name="target">"web" (predefinito) o "android".</param>
    /// <param name="returnUrl">Pagina dell'app web a cui tornare: deve essere di un'origine ammessa.</param>
    /// <param name="challenge">
    /// SHA-256 in base64url di un verificatore casuale che l'app tiene per sé e presenta a /oidc/exchange: il codice
    /// monouso vale solo per chi ha avviato l'accesso.
    /// </param>
    private static async Task<IResult> StartLogin(string? target, string? returnUrl, string? challenge, AuthService auth, IOptions<OidcOptions> oidc,
        IConfiguration configuration, IHostEnvironment environment, CancellationToken ct)
    {
        LoginTarget app;
        switch (target?.ToLowerInvariant())
        {
            case null or "" or "web":
                app = LoginTarget.Web;
                break;
            case "android":
                app = LoginTarget.Android;
                break;
            default:
                return Results.ValidationProblem(new Dictionary<string, string[]> { ["target"] = ["Destinazione dell'accesso non valida."] });
        }

        if (app == LoginTarget.Web && !string.IsNullOrEmpty(returnUrl) && !IsAllowedReturnUrl(returnUrl, oidc.Value, configuration, environment))
            return Results.ValidationProblem(new Dictionary<string, string[]> { ["returnUrl"] = ["Indirizzo di ritorno non ammesso."] });
        if (!AuthService.IsValidAppChallenge(challenge))
            return Results.ValidationProblem(new Dictionary<string, string[]> { ["challenge"] = ["Verifica dell'app mancante o non valida."] });

        return Results.Redirect(await auth.StartLoginAsync(app, string.IsNullOrEmpty(returnUrl) ? null : returnUrl, challenge!, ct));
    }

    private static async Task<IResult> CompleteLogin(string? state, string? code, string? error, AuthService auth, CancellationToken ct)
    {
        var redirect = await auth.CompleteLoginAsync(state, code, error, ct);
        return redirect is null
            ? Results.Problem(title: "Accesso non valido o scaduto. Riprova dall'app.", statusCode: StatusCodes.Status400BadRequest)
            : Results.Redirect(redirect);
    }

    private static async Task<IResult> ExchangeLoginCode(LoginExchangeBody body, AuthService auth, HttpContext http, CancellationToken ct) =>
        ToResponse(await auth.ExchangeLoginCodeAsync(body.Code, body.Verifier, body.Device, ct), http, body.UseCookie);

    /// <summary>
    /// Ritorno solo verso l'app web: l'origine di Oidc:WebAppUrl o di Cors:AllowedOrigins (in sviluppo anche
    /// localhost). Altrimenti l'endpoint farebbe da rimbalzo verso siti qualsiasi con un codice di accesso.
    /// </summary>
    internal static bool IsAllowedReturnUrl(string returnUrl, OidcOptions oidc, IConfiguration configuration, IHostEnvironment environment)
    {
        if (!Uri.TryCreate(returnUrl, UriKind.Absolute, out var uri) || uri.Scheme is not ("https" or "http") || !string.IsNullOrEmpty(uri.UserInfo))
            return false;
        if (environment.IsDevelopment() && uri.IsLoopback)
            return true;
        var origins = (configuration.GetSection("Cors:AllowedOrigins").Get<string[]>() ?? []).ToList();
        if (!string.IsNullOrWhiteSpace(oidc.WebAppUrl))
            origins.Add(oidc.WebAppUrl);
        var origin = uri.GetLeftPart(UriPartial.Authority);
        return origins.Any(o => Uri.TryCreate(o, UriKind.Absolute, out var allowed)
            && string.Equals(allowed.GetLeftPart(UriPartial.Authority), origin, StringComparison.OrdinalIgnoreCase));
    }

    /// <summary>
    /// Richiesta partita da un'altra pagina: il cookie "Strict" arriva anche dagli altri sottodomini (altri servizi della
    /// casa), che così potrebbero chiudere o rinnovare la sessione. Il browser dice sempre da dove viene; un'origine
    /// ammessa (sviluppo, con app e API su porte diverse) va bene.
    /// </summary>
    private static bool FromAnotherSite(HttpContext http, IOptions<OidcOptions> oidc, IConfiguration configuration, IHostEnvironment environment)
    {
        var site = http.Request.Headers["Sec-Fetch-Site"].ToString();
        if (site is "" or "same-origin")
            return false;
        var origin = http.Request.Headers.Origin.ToString();
        return origin.Length == 0 || !IsAllowedReturnUrl(origin, oidc.Value, configuration, environment);
    }

    private static async Task<IResult> Refresh(RefreshBody? body, AuthService auth, HttpContext http, IOptions<OidcOptions> oidc, IConfiguration configuration,
        IHostEnvironment environment, CancellationToken ct)
    {
        var fromCookie = string.IsNullOrEmpty(body?.RefreshToken);
        if (fromCookie && FromAnotherSite(http, oidc, configuration, environment))
            return Results.StatusCode(StatusCodes.Status403Forbidden);
        var token = fromCookie ? http.Request.Cookies[RefreshCookieName] : body!.RefreshToken;
        var result = await auth.RefreshAsync(token, body?.Device, ct);
        // Con una rotazione contemporanea il cookie ha già il token nuovo: toglierlo chiuderebbe la sessione.
        if (result.Error is AuthError.InvalidRefreshToken && fromCookie)
            DeleteRefreshCookie(http);
        return ToResponse(result, http, fromCookie);
    }

    /// <summary>Refresh token separato per il lavoro in background dell'app (sempre nel body, mai in un cookie).</summary>
    private static async Task<IResult> Background(BackgroundSessionBody? body, ClaimsPrincipal user, AuthService auth, HttpContext http, CancellationToken ct) =>
        ToResponse(await auth.IssueBackgroundSessionAsync(user.GetUserId(), user.GetSessionId(), body?.Device, ct), http, useCookie: false);

    private static async Task<IResult> Logout(LogoutBody? body, AuthService auth, HttpContext http, IOptions<OidcOptions> oidc, IConfiguration configuration,
        IHostEnvironment environment, CancellationToken ct)
    {
        if (string.IsNullOrEmpty(body?.RefreshToken) && FromAnotherSite(http, oidc, configuration, environment))
            return Results.StatusCode(StatusCodes.Status403Forbidden);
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
                AuthError.InvalidLoginCode => Results.Problem(
                    title: "Accesso non valido o scaduto. Riprova.", statusCode: StatusCodes.Status401Unauthorized),
                // Non 401: l'app la tratta come un errore temporaneo e riprova, senza uscire.
                AuthError.RefreshInProgress => Results.Problem(
                    title: "Sessione appena rinnovata da un'altra richiesta. Riprova.", statusCode: StatusCodes.Status409Conflict),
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
