using System.Net;
using System.Net.Http.Json;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using TravelPlanner.Api.Endpoints;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Auth;
using TravelPlanner.Domain.Users;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Auth;

public class AuthFlowTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private readonly HttpClient _client = factory.CreateClient();

    [Fact]
    public async Task Refresh_RotatesToken_AndReuseRevokesOnlyThatSession()
    {
        var email = await factory.RegisterUserAsync();
        var auth = await factory.LoginAsync(_client, email);
        var otherDevice = await factory.LoginAsync(_client, email);
        var background = await BackgroundAsync(auth.AccessToken);

        var rotated = await _client.PostAsJsonAsync("/api/auth/refresh", new { refreshToken = auth.RefreshToken });
        rotated.EnsureSuccessStatusCode();
        var newTokens = (await rotated.Content.ReadFromJsonAsync<AuthResponse>())!;
        Assert.NotEqual(auth.RefreshToken, newTokens.RefreshToken);

        factory.Clock.Advance(AuthService.RotationGrace + TimeSpan.FromSeconds(1));
        var reuse = await _client.PostAsJsonAsync("/api/auth/refresh", new { refreshToken = auth.RefreshToken });
        Assert.Equal(HttpStatusCode.Unauthorized, reuse.StatusCode);

        var afterReuse = await _client.PostAsJsonAsync("/api/auth/refresh", new { refreshToken = newTokens.RefreshToken });
        Assert.Equal(HttpStatusCode.Unauthorized, afterReuse.StatusCode);
        // Con lei la sessione in background che ne dipende; l'altro dispositivo resta dentro.
        Assert.Equal(HttpStatusCode.Unauthorized, (await RefreshAsync(background.RefreshToken)).StatusCode);
        (await RefreshAsync(otherDevice.RefreshToken)).EnsureSuccessStatusCode();
    }

    private Task<HttpResponseMessage> RefreshAsync(string? token) => _client.PostAsJsonAsync("/api/auth/refresh", new { refreshToken = token });

    private async Task<AuthResponse> BackgroundAsync(string accessToken)
    {
        var response = await factory.CreateAuthenticatedClient(accessToken).PostAsJsonAsync("/api/auth/background", new { device = "android-background" });
        response.EnsureSuccessStatusCode();
        return (await response.Content.ReadFromJsonAsync<AuthResponse>())!;
    }

    [Fact]
    public async Task Logout_WithAnAlreadyRotatedToken_ClosesTheSessionAndItsBackground()
    {
        // L'app esce con il token che ha: se la risposta dell'ultimo rinnovo si è persa, è già stato ruotato.
        var email = await factory.RegisterUserAsync();
        var auth = await factory.LoginAsync(_client, email);
        var otherDevice = await factory.LoginAsync(_client, email);
        var background = await BackgroundAsync(auth.AccessToken);
        var rotated = (await (await RefreshAsync(auth.RefreshToken)).Content.ReadFromJsonAsync<AuthResponse>())!;

        (await _client.PostAsJsonAsync("/api/auth/logout", new { refreshToken = auth.RefreshToken })).EnsureSuccessStatusCode();

        Assert.Equal(HttpStatusCode.Unauthorized, (await RefreshAsync(rotated.RefreshToken)).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await RefreshAsync(background.RefreshToken)).StatusCode);
        // L'access token vale ancora per qualche minuto, ma non apre una sessione nuova.
        var again = await factory.CreateAuthenticatedClient(auth.AccessToken).PostAsJsonAsync("/api/auth/background", new { device = "android" });
        Assert.Equal(HttpStatusCode.Unauthorized, again.StatusCode);
        (await RefreshAsync(otherDevice.RefreshToken)).EnsureSuccessStatusCode();
    }

    [Fact]
    public async Task Logout_DuringRotationsAndNewBackgroundSessions_LeavesNothingOpen()
    {
        for (var round = 0; round < 8; round++)
        {
            var auth = await factory.LoginAsync(_client, await factory.RegisterUserAsync());
            var app = factory.CreateAuthenticatedClient(auth.AccessToken);
            await Task.WhenAll(
                RefreshAsync(auth.RefreshToken),
                app.PostAsJsonAsync("/api/auth/background", new { device = "android" }),
                _client.PostAsJsonAsync("/api/auth/logout", new { refreshToken = auth.RefreshToken }));

            using var scope = factory.Services.CreateScope();
            var db = scope.ServiceProvider.GetRequiredService<IAppDbContext>();
            Assert.False(await db.RefreshTokens.AnyAsync(t => t.UserId == auth.User.Id && t.RevokedAt == null));
        }
    }

    /// <summary>Uscita dal browser senza corpo (solo il cookie): deve chiudere la sessione, non sembrare una rotta sconosciuta.</summary>
    [Fact]
    public async Task Logout_WithOnlyTheCookie_ClosesTheSession()
    {
        var auth = await factory.LoginAsync(factory.CreateClient(), await factory.RegisterUserAsync());
        using var request = new HttpRequestMessage(HttpMethod.Post, "/api/auth/logout");
        request.Headers.Add("Cookie", "tp_refresh=" + Uri.EscapeDataString(auth.RefreshToken!));
        Assert.Equal(HttpStatusCode.NoContent, (await factory.CreateClient().SendAsync(request)).StatusCode);
        var refresh = await factory.CreateClient().PostAsJsonAsync("/api/auth/refresh", new { refreshToken = auth.RefreshToken, device = "test" });
        Assert.Equal(HttpStatusCode.Unauthorized, refresh.StatusCode);
    }

    [Fact]
    public async Task UnknownRoute_IsNotTheSameAsAMissingItem()
    {
        var client = await factory.CreateUserClientAsync();

        var unknown = await client.PostAsJsonAsync("/api/trips/x/y/z/dal-futuro", new { });
        Assert.Equal(HttpStatusCode.NotFound, unknown.StatusCode);
        Assert.Contains("\"unknown-route\"", await unknown.Content.ReadAsStringAsync());
        var missing = await client.GetAsync($"/api/trips/{Guid.NewGuid()}");
        Assert.Equal(HttpStatusCode.NotFound, missing.StatusCode);
        Assert.DoesNotContain("unknown-route", await missing.Content.ReadAsStringAsync());
    }

    [Fact]
    public async Task ConcurrentRefresh_WithTheSameToken_RotatesItOnce()
    {
        // Leggere e poi salvare faceva passare entrambe le richieste: due sessioni valide dallo stesso token (un token
        // rubato usato insieme a quello vero sfuggiva al controllo del riuso).
        var auth = await factory.LoginAsync(_client, await factory.RegisterUserAsync());

        var responses = await Task.WhenAll(Enumerable.Range(0, 6).Select(_ => factory.CreateClient()
            .PostAsJsonAsync("/api/auth/refresh", new { refreshToken = auth.RefreshToken })));

        var winner = Assert.Single(responses, r => r.IsSuccessStatusCode);
        // Le altre: "riprova", non 401 (che farebbe uscire l'app) e senza chiudere la sessione nuova.
        Assert.All(responses.Where(r => r != winner), r => Assert.Equal(HttpStatusCode.Conflict, r.StatusCode));
        var tokens = (await winner.Content.ReadFromJsonAsync<AuthResponse>())!;
        (await _client.PostAsJsonAsync("/api/auth/refresh", new { refreshToken = tokens.RefreshToken })).EnsureSuccessStatusCode();
        using var scope = factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<IAppDbContext>();
        Assert.Equal(3, await db.RefreshTokens.CountAsync(t => t.UserId == auth.User.Id));
    }

    [Fact]
    public async Task BackgroundSession_HasItsOwnRefreshToken()
    {
        // M27: il controllo periodico delle notifiche su Android usa una sessione sua, che ruota per conto suo.
        var auth = await factory.LoginAsync(_client, await factory.RegisterUserAsync());
        Assert.Equal(HttpStatusCode.Unauthorized, (await _client.PostAsJsonAsync("/api/auth/background", new { device = "android" })).StatusCode);

        var response = await factory.CreateAuthenticatedClient(auth.AccessToken).PostAsJsonAsync("/api/auth/background", new { device = "android-background" });
        response.EnsureSuccessStatusCode();
        var background = (await response.Content.ReadFromJsonAsync<AuthResponse>())!;
        Assert.False(string.IsNullOrEmpty(background.RefreshToken));
        Assert.NotEqual(auth.RefreshToken, background.RefreshToken);

        // Ruotano in modo indipendente: usarle entrambe non è un riuso.
        var foreground = await _client.PostAsJsonAsync("/api/auth/refresh", new { refreshToken = auth.RefreshToken });
        foreground.EnsureSuccessStatusCode();
        var rotated = await _client.PostAsJsonAsync("/api/auth/refresh", new { refreshToken = background.RefreshToken });
        rotated.EnsureSuccessStatusCode();
        var me = await factory.CreateAuthenticatedClient((await rotated.Content.ReadFromJsonAsync<AuthResponse>())!.AccessToken)
            .GetFromJsonAsync<UserDto>("/api/me");
        Assert.Equal(auth.User.Email, me!.Email);
    }

    [Fact]
    public async Task BackgroundSession_EndsWithTheLastLoginWithAuthelia()
    {
        // Senza limite, chiedere una sessione nuova con l'access token prima che scada terrebbe dentro per sempre,
        // anche chi è stato tolto dal gruppo in lldap: vale lo stesso limite della sessione dell'app.
        var auth = await factory.LoginAsync(_client, await factory.RegisterUserAsync());
        var app = factory.CreateAuthenticatedClient(auth.AccessToken);
        var now = factory.Clock.GetUtcNow();

        // Ultimo accesso 20 giorni fa: la sessione in background scade fra 10 giorni, non fra 60.
        await SetLastLoginAsync(auth.User.Id, now.AddDays(-20));
        var response = await app.PostAsJsonAsync("/api/auth/background", new { device = "android-background" });
        response.EnsureSuccessStatusCode();
        var background = (await response.Content.ReadFromJsonAsync<AuthResponse>())!;
        Assert.Equal(now.AddDays(10), background.RefreshTokenExpiresAt, TimeSpan.FromSeconds(1));

        // Oltre i 30 giorni: né una sessione nuova né il rinnovo di quella già emessa.
        await SetLastLoginAsync(auth.User.Id, now.AddDays(-30));
        Assert.Equal(HttpStatusCode.Unauthorized, (await app.PostAsJsonAsync("/api/auth/background", new { device = "android-background" })).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await _client.PostAsJsonAsync("/api/auth/refresh", new { refreshToken = background.RefreshToken })).StatusCode);

        // Account bloccato: niente sessione in background.
        await SetLastLoginAsync(auth.User.Id, now);
        await UpdateUserAsync(auth.User.Id, u => u.IsActive = false);
        Assert.Equal(HttpStatusCode.Unauthorized, (await app.PostAsJsonAsync("/api/auth/background", new { device = "android-background" })).StatusCode);
    }

    private Task SetLastLoginAsync(Guid userId, DateTimeOffset at) => UpdateUserAsync(userId, u => u.IdentityCheckedAt = at);

    private async Task UpdateUserAsync(Guid userId, Action<User> change)
    {
        using var scope = factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<IAppDbContext>();
        change(await db.Users.SingleAsync(u => u.Id == userId));
        await db.SaveChangesAsync();
    }

    [Fact]
    public async Task Logout_RevokesRefreshToken()
    {
        var auth = await factory.LoginAsync(_client, await factory.RegisterUserAsync());

        var logout = await _client.PostAsJsonAsync("/api/auth/logout", new { refreshToken = auth.RefreshToken });
        Assert.Equal(HttpStatusCode.NoContent, logout.StatusCode);

        var refresh = await _client.PostAsJsonAsync("/api/auth/refresh", new { refreshToken = auth.RefreshToken });
        Assert.Equal(HttpStatusCode.Unauthorized, refresh.StatusCode);
    }

    [Fact]
    public async Task Me_WithoutToken_Returns401()
    {
        var response = await _client.GetAsync("/api/me");

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }

    [Fact]
    public async Task UpdateProfile_ValidatesAndPersists()
    {
        var auth = await factory.LoginAsync(_client, await factory.RegisterUserAsync());
        var client = factory.CreateAuthenticatedClient(auth.AccessToken);

        var invalid = await client.PatchAsJsonAsync("/api/me", new { locale = "xx" });
        Assert.Equal(HttpStatusCode.BadRequest, invalid.StatusCode);

        var updated = await client.PatchAsJsonAsync("/api/me", new { displayName = "  Mario  ", locale = "en" });
        updated.EnsureSuccessStatusCode();
        var me = await client.GetFromJsonAsync<UserDto>("/api/me");
        Assert.Equal("Mario", me!.DisplayName);
        Assert.Equal("en", me.Locale);
    }

    [Fact]
    public async Task CookieMode_RefreshTokenOnlyInHttpOnlyCookie()
    {
        var back = await factory.OidcLoginAsync(OidcUser.New("travel-planner"));

        var exchange = await _client.PostAsJsonAsync("/api/auth/oidc/exchange",
            new { code = ApiFactory.QueryValue(back, "login_code"), verifier = ApiFactory.LoginVerifier, useCookie = true });
        exchange.EnsureSuccessStatusCode();

        var body = (await exchange.Content.ReadFromJsonAsync<AuthResponse>())!;
        Assert.Null(body.RefreshToken);
        var setCookie = Assert.Single(exchange.Headers.GetValues("Set-Cookie"));
        Assert.StartsWith($"{AuthEndpoints.RefreshCookieName}=", setCookie);
        Assert.Contains("httponly", setCookie, StringComparison.OrdinalIgnoreCase);

        var refreshRequest = new HttpRequestMessage(HttpMethod.Post, "/api/auth/refresh") { Content = JsonContent.Create(new { }) };
        refreshRequest.Headers.Add("Cookie", setCookie.Split(';')[0]);
        var refresh = await _client.SendAsync(refreshRequest);

        refresh.EnsureSuccessStatusCode();
        Assert.Null((await refresh.Content.ReadFromJsonAsync<AuthResponse>())!.RefreshToken);
        Assert.Contains(refresh.Headers.GetValues("Set-Cookie"), c => c.StartsWith($"{AuthEndpoints.RefreshCookieName}="));
    }
}
