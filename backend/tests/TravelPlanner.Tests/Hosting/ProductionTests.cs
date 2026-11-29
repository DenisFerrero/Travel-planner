using System.Net;
using System.Net.Http.Json;
using Microsoft.Extensions.Configuration;
using TravelPlanner.Api;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Hosting;

public class ProductionTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static IConfiguration Config(Dictionary<string, string?> values) => new ConfigurationBuilder().AddInMemoryCollection(values).Build();

    private static Dictionary<string, string?> Valid() => new()
    {
        ["ConnectionStrings:Default"] = "Host=postgres;Database=travelplanner;Username=travelplanner;Password=segreta",
        ["Jwt:SigningKey"] = "k8Jw2VqR0sXcN5mTzA1bLp7eYhU3dFgK9oWiQ4rS6tV",
        ["Security:HashPepper"] = "p3Lm9QaZ7xC2vB5nM8kJ1hG4fD6sA0wE3rT5yU7iO9p",
        ["Smtp:Host"] = "smtp-relay.brevo.com",
        ["Auth:BootstrapAdmins:0"] = "giulia@example.com",
    };

    [Fact]
    public void ValidConfiguration_HasNoProblems() => Assert.Empty(ProductionChecks.Problems(Config(Valid())));

    [Fact]
    public void DevelopmentSecretsAndMissingMail_AreRejected()
    {
        var values = Valid();
        values["Jwt:SigningKey"] = "dev-only-signing-key-change-me-0123456789";
        values["Security:HashPepper"] = "corta";
        values["Smtp:Host"] = "localhost";
        values.Remove("Auth:BootstrapAdmins:0");
        values.Remove("ConnectionStrings:Default");

        var problems = ProductionChecks.Problems(Config(values));
        Assert.Equal(5, problems.Count);
        Assert.Contains(problems, p => p.StartsWith("Jwt:SigningKey è ancora quella di sviluppo"));
        Assert.Contains(problems, p => p.StartsWith("Security:HashPepper deve essere lunga"));
        var error = Assert.Throws<InvalidOperationException>(() => ProductionChecks.Ensure(Config(values)));
        Assert.Contains("Smtp:Host", error.Message);
    }

    [Fact]
    public async Task MailServerDown_GivesAClearError_AndTheCodeCanBeRequestedAgain()
    {
        var email = await factory.RegisterUserAsync();
        var client = factory.CreateClient();
        factory.Emails.Fail = true;
        try
        {
            var failed = await client.PostAsJsonAsync("/api/auth/otp/request", new { email });
            Assert.Equal(HttpStatusCode.ServiceUnavailable, failed.StatusCode);
            Assert.Contains("email con il codice", await failed.Content.ReadAsStringAsync());
        }
        finally
        {
            factory.Emails.Fail = false;
        }
        // Nessuna attesa: il codice non inviato non conta per il limite tra una richiesta e l'altra.
        Assert.Equal(HttpStatusCode.Accepted, (await client.PostAsJsonAsync("/api/auth/otp/request", new { email })).StatusCode);
        Assert.Single(factory.Emails.Sent, m => m.To == email);
    }

    [Theory]
    [InlineData("/health/live")]
    [InlineData("/health/ready")]
    public async Task HealthEndpoints_RespondWithoutAuthentication(string path)
    {
        var response = await factory.CreateClient().GetAsync(path);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Equal("Healthy", await response.Content.ReadAsStringAsync());
    }
}
