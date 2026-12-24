using System.Net;
using System.Net.Http.Json;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using TravelPlanner.Api;
using TravelPlanner.Application.Auth;
using TravelPlanner.Application.Users;
using TravelPlanner.Domain.Users;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Auth;

public class AdminUserTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private readonly HttpClient _client = factory.CreateClient();

    private async Task<(HttpClient Client, UserDto User)> LoginAsAdminAsync()
    {
        var admin = await factory.LoginAsync(_client, await factory.RegisterUserAsync(role: UserRole.Admin));
        return (factory.CreateAuthenticatedClient(admin.AccessToken), admin.User);
    }

    [Fact]
    public async Task Admin_ListsAccounts_WithTheLinkToLldap()
    {
        var (admin, _) = await LoginAsAdminAsync();
        var person = await factory.OidcSignInAsync(OidcUser.New("travel-planner"));

        var list = await admin.GetFromJsonAsync<AdminUserListDto>("/api/admin/users");

        Assert.Equal("https://utenti.test", list!.ManageUrl);
        Assert.Equal("travel-planner", list.AccessGroup);
        Assert.Equal("travel-planner-admin", list.AdminGroup);
        Assert.Contains(list.Users, u => u.Id == person.User.Id && u.LastLoginAt is not null && u.IsActive);
    }

    [Fact]
    public async Task AccountsAreNotCreatedHere()
    {
        var (admin, _) = await LoginAsAdminAsync();

        var create = await admin.PostAsJsonAsync("/api/admin/users", new { email = "nuovo@example.com" });

        Assert.Equal(HttpStatusCode.NotFound, create.StatusCode);
        Assert.Contains("unknown-route", await create.Content.ReadAsStringAsync());
    }

    [Fact]
    public async Task NonAdmin_IsForbiddenOnAdminEndpoints()
    {
        var user = await factory.LoginAsync(_client, await factory.RegisterUserAsync());
        var client = factory.CreateAuthenticatedClient(user.AccessToken);

        Assert.Equal(HttpStatusCode.Forbidden, (await client.GetAsync("/api/admin/users")).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden,
            (await client.PatchAsJsonAsync($"/api/admin/users/{user.User.Id}", new { isActive = false })).StatusCode);
    }

    [Fact]
    public async Task Admin_BlocksUser_RevokesSessionsAndBlocksLogin()
    {
        var (admin, _) = await LoginAsAdminAsync();
        var person = OidcUser.New("travel-planner");
        var session = await factory.OidcSignInAsync(person);

        var blocked = await admin.PatchAsJsonAsync($"/api/admin/users/{session.User.Id}", new { isActive = false });
        blocked.EnsureSuccessStatusCode();

        var refresh = await _client.PostAsJsonAsync("/api/auth/refresh", new { refreshToken = session.RefreshToken });
        Assert.Equal(HttpStatusCode.Unauthorized, refresh.StatusCode);
        // Anche se in lldap è ancora nel gruppo.
        Assert.Equal("disabled", ApiFactory.QueryValue(await factory.OidcLoginAsync(person), "login_error"));

        (await admin.PatchAsJsonAsync($"/api/admin/users/{session.User.Id}", new { isActive = true })).EnsureSuccessStatusCode();
        await factory.OidcSignInAsync(person);
    }

    [Fact]
    public async Task BlockedUser_StaysBlocked_AfterARestart()
    {
        // L'elenco degli account bloccati sta in memoria: dopo un riavvio (es. aggiornamento di Watchtower) l'access
        // token di un utente bloccato tornava valido fino alla scadenza.
        var (admin, _) = await LoginAsAdminAsync();
        var session = await factory.OidcSignInAsync(OidcUser.New("travel-planner"));
        var app = factory.CreateAuthenticatedClient(session.AccessToken);
        (await admin.PatchAsJsonAsync($"/api/admin/users/{session.User.Id}", new { isActive = false })).EnsureSuccessStatusCode();
        Assert.Equal(HttpStatusCode.Unauthorized, (await app.GetAsync("/api/me")).StatusCode);

        // Riavvio: memoria vuota, poi il caricamento all'avvio.
        var revoked = factory.Services.GetRequiredService<RevokedUsers>();
        revoked.Restore(session.User.Id);
        Assert.Equal(HttpStatusCode.OK, (await app.GetAsync("/api/me")).StatusCode);
        var loader = factory.Services.GetServices<IHostedService>().OfType<RevokedUsersLoader>().Single();
        await loader.StartAsync(CancellationToken.None);
        await loader.StopAsync(CancellationToken.None);

        Assert.Equal(HttpStatusCode.Unauthorized, (await app.GetAsync("/api/me")).StatusCode);
    }

    [Fact]
    public async Task Admin_CannotBlockSelf()
    {
        var (admin, me) = await LoginAsAdminAsync();

        var block = await admin.PatchAsJsonAsync($"/api/admin/users/{me.Id}", new { isActive = false });

        Assert.Equal(HttpStatusCode.Conflict, block.StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await admin.GetAsync("/api/admin/users")).StatusCode);
    }

    [Fact]
    public async Task UnknownUser_Returns404()
    {
        var (admin, _) = await LoginAsAdminAsync();

        Assert.Equal(HttpStatusCode.NotFound,
            (await admin.PatchAsJsonAsync($"/api/admin/users/{Guid.NewGuid()}", new { isActive = false })).StatusCode);
    }
}
