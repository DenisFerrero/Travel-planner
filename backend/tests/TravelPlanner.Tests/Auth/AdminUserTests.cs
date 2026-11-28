using System.Net;
using System.Net.Http.Json;
using TravelPlanner.Application.Auth;
using TravelPlanner.Application.Users;
using TravelPlanner.Domain.Users;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Auth;

public class AdminUserTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private readonly HttpClient _client = factory.CreateClient();

    private async Task<HttpClient> LoginAsAdminAsync()
    {
        var admin = await factory.LoginAsync(_client, await factory.RegisterUserAsync(role: UserRole.Admin));
        return factory.CreateAuthenticatedClient(admin.AccessToken);
    }

    [Fact]
    public async Task RequestOtp_UnregisteredEmail_Returns202ButSendsNothing()
    {
        var email = $"sconosciuto-{Guid.NewGuid():N}@example.com";

        var response = await _client.PostAsJsonAsync("/api/auth/otp/request", new { email });

        Assert.Equal(HttpStatusCode.Accepted, response.StatusCode);
        Assert.DoesNotContain(factory.Emails.Sent, m => m.To == email);
    }

    [Fact]
    public async Task BootstrapAdmin_IsCreatedAndCanLogin()
    {
        var auth = await factory.LoginAsync(_client, ApiFactory.BootstrapAdminEmail);

        Assert.Equal(nameof(UserRole.Admin), auth.User.Role);
    }

    [Fact]
    public async Task Admin_CreatesUser_WhoCanThenLogin()
    {
        var admin = await LoginAsAdminAsync();
        var email = $"invitato-{Guid.NewGuid():N}@example.com";

        var created = await admin.PostAsJsonAsync("/api/admin/users", new { email, displayName = "Giulia" });

        Assert.Equal(HttpStatusCode.Created, created.StatusCode);
        var auth = await factory.LoginAsync(_client, email);
        Assert.Equal("Giulia", auth.User.DisplayName);
        Assert.Equal(nameof(UserRole.User), auth.User.Role);

        var users = await admin.GetFromJsonAsync<List<AdminUserDto>>("/api/admin/users");
        Assert.Contains(users!, u => u.Email == email && u.LastLoginAt is not null);
    }

    [Fact]
    public async Task Admin_CreateDuplicateEmail_Returns409()
    {
        var admin = await LoginAsAdminAsync();
        var email = await factory.RegisterUserAsync();

        var duplicate = await admin.PostAsJsonAsync("/api/admin/users", new { email = email.ToUpperInvariant() });

        Assert.Equal(HttpStatusCode.Conflict, duplicate.StatusCode);
    }

    [Fact]
    public async Task Admin_CreateWithInvalidEmail_Returns400()
    {
        var admin = await LoginAsAdminAsync();

        var invalid = await admin.PostAsJsonAsync("/api/admin/users", new { email = "non-valida" });

        Assert.Equal(HttpStatusCode.BadRequest, invalid.StatusCode);
    }

    [Fact]
    public async Task NonAdmin_IsForbiddenOnAdminEndpoints()
    {
        var user = await factory.LoginAsync(_client, await factory.RegisterUserAsync());
        var client = factory.CreateAuthenticatedClient(user.AccessToken);

        Assert.Equal(HttpStatusCode.Forbidden, (await client.GetAsync("/api/admin/users")).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden,
            (await client.PostAsJsonAsync("/api/admin/users", new { email = "x@example.com" })).StatusCode);
    }

    [Fact]
    public async Task Admin_DeactivatesUser_RevokesSessionsAndBlocksLogin()
    {
        var admin = await LoginAsAdminAsync();
        var email = await factory.RegisterUserAsync();
        var session = await factory.LoginAsync(_client, email);

        var deactivated = await admin.PatchAsJsonAsync($"/api/admin/users/{session.User.Id}", new { isActive = false });
        deactivated.EnsureSuccessStatusCode();

        var refresh = await _client.PostAsJsonAsync("/api/auth/refresh", new { refreshToken = session.RefreshToken });
        Assert.Equal(HttpStatusCode.Unauthorized, refresh.StatusCode);

        var sentBefore = factory.Emails.Sent.Count(m => m.To == email);
        await _client.PostAsJsonAsync("/api/auth/otp/request", new { email });
        Assert.Equal(sentBefore, factory.Emails.Sent.Count(m => m.To == email));
    }

    [Fact]
    public async Task Admin_CannotDeactivateOrDemoteSelf()
    {
        var adminAuth = await factory.LoginAsync(_client, await factory.RegisterUserAsync(role: UserRole.Admin));
        var admin = factory.CreateAuthenticatedClient(adminAuth.AccessToken);

        var deactivate = await admin.PatchAsJsonAsync($"/api/admin/users/{adminAuth.User.Id}", new { isActive = false });
        var demote = await admin.PatchAsJsonAsync($"/api/admin/users/{adminAuth.User.Id}", new { role = "User" });

        Assert.Equal(HttpStatusCode.Conflict, deactivate.StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, demote.StatusCode);
        var me = await admin.GetFromJsonAsync<UserDto>("/api/me");
        Assert.Equal(nameof(UserRole.Admin), me!.Role);
    }
}
