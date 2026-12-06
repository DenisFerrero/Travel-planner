using System.Net;
using System.Net.Http.Json;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.WebUtilities;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using TravelPlanner.Api.Endpoints;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Auth;
using TravelPlanner.Domain.Users;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Auth;

/// <summary>Accesso con Authelia (finto): flusso completo, controlli su state, nonce, PKCE, gruppi e codice monouso.</summary>
public class OidcLoginTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private const string Access = "travel-planner";
    private const string Admin = "travel-planner-admin";

    private static string? LoginError(Uri back) => ApiFactory.QueryValue(back, "login_error");

    private async Task<HttpResponseMessage> ExchangeAsync(string? code, string? verifier = ApiFactory.LoginVerifier) =>
        await factory.CreateClient().PostAsJsonAsync("/api/auth/oidc/exchange", new { code, verifier, device = "test" });

    [Fact]
    public async Task FirstLogin_CreatesTheAccount_WithNameAndRoleFromAuthelia()
    {
        var person = OidcUser.New(Access) with { Name = "Giulia Verdi" };

        var auth = await factory.OidcSignInAsync(person);

        Assert.Equal(person.Email, auth.User.Email);
        Assert.Equal("Giulia Verdi", auth.User.DisplayName);
        Assert.Equal(nameof(UserRole.User), auth.User.Role);
        Assert.False(string.IsNullOrEmpty(auth.RefreshToken));
        var me = await factory.CreateAuthenticatedClient(auth.AccessToken).GetFromJsonAsync<UserDto>("/api/me");
        Assert.Equal(person.Email, me!.Email);

        // Secondo accesso: stesso account, il nome scelto in Travel Planner non viene sovrascritto.
        await factory.CreateAuthenticatedClient(auth.AccessToken).PatchAsJsonAsync("/api/me", new { displayName = "Giuli" });
        var again = await factory.OidcSignInAsync(person);
        Assert.Equal(auth.User.Id, again.User.Id);
        Assert.Equal("Giuli", again.User.DisplayName);
    }

    [Fact]
    public async Task ExistingAccount_IsLinkedByEmail()
    {
        // Account delle versioni con accesso via email: nessun legame con Authelia, solo l'email.
        var email = await factory.RegisterUserAsync();
        using (var scope = factory.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<IAppDbContext>();
            await db.Users.Where(u => u.Email == email).ExecuteUpdateAsync(s => s.SetProperty(u => u.ExternalSubject, (string?)null));
        }
        var before = (await factory.LoginAsync(factory.CreateClient(), email)).User;

        var auth = await factory.OidcSignInAsync(new OidcUser("sub-" + Guid.NewGuid(), email.ToUpperInvariant(), "Altro nome", Access));

        Assert.Equal(before.Id, auth.User.Id);
        Assert.Equal(before.DisplayName, auth.User.DisplayName);
    }

    [Fact]
    public async Task AccountOfAnotherAutheliaUser_IsNotTakenByEmail()
    {
        // Chi si mette in lldap l'email di un altro (o la riceve dopo che l'altro è stato tolto) non entra nel suo account.
        var victim = OidcUser.New(Access);
        var account = await factory.OidcSignInAsync(victim);
        var intruder = new OidcUser("sub-" + Guid.NewGuid(), victim.Email, "Intruso", Access);

        Assert.Equal("failed", LoginError(await factory.OidcLoginAsync(intruder)));
        Assert.Equal(account.User.Id, (await factory.OidcSignInAsync(victim)).User.Id);

        // Nemmeno con un nome utente diverso e l'email della vittima.
        Assert.Equal("failed", LoginError(await factory.OidcLoginAsync(intruder with { Username = "intruso" })));
    }

    [Fact]
    public async Task AutheliaLosesItsIdentifiers_AccountsComeBackByUsername()
    {
        var user = OidcUser.New(Access);
        var account = await factory.OidcSignInAsync(user);

        // Database di Authelia perso o rifatto: identificativo nuovo, stesso utente di lldap. Niente da accendere.
        var again = await factory.OidcSignInAsync(user with { Subject = "sub-" + Guid.NewGuid() });
        Assert.Equal(account.User.Id, again.User.Id);
        // Anche se nel frattempo in lldap è cambiata l'email.
        var moved = await factory.OidcSignInAsync(user with { Subject = "sub-" + Guid.NewGuid(), Email = $"nuova-{Guid.NewGuid():N}@example.com" });
        Assert.Equal(account.User.Id, moved.User.Id);
    }

    [Fact]
    public async Task UnverifiedEmail_DoesNotLinkAnExistingAccount()
    {
        var email = await factory.RegisterUserAsync();
        using (var scope = factory.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<IAppDbContext>();
            await db.Users.Where(u => u.Email == email).ExecuteUpdateAsync(s => s.SetProperty(u => u.ExternalSubject, (string?)null));
        }

        var back = await factory.OidcLoginAsync(new OidcUser("sub-" + Guid.NewGuid(), email, "Altro", Access) { EmailVerified = false });

        Assert.Equal("failed", LoginError(back));
    }

    [Fact]
    public async Task EmailChangedInLldap_UpdatesTheAccount()
    {
        var person = OidcUser.New(Access);
        var first = await factory.OidcSignInAsync(person);
        var newEmail = $"nuova-{Guid.NewGuid():N}@example.com";

        var second = await factory.OidcSignInAsync(person with { Email = newEmail });

        Assert.Equal(first.User.Id, second.User.Id);
        Assert.Equal(newEmail, second.User.Email);
    }

    [Fact]
    public async Task EmailOfAnotherAccount_IsRefused()
    {
        var person = OidcUser.New(Access);
        await factory.OidcSignInAsync(person);
        var other = await factory.RegisterUserAsync();

        var back = await factory.OidcLoginAsync(person with { Email = other });

        Assert.Equal("failed", LoginError(back));
    }

    [Fact]
    public async Task AdminGroup_GivesAdminRole_AndRoleFollowsTheGroups()
    {
        var person = OidcUser.New(Admin);

        var admin = await factory.OidcSignInAsync(person);
        Assert.Equal(nameof(UserRole.Admin), admin.User.Role);
        Assert.Equal(HttpStatusCode.OK, (await factory.CreateAuthenticatedClient(admin.AccessToken).GetAsync("/api/admin/users")).StatusCode);

        var demoted = await factory.OidcSignInAsync(person with { Groups = [Access] });
        Assert.Equal(nameof(UserRole.User), demoted.User.Role);
    }

    [Fact]
    public async Task WithoutTheGroup_IsUnauthorized_AndNoAccountIsCreated()
    {
        var person = OidcUser.New("altro-gruppo");

        var back = await factory.OidcLoginAsync(person);

        Assert.Equal("unauthorized", LoginError(back));
        Assert.Null(ApiFactory.QueryValue(back, "login_code"));
        using var scope = factory.Services.CreateScope();
        Assert.False(await scope.ServiceProvider.GetRequiredService<IAppDbContext>().Users.AnyAsync(u => u.Email == person.Email));
    }

    [Fact]
    public async Task BlockedAccount_IsDisabled()
    {
        var person = OidcUser.New(Access);
        var auth = await factory.OidcSignInAsync(person);
        using (var scope = factory.Services.CreateScope())
        {
            await scope.ServiceProvider.GetRequiredService<IAppDbContext>().Users
                .Where(u => u.Id == auth.User.Id).ExecuteUpdateAsync(s => s.SetProperty(u => u.IsActive, false));
        }

        Assert.Equal("disabled", LoginError(await factory.OidcLoginAsync(person)));
    }

    [Fact]
    public async Task MissingEmail_Fails()
    {
        Assert.Equal("failed", LoginError(await factory.OidcLoginAsync(OidcUser.New(Access) with { Email = null })));
    }

    [Fact]
    public async Task GroupsOnlyInUserInfo_AreReadFromThere()
    {
        factory.Oidc.GroupsOnlyInUserInfo = true;
        try
        {
            var auth = await factory.OidcSignInAsync(OidcUser.New(Admin));
            Assert.Equal(nameof(UserRole.Admin), auth.User.Role);
        }
        finally
        {
            factory.Oidc.GroupsOnlyInUserInfo = false;
        }
    }

    [Fact]
    public async Task ExchangeCode_WorksOnlyOnce()
    {
        var code = ApiFactory.QueryValue(await factory.OidcLoginAsync(OidcUser.New(Access)), "login_code");

        (await ExchangeAsync(code)).EnsureSuccessStatusCode();

        Assert.Equal(HttpStatusCode.Unauthorized, (await ExchangeAsync(code)).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await ExchangeAsync("inventato")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await ExchangeAsync(null)).StatusCode);
    }

    [Theory]
    [InlineData("web")]
    [InlineData("android")]
    public async Task ExchangeCode_NeedsTheVerifierOfTheAppThatStartedTheLogin(string target)
    {
        // Login CSRF sul web: l'attaccante entra come sé stesso, si ferma al ritorno e manda alla vittima
        // https://<dominio>/?login_code=... Su Android: un'altra app con lo schema travelplanner:// intercetta il codice.
        // In entrambi i casi manca il verificatore che solo l'app che ha avviato l'accesso conosce.
        var code = ApiFactory.QueryValue(await factory.OidcLoginAsync(OidcUser.New(Access), target), "login_code");

        Assert.Equal(HttpStatusCode.Unauthorized, (await ExchangeAsync(code, verifier: null)).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await ExchangeAsync(code, verifier: "")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await ExchangeAsync(code, verifier: "verificatore-di-un-altro-accesso-0123456789abcdef")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await ExchangeAsync(code, verifier: ApiFactory.LoginChallenge())).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await ExchangeAsync(code, verifier: new string('a', 10_000))).StatusCode);

        // I tentativi sbagliati non bruciano il codice: l'app giusta entra ancora.
        (await ExchangeAsync(code)).EnsureSuccessStatusCode();
    }

    [Fact]
    public async Task ExchangeCode_AcceptsTheVerifierAsInPkceS256()
    {
        // Stessa challenge che calcola l'app (loginChallenge): esempio di RFC 7636.
        var browser = factory.CreateBrowser();
        var start = await browser.GetAsync("/api/auth/oidc/start?target=android&challenge=E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM");
        var back = await browser.GetAsync(factory.Oidc.Authorize(start.Headers.Location!.ToString(), OidcUser.New(Access)));
        var code = ApiFactory.QueryValue(back.Headers.Location!, "login_code");

        (await ExchangeAsync(code, "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")).EnsureSuccessStatusCode();
    }

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("corta")]
    [InlineData("challenge+con/caratteri=non-ammessi-0123456789abcdefghij")]
    public async Task Start_NeedsTheChallengeOfTheApp(string? challenge)
    {
        var url = QueryHelpers.AddQueryString("/api/auth/oidc/start", "target", "android");
        if (challenge is not null)
            url = QueryHelpers.AddQueryString(url, "challenge", challenge);

        var response = await factory.CreateBrowser().GetAsync(url);

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        var problem = await response.Content.ReadFromJsonAsync<HttpValidationProblemDetails>();
        Assert.Contains("challenge", problem!.Errors.Keys);
    }

    [Fact]
    public async Task UnknownState_IsRejected_AndStateWorksOnlyOnce()
    {
        var browser = factory.CreateBrowser();
        Assert.Equal(HttpStatusCode.BadRequest, (await browser.GetAsync("/api/auth/oidc/callback?code=x&state=inventato")).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await browser.GetAsync("/api/auth/oidc/callback?code=x")).StatusCode);

        var start = await browser.GetAsync(ApiFactory.StartUrl());
        var callback = factory.Oidc.Authorize(start.Headers.Location!.ToString(), OidcUser.New(Access));
        var first = await browser.GetAsync(callback);
        Assert.NotNull(ApiFactory.QueryValue(first.Headers.Location!, "login_code"));

        // Stesso ritorno una seconda volta (pagina ricaricata, o qualcuno che lo riusa).
        var replay = await browser.GetAsync(callback);
        Assert.Equal("expired", LoginError(replay.Headers.Location!));
    }

    [Fact]
    public async Task CodeFromAnotherLogin_FailsBecauseOfPkce()
    {
        // Un codice di Authelia rubato e iniettato in un altro accesso: il verificatore PKCE non corrisponde.
        var browser = factory.CreateBrowser();
        var victim = (await browser.GetAsync(ApiFactory.StartUrl())).Headers.Location!.ToString();
        var attacker = (await browser.GetAsync(ApiFactory.StartUrl())).Headers.Location!.ToString();
        var stolen = ApiFactory.QueryValue(new Uri(factory.Oidc.Authorize(victim, OidcUser.New(Access))), "code");
        var attackerState = ApiFactory.QueryValue(new Uri(attacker), "state");

        var back = await browser.GetAsync($"/api/auth/oidc/callback?code={stolen}&state={Uri.EscapeDataString(attackerState!)}");

        Assert.Equal("failed", LoginError(back.Headers.Location!));
    }

    [Fact]
    public async Task WrongNonceOrSignature_Fails()
    {
        factory.Oidc.TamperNonce = true;
        try
        {
            Assert.Equal("failed", LoginError(await factory.OidcLoginAsync(OidcUser.New(Access))));
        }
        finally
        {
            factory.Oidc.TamperNonce = false;
        }

        factory.Oidc.SignWithUnknownKey = true;
        try
        {
            Assert.Equal("failed", LoginError(await factory.OidcLoginAsync(OidcUser.New(Access))));
        }
        finally
        {
            factory.Oidc.SignWithUnknownKey = false;
        }
    }

    [Fact]
    public async Task DeniedByAuthelia_GoesBackToTheAppAsNotAuthorized()
    {
        // Authelia rifiuta chi non è nel gruppo del servizio prima ancora di tornare a Travel Planner.
        var browser = factory.CreateBrowser();
        var start = await browser.GetAsync(ApiFactory.StartUrl(returnUrl: ApiFactory.WebAppUrl + "/#/accedi"));

        var back = await browser.GetAsync(FakeOidcProvider.Deny(start.Headers.Location!.ToString()));

        // Il parametro va prima del frammento usato dal router dell'app web.
        Assert.Equal($"{ApiFactory.WebAppUrl}/?login_error=unauthorized#/accedi", back.Headers.Location!.ToString());
    }

    [Fact]
    public async Task Android_GoesBackToTheAppScheme()
    {
        var back = await factory.OidcLoginAsync(OidcUser.New(Access), target: "android");

        Assert.Equal("travelplanner", back.Scheme);
        Assert.NotNull(ApiFactory.QueryValue(back, "login_code"));
    }

    [Theory]
    [InlineData("https://altro-sito.example/")]
    [InlineData("javascript:alert(1)")]
    [InlineData("//altro-sito.example/")]
    public async Task ReturnUrl_MustBeTheWebApp(string returnUrl)
    {
        var response = await factory.CreateBrowser().GetAsync(ApiFactory.StartUrl(returnUrl: returnUrl));

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
    }

    [Fact]
    public async Task UnknownTarget_IsRejected() =>
        Assert.Equal(HttpStatusCode.BadRequest, (await factory.CreateBrowser().GetAsync(ApiFactory.StartUrl(target: "ios"))).StatusCode);

    [Fact]
    public async Task AutheliaDown_GoesBackToTheAppWithAnError()
    {
        // Istanza nuova dell'API: la discovery già letta resterebbe in cache.
        using var fresh = factory.WithWebHostBuilder(_ => { });
        factory.Oidc.Down = true;
        try
        {
            var start = await fresh.CreateClient(new() { AllowAutoRedirect = false }).GetAsync(ApiFactory.StartUrl(target: "android"));

            Assert.Equal(HttpStatusCode.Redirect, start.StatusCode);
            Assert.Equal("travelplanner://auth?login_error=unavailable", start.Headers.Location!.OriginalString);
        }
        finally
        {
            factory.Oidc.Down = false;
        }
    }
}
