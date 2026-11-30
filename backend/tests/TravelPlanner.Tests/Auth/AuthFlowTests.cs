using System.Net;
using System.Net.Http.Json;
using TravelPlanner.Api.Endpoints;
using TravelPlanner.Application.Auth;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Auth;

public class AuthFlowTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private readonly HttpClient _client = factory.CreateClient();

    [Fact]
    public async Task Login_RegisteredUser_ReturnsProfile()
    {
        var email = await factory.RegisterUserAsync();

        var auth = await factory.LoginAsync(_client, email.ToUpperInvariant());

        Assert.False(string.IsNullOrEmpty(auth.AccessToken));
        Assert.False(string.IsNullOrEmpty(auth.RefreshToken));
        var me = await factory.CreateAuthenticatedClient(auth.AccessToken).GetFromJsonAsync<UserDto>("/api/me");
        Assert.Equal(email, me!.Email);
        Assert.Equal(email.Split('@')[0], me.DisplayName);
        Assert.Equal("it", me.Locale);
    }

    [Fact]
    public async Task RequestOtp_InvalidEmail_Returns400()
    {
        var response = await _client.PostAsJsonAsync("/api/auth/otp/request", new { email = "non-una-email" });

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        Assert.DoesNotContain(factory.Emails.Sent, m => m.To == "non-una-email");
    }

    [Fact]
    public async Task RequestOtp_WithinCooldown_Returns429()
    {
        var email = await factory.RegisterUserAsync();
        (await _client.PostAsJsonAsync("/api/auth/otp/request", new { email })).EnsureSuccessStatusCode();

        var second = await _client.PostAsJsonAsync("/api/auth/otp/request", new { email });

        Assert.Equal(HttpStatusCode.TooManyRequests, second.StatusCode);
        Assert.Single(factory.Emails.Sent, m => m.To == email);
    }

    [Fact]
    public async Task Verify_WrongCode_LocksAfterMaxAttempts()
    {
        var email = await factory.RegisterUserAsync();
        (await _client.PostAsJsonAsync("/api/auth/otp/request", new { email })).EnsureSuccessStatusCode();
        var code = factory.Emails.LastCodeFor(email);
        var wrong = code == "000000" ? "111111" : "000000";

        for (var i = 0; i < 5; i++)
        {
            var attempt = await _client.PostAsJsonAsync("/api/auth/otp/verify", new { email, code = wrong });
            Assert.Equal(HttpStatusCode.Unauthorized, attempt.StatusCode);
        }

        var correct = await _client.PostAsJsonAsync("/api/auth/otp/verify", new { email, code });
        Assert.Equal(HttpStatusCode.Unauthorized, correct.StatusCode);
    }

    [Fact]
    public async Task Verify_CodeCannotBeReused()
    {
        var email = await factory.RegisterUserAsync();
        await factory.LoginAsync(_client, email);

        var again = await _client.PostAsJsonAsync("/api/auth/otp/verify", new { email, code = factory.Emails.LastCodeFor(email) });

        Assert.Equal(HttpStatusCode.Unauthorized, again.StatusCode);
    }

    [Fact]
    public async Task Refresh_RotatesToken_AndReuseRevokesAllSessions()
    {
        var auth = await factory.LoginAsync(_client, await factory.RegisterUserAsync());

        var rotated = await _client.PostAsJsonAsync("/api/auth/refresh", new { refreshToken = auth.RefreshToken });
        rotated.EnsureSuccessStatusCode();
        var newTokens = (await rotated.Content.ReadFromJsonAsync<AuthResponse>())!;
        Assert.NotEqual(auth.RefreshToken, newTokens.RefreshToken);

        var reuse = await _client.PostAsJsonAsync("/api/auth/refresh", new { refreshToken = auth.RefreshToken });
        Assert.Equal(HttpStatusCode.Unauthorized, reuse.StatusCode);

        var afterReuse = await _client.PostAsJsonAsync("/api/auth/refresh", new { refreshToken = newTokens.RefreshToken });
        Assert.Equal(HttpStatusCode.Unauthorized, afterReuse.StatusCode);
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
        var email = await factory.RegisterUserAsync();
        (await _client.PostAsJsonAsync("/api/auth/otp/request", new { email })).EnsureSuccessStatusCode();

        var verify = await _client.PostAsJsonAsync("/api/auth/otp/verify",
            new { email, code = factory.Emails.LastCodeFor(email), useCookie = true });
        verify.EnsureSuccessStatusCode();

        var body = (await verify.Content.ReadFromJsonAsync<AuthResponse>())!;
        Assert.Null(body.RefreshToken);
        var setCookie = Assert.Single(verify.Headers.GetValues("Set-Cookie"));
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
