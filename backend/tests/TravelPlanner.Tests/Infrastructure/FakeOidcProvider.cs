using System.Buffers.Text;
using System.Collections.Concurrent;
using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Security.Cryptography;
using System.Text;
using Microsoft.AspNetCore.WebUtilities;
using Microsoft.IdentityModel.JsonWebTokens;
using Microsoft.IdentityModel.Tokens;

namespace TravelPlanner.Tests.Infrastructure;

/// <summary>Persona registrata nell'Authelia finto (come un utente di lldap con i suoi gruppi).</summary>
public record OidcUser(string Subject, string? Email, string? Name, params string[] Groups)
{
    /// <summary>Claim "email_verified" (l'Authelia di homelab-edge, con lldap, lo manda sempre vero).</summary>
    public bool EmailVerified { get; init; } = true;

    /// <summary>Nome utente in lldap (claim "preferred_username").</summary>
    public string? Username { get; init; }

    public static OidcUser New(params string[] groups)
    {
        var id = Guid.NewGuid().ToString("N");
        return new OidcUser(id, $"utente-{id}@example.com", "Utente di prova", groups) { Username = $"utente-{id}" };
    }
}

/// <summary>
/// Authelia finto in memoria per l'HttpClient "oidc" dell'API: discovery, chiavi (JWKS), endpoint del token con
/// controllo di segreto del client, redirect_uri e PKCE, userinfo. <see cref="Authorize"/> fa la parte del browser
/// sulla pagina di accesso.
/// </summary>
public class FakeOidcProvider : HttpMessageHandler
{
    public const string Issuer = "https://auth.test";
    public const string ClientId = "travel-planner";
    public const string ClientSecret = "segreto-del-client-di-prova-0123456789abcdef";

    private readonly RsaSecurityKey _key = new(RSA.Create(2048)) { KeyId = "chiave-di-prova" };
    private readonly RsaSecurityKey _otherKey = new(RSA.Create(2048)) { KeyId = "chiave-di-prova" };
    private readonly ConcurrentDictionary<string, Grant> _codes = new();
    private readonly ConcurrentDictionary<string, OidcUser> _accessTokens = new();

    /// <summary>Simula Authelia spenta: ogni richiesta risponde 503.</summary>
    public bool Down { get; set; }

    /// <summary>Gruppi solo in userinfo, non nell'id_token (Authelia senza claims_policy).</summary>
    public bool GroupsOnlyInUserInfo { get; set; }

    /// <summary>Firma l'id_token con una chiave che non è nel JWKS.</summary>
    public bool SignWithUnknownKey { get; set; }

    /// <summary>Mette nell'id_token un nonce diverso da quello della richiesta.</summary>
    public bool TamperNonce { get; set; }

    public int TokenRequests;

    private record Grant(OidcUser User, string Nonce, string Challenge, string RedirectUri);

    /// <summary>
    /// La persona entra su Authelia: dall'indirizzo di autorizzazione (quello a cui l'API rimanda il browser)
    /// restituisce l'indirizzo di ritorno all'API con code e state.
    /// </summary>
    public string Authorize(string authorizationUrl, OidcUser user)
    {
        var uri = new Uri(authorizationUrl);
        Assert.Equal($"{Issuer}/api/oidc/authorization", uri.GetLeftPart(UriPartial.Path));
        var query = QueryHelpers.ParseQuery(uri.Query);
        Assert.Equal("code", query["response_type"].ToString());
        Assert.Equal(ClientId, query["client_id"].ToString());
        Assert.Equal("S256", query["code_challenge_method"].ToString());
        Assert.Contains("groups", query["scope"].ToString().Split(' '));

        var code = Base64Url.EncodeToString(RandomNumberGenerator.GetBytes(24));
        _codes[code] = new Grant(user, query["nonce"]!, query["code_challenge"]!, query["redirect_uri"]!);
        return QueryHelpers.AddQueryString(query["redirect_uri"]!, new Dictionary<string, string?> { ["code"] = code, ["state"] = query["state"] });
    }

    /// <summary>La persona annulla o Authelia rifiuta: ritorno all'API con "error".</summary>
    public static string Deny(string authorizationUrl, string error = "access_denied")
    {
        var query = QueryHelpers.ParseQuery(new Uri(authorizationUrl).Query);
        return QueryHelpers.AddQueryString(query["redirect_uri"]!, new Dictionary<string, string?> { ["error"] = error, ["state"] = query["state"] });
    }

    protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
    {
        if (Down)
            return new HttpResponseMessage(HttpStatusCode.ServiceUnavailable);

        var path = request.RequestUri!.AbsolutePath;
        return (request.Method.Method, path) switch
        {
            ("GET", "/.well-known/openid-configuration") => Json(new
            {
                issuer = Issuer,
                authorization_endpoint = $"{Issuer}/api/oidc/authorization",
                token_endpoint = $"{Issuer}/api/oidc/token",
                userinfo_endpoint = $"{Issuer}/api/oidc/userinfo",
                jwks_uri = $"{Issuer}/jwks.json",
                id_token_signing_alg_values_supported = new[] { "RS256" },
            }),
            ("GET", "/jwks.json") => Json(new { keys = new[] { PublicJwk(_key) } }),
            ("POST", "/api/oidc/token") => await TokenAsync(request, cancellationToken),
            ("GET", "/api/oidc/userinfo") => UserInfo(request),
            _ => new HttpResponseMessage(HttpStatusCode.NotFound),
        };
    }

    private async Task<HttpResponseMessage> TokenAsync(HttpRequestMessage request, CancellationToken ct)
    {
        Interlocked.Increment(ref TokenRequests);
        var expected = Convert.ToBase64String(Encoding.UTF8.GetBytes($"{ClientId}:{ClientSecret}"));
        if (request.Headers.Authorization is not { Scheme: "Basic" } auth || auth.Parameter != expected)
            return Error(HttpStatusCode.Unauthorized, "invalid_client");

        var form = QueryHelpers.ParseQuery(await request.Content!.ReadAsStringAsync(ct));
        if (form["grant_type"] != "authorization_code" || !_codes.TryRemove(form["code"].ToString(), out var grant))
            return Error(HttpStatusCode.BadRequest, "invalid_grant");
        if (form["redirect_uri"] != grant.RedirectUri)
            return Error(HttpStatusCode.BadRequest, "invalid_grant");
        var challenge = Base64Url.EncodeToString(SHA256.HashData(Encoding.ASCII.GetBytes(form["code_verifier"].ToString())));
        if (challenge != grant.Challenge)
            return Error(HttpStatusCode.BadRequest, "invalid_grant");

        var claims = new Dictionary<string, object>
        {
            ["sub"] = grant.User.Subject,
            ["nonce"] = TamperNonce ? "nonce-sbagliato" : grant.Nonce,
            ["email_verified"] = grant.User.EmailVerified,
        };
        if (grant.User.Email is not null)
            claims["email"] = grant.User.Email;
        if (grant.User.Name is not null)
            claims["name"] = grant.User.Name;
        if (grant.User.Username is not null)
            claims["preferred_username"] = grant.User.Username;
        if (!GroupsOnlyInUserInfo)
            claims["groups"] = grant.User.Groups;

        var now = DateTime.UtcNow;
        var idToken = new JsonWebTokenHandler().CreateToken(new SecurityTokenDescriptor
        {
            Issuer = Issuer,
            Audience = ClientId,
            Claims = claims,
            IssuedAt = now,
            NotBefore = now,
            Expires = now.AddMinutes(5),
            SigningCredentials = new SigningCredentials(SignWithUnknownKey ? _otherKey : _key, SecurityAlgorithms.RsaSha256),
        });
        var accessToken = Base64Url.EncodeToString(RandomNumberGenerator.GetBytes(24));
        _accessTokens[accessToken] = grant.User;
        return Json(new { access_token = accessToken, token_type = "bearer", expires_in = 3600, id_token = idToken });
    }

    private HttpResponseMessage UserInfo(HttpRequestMessage request)
    {
        if (request.Headers.Authorization is not { Scheme: "Bearer", Parameter: { } token } || !_accessTokens.TryGetValue(token, out var user))
            return new HttpResponseMessage(HttpStatusCode.Unauthorized);
        return Json(new { sub = user.Subject, email = user.Email, email_verified = user.EmailVerified, name = user.Name, preferred_username = user.Username, groups = user.Groups });
    }

    private static object PublicJwk(RsaSecurityKey key)
    {
        var parameters = key.Rsa.ExportParameters(false);
        return new { kty = "RSA", use = "sig", alg = "RS256", kid = key.KeyId, n = Base64Url.EncodeToString(parameters.Modulus), e = Base64Url.EncodeToString(parameters.Exponent) };
    }

    private static HttpResponseMessage Json(object value) => new(HttpStatusCode.OK) { Content = JsonContent.Create(value) };

    private static HttpResponseMessage Error(HttpStatusCode status, string error) =>
        new(status) { Content = JsonContent.Create(new { error }) };
}
