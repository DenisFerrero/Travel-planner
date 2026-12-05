using System.Net;
using System.Net.Http.Json;
using TravelPlanner.Api.Endpoints;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Auth;

/// <summary>
/// Test che spostano in avanti l'orologio finto: istanza dell'API separata, così gli altri test
/// non ricevono access token con date nel futuro.
/// </summary>
public class LoginTimingTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private readonly HttpClient _client = factory.CreateClient();

    [Fact]
    public async Task LoginLeftOpenTooLong_Expires()
    {
        var browser = factory.CreateBrowser();
        var start = await browser.GetAsync(ApiFactory.StartUrl());
        var callback = factory.Oidc.Authorize(start.Headers.Location!.ToString(), OidcUser.New("travel-planner"));
        factory.Clock.Advance(TimeSpan.FromMinutes(11));

        var back = await browser.GetAsync(callback);

        Assert.Equal("expired", ApiFactory.QueryValue(back.Headers.Location!, "login_error"));
    }

    [Fact]
    public async Task ExchangeCode_Expires()
    {
        var code = ApiFactory.QueryValue(await factory.OidcLoginAsync(OidcUser.New("travel-planner")), "login_code");
        factory.Clock.Advance(TimeSpan.FromMinutes(3));

        var exchange = await _client.PostAsJsonAsync("/api/auth/oidc/exchange", new { code, verifier = ApiFactory.LoginVerifier });

        Assert.Equal(HttpStatusCode.Unauthorized, exchange.StatusCode);
    }

    [Fact]
    public async Task Refresh_RequiresAutheliaAgainAfterThirtyDays()
    {
        // Chi è stato tolto dal gruppo in lldap resta fuori al più tardi entro 30 giorni dall'ultimo accesso.
        var person = OidcUser.New("travel-planner");
        var auth = await factory.OidcSignInAsync(person);
        factory.Clock.Advance(TimeSpan.FromDays(29));
        var refreshed = await _client.PostAsJsonAsync("/api/auth/refresh", new { refreshToken = auth.RefreshToken });
        refreshed.EnsureSuccessStatusCode();
        var tokens = (await refreshed.Content.ReadFromJsonAsync<AuthResponse>())!;

        factory.Clock.Advance(TimeSpan.FromDays(2));
        var expired = await _client.PostAsJsonAsync("/api/auth/refresh", new { refreshToken = tokens.RefreshToken });
        Assert.Equal(HttpStatusCode.Unauthorized, expired.StatusCode);

        // Un nuovo accesso con Authelia (gruppi ricontrollati) riapre le sessioni.
        var again = await factory.OidcSignInAsync(person);
        (await _client.PostAsJsonAsync("/api/auth/refresh", new { refreshToken = again.RefreshToken })).EnsureSuccessStatusCode();

        // Tolto dal gruppo: il nuovo accesso non passa.
        Assert.Equal("unauthorized", ApiFactory.QueryValue(await factory.OidcLoginAsync(person with { Groups = [] }), "login_error"));
    }
}
