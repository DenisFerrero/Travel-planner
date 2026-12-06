using System.Net.Http.Headers;
using System.Security.Claims;
using System.Text.Json;
using Microsoft.Extensions.Options;
using Microsoft.IdentityModel.JsonWebTokens;
using Microsoft.IdentityModel.Protocols;
using Microsoft.IdentityModel.Protocols.OpenIdConnect;
using Microsoft.IdentityModel.Tokens;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Auth;

namespace TravelPlanner.Api.Auth;

/// <summary>
/// Client OpenID Connect verso Authelia: discovery e chiavi (JWKS) in cache, scambio del codice con il segreto del
/// client e il verificatore PKCE, verifica dell'id_token. Le chiamate passano dall'HttpClient "oidc" (nei test un
/// Authelia finto in memoria).
/// </summary>
public sealed class OidcClient : IOidcClient
{
    public const string HttpClientName = "oidc";

    private readonly OidcOptions _options;
    private readonly IHttpClientFactory _httpFactory;
    private readonly ConfigurationManager<OpenIdConnectConfiguration> _configuration;
    private readonly JsonWebTokenHandler _tokenHandler = new();

    public OidcClient(IHttpClientFactory httpFactory, IOptions<OidcOptions> options)
    {
        _options = options.Value;
        _httpFactory = httpFactory;
        var authority = _options.Authority.TrimEnd('/');
        _configuration = new ConfigurationManager<OpenIdConnectConfiguration>(
            authority + "/.well-known/openid-configuration",
            new OpenIdConnectConfigurationRetriever(),
            new HttpDocumentRetriever(httpFactory.CreateClient(HttpClientName))
            {
                RequireHttps = authority.StartsWith("https://", StringComparison.OrdinalIgnoreCase),
            });
    }

    public async Task<string> BuildAuthorizationUrlAsync(string state, string nonce, string codeChallenge, CancellationToken ct = default)
    {
        var config = await GetConfigurationAsync(ct);
        var query = new Dictionary<string, string>
        {
            ["response_type"] = "code",
            ["client_id"] = _options.ClientId,
            ["redirect_uri"] = _options.RedirectUri,
            ["scope"] = _options.Scopes,
            ["state"] = state,
            ["nonce"] = nonce,
            ["code_challenge"] = codeChallenge,
            ["code_challenge_method"] = "S256",
        };
        return config.AuthorizationEndpoint + "?" + string.Join("&", query.Select(p => $"{p.Key}={Uri.EscapeDataString(p.Value)}"));
    }

    public async Task<OidcIdentity> RedeemCodeAsync(string code, string codeVerifier, string nonce, CancellationToken ct = default)
    {
        var config = await GetConfigurationAsync(ct);
        var secret = _options.ResolveClientSecret() ?? throw new OidcException("Segreto del client OIDC non configurato (Oidc:ClientSecret o Oidc:ClientSecretFile).");

        using var request = new HttpRequestMessage(HttpMethod.Post, config.TokenEndpoint)
        {
            Content = new FormUrlEncodedContent(new Dictionary<string, string>
            {
                ["grant_type"] = "authorization_code",
                ["code"] = code,
                ["redirect_uri"] = _options.RedirectUri,
                ["code_verifier"] = codeVerifier,
            }),
        };
        // client_secret_basic: id e segreto codificati come form prima del Base64 (RFC 6749, 2.3.1).
        var credentials = $"{Uri.EscapeDataString(_options.ClientId)}:{Uri.EscapeDataString(secret)}";
        request.Headers.Authorization = new AuthenticationHeaderValue("Basic", Convert.ToBase64String(System.Text.Encoding.UTF8.GetBytes(credentials)));

        var http = _httpFactory.CreateClient(HttpClientName);
        JsonElement tokens;
        try
        {
            using var response = await http.SendAsync(request, ct);
            var body = await response.Content.ReadAsStringAsync(ct);
            if (!response.IsSuccessStatusCode)
                throw new OidcException($"Authelia ha rifiutato il codice ({(int)response.StatusCode}): {Truncate(body)}");
            tokens = JsonDocument.Parse(body).RootElement.Clone();
        }
        catch (Exception e) when (e is HttpRequestException or JsonException or TaskCanceledException && !ct.IsCancellationRequested)
        {
            throw new OidcException("Scambio del codice con Authelia non riuscito.", e);
        }

        if (!tokens.TryGetProperty("id_token", out var idTokenElement) || idTokenElement.GetString() is not { Length: > 0 } idToken)
            throw new OidcException("Authelia non ha restituito l'id_token.");

        var identity = await ValidateIdTokenAsync(idToken, config, ct);
        if (identity.FindFirst("nonce")?.Value != nonce)
            throw new OidcException("Nonce dell'id_token diverso da quello dell'accesso.");

        var subject = identity.FindFirst("sub")?.Value;
        if (string.IsNullOrEmpty(subject))
            throw new OidcException("id_token senza \"sub\".");

        var email = identity.FindFirst("email")?.Value;
        var username = identity.FindFirst("preferred_username")?.Value;
        var name = identity.FindFirst("name")?.Value ?? username;
        var emailVerified = identity.FindFirst("email_verified")?.Value is "true" or "True";
        var groups = identity.FindAll("groups").Select(c => c.Value).ToList();

        // Gruppi, email o nome utente mancanti nell'id_token (policy dei claim non configurata): si chiedono a userinfo.
        if ((!identity.HasClaim(c => c.Type == "groups") || email is null || username is null)
            && tokens.TryGetProperty("access_token", out var accessToken) && accessToken.GetString() is { Length: > 0 } access
            && !string.IsNullOrEmpty(config.UserInfoEndpoint))
        {
            var info = await GetUserInfoAsync(http, config.UserInfoEndpoint, access, ct);
            if (info.TryGetProperty("sub", out var infoSub) && infoSub.GetString() != subject)
                throw new OidcException("userinfo riguarda un altro utente.");
            if (groups.Count == 0 && info.TryGetProperty("groups", out var infoGroups) && infoGroups.ValueKind == JsonValueKind.Array)
                groups = infoGroups.EnumerateArray().Select(g => g.GetString()).OfType<string>().ToList();
            if (email is null && info.TryGetProperty("email", out var infoEmail))
            {
                email = infoEmail.GetString();
                emailVerified = info.TryGetProperty("email_verified", out var infoVerified) && infoVerified.ValueKind == JsonValueKind.True;
            }
            if (username is null && info.TryGetProperty("preferred_username", out var infoUsername))
                username = infoUsername.GetString();
            if (name is null && info.TryGetProperty("name", out var infoName))
                name = infoName.GetString() ?? username;
        }

        return new OidcIdentity(subject, email, emailVerified, name, groups, string.IsNullOrWhiteSpace(username) ? null : username);
    }

    private async Task<ClaimsIdentity> ValidateIdTokenAsync(string idToken, OpenIdConnectConfiguration config, CancellationToken ct)
    {
        var result = await _tokenHandler.ValidateTokenAsync(idToken, Parameters(config));
        if (!result.IsValid && result.Exception is SecurityTokenSignatureKeyNotFoundException)
        {
            // Chiavi di Authelia cambiate: si rilegge la discovery una volta.
            _configuration.RequestRefresh();
            config = await GetConfigurationAsync(ct);
            result = await _tokenHandler.ValidateTokenAsync(idToken, Parameters(config));
        }
        if (!result.IsValid)
            throw new OidcException("id_token non valido.", result.Exception);
        return result.ClaimsIdentity;
    }

    private TokenValidationParameters Parameters(OpenIdConnectConfiguration config) => new()
    {
        ValidIssuer = config.Issuer,
        ValidAudience = _options.ClientId,
        IssuerSigningKeys = config.SigningKeys,
        ValidateLifetime = true,
        ClockSkew = TimeSpan.FromMinutes(2),
    };

    private static async Task<JsonElement> GetUserInfoAsync(HttpClient http, string endpoint, string accessToken, CancellationToken ct)
    {
        using var request = new HttpRequestMessage(HttpMethod.Get, endpoint);
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", accessToken);
        request.Headers.Accept.Add(new MediaTypeWithQualityHeaderValue("application/json"));
        try
        {
            using var response = await http.SendAsync(request, ct);
            response.EnsureSuccessStatusCode();
            // Authelia può rispondere anche con un JWT firmato se configurato: qui si chiede JSON.
            return JsonDocument.Parse(await response.Content.ReadAsStringAsync(ct)).RootElement.Clone();
        }
        catch (Exception e) when (e is HttpRequestException or JsonException or TaskCanceledException && !ct.IsCancellationRequested)
        {
            throw new OidcException("Lettura di userinfo da Authelia non riuscita.", e);
        }
    }

    private async Task<OpenIdConnectConfiguration> GetConfigurationAsync(CancellationToken ct)
    {
        if (string.IsNullOrWhiteSpace(_options.Authority))
            throw new OidcException("Oidc:Authority non configurata.");
        try
        {
            return await _configuration.GetConfigurationAsync(ct);
        }
        catch (Exception e) when (e is not OperationCanceledException || !ct.IsCancellationRequested)
        {
            throw new OidcException("Discovery di Authelia non riuscita.", e);
        }
    }

    private static string Truncate(string text) => text.Length > 300 ? text[..300] : text;
}
