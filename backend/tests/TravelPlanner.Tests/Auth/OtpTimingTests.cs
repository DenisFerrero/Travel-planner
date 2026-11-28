using System.Net;
using System.Net.Http.Json;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Auth;

/// <summary>
/// Test che spostano in avanti l'orologio finto: istanza dell'API separata, così gli altri test
/// non ricevono access token con date nel futuro.
/// </summary>
public class OtpTimingTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private readonly HttpClient _client = factory.CreateClient();

    private static readonly TimeSpan AfterCooldown = TimeSpan.FromSeconds(61);

    [Fact]
    public async Task Verify_ExpiredCode_Returns401()
    {
        var email = await factory.RegisterUserAsync();
        (await _client.PostAsJsonAsync("/api/auth/otp/request", new { email })).EnsureSuccessStatusCode();
        factory.Clock.Advance(TimeSpan.FromMinutes(11));

        var verify = await _client.PostAsJsonAsync("/api/auth/otp/verify", new { email, code = factory.Emails.LastCodeFor(email) });

        Assert.Equal(HttpStatusCode.Unauthorized, verify.StatusCode);
    }

    [Fact]
    public async Task RequestOtp_NewCodeInvalidatesPrevious()
    {
        var email = await factory.RegisterUserAsync();
        (await _client.PostAsJsonAsync("/api/auth/otp/request", new { email })).EnsureSuccessStatusCode();
        var firstCode = factory.Emails.LastCodeFor(email);
        factory.Clock.Advance(AfterCooldown);
        (await _client.PostAsJsonAsync("/api/auth/otp/request", new { email })).EnsureSuccessStatusCode();
        var secondCode = factory.Emails.LastCodeFor(email);

        if (firstCode != secondCode)
        {
            var withFirst = await _client.PostAsJsonAsync("/api/auth/otp/verify", new { email, code = firstCode });
            Assert.Equal(HttpStatusCode.Unauthorized, withFirst.StatusCode);
        }

        var withSecond = await _client.PostAsJsonAsync("/api/auth/otp/verify", new { email, code = secondCode });
        Assert.Equal(HttpStatusCode.OK, withSecond.StatusCode);
    }

    [Fact]
    public async Task RequestOtp_HourlyLimit_Returns429()
    {
        var email = await factory.RegisterUserAsync();
        for (var i = 0; i < 5; i++)
        {
            (await _client.PostAsJsonAsync("/api/auth/otp/request", new { email })).EnsureSuccessStatusCode();
            factory.Clock.Advance(AfterCooldown);
        }

        var sixth = await _client.PostAsJsonAsync("/api/auth/otp/request", new { email });

        Assert.Equal(HttpStatusCode.TooManyRequests, sixth.StatusCode);
    }

    [Fact]
    public async Task Login_TwiceWithSameEmail_ReusesUser()
    {
        var email = await factory.RegisterUserAsync();
        var first = await factory.LoginAsync(_client, email);
        factory.Clock.Advance(AfterCooldown);

        var second = await factory.LoginAsync(_client, email);

        Assert.Equal(first.User.Id, second.User.Id);
    }
}
