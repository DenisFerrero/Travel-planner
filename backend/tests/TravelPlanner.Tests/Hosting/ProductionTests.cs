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
        ["Oidc:Authority"] = "https://auth.viaggi.example.com",
        ["Oidc:RedirectUri"] = "https://viaggi.example.com/api/auth/oidc/callback",
        ["Oidc:WebAppUrl"] = "https://viaggi.example.com",
        ["Oidc:ClientSecret"] = "c3Kq8VnR2xLp5mTzA1bW7eYhU3dFgK9oWiQ4rS6tVyZ",
    };

    [Fact]
    public void ValidConfiguration_HasNoProblems() => Assert.Empty(ProductionChecks.Problems(Config(Valid())));

    [Fact]
    public void DevelopmentSecretsAndMissingAuthelia_AreRejected()
    {
        var values = Valid();
        values["Jwt:SigningKey"] = "dev-only-signing-key-change-me-0123456789";
        values["Security:HashPepper"] = "corta";
        values["Oidc:Authority"] = "http://127.0.0.1:9091";
        values.Remove("Oidc:ClientSecret");
        values.Remove("ConnectionStrings:Default");

        var problems = ProductionChecks.Problems(Config(values));
        Assert.Equal(5, problems.Count);
        Assert.Contains(problems, p => p.StartsWith("Jwt:SigningKey è ancora quella di sviluppo"));
        Assert.Contains(problems, p => p.StartsWith("Security:HashPepper deve essere lunga"));
        Assert.Contains(problems, p => p.StartsWith("Segreto del client OIDC mancante"));
        var error = Assert.Throws<InvalidOperationException>(() => ProductionChecks.Ensure(Config(values)));
        Assert.Contains("Oidc:Authority", error.Message);
    }

    [Fact]
    public void ClientSecret_CanComeFromAFile()
    {
        var file = Path.GetTempFileName();
        try
        {
            File.WriteAllText(file, "s3Kq8VnR2xLp5mTzA1bW7eYhU3dFgK9oWiQ4rS6tVyZ\n");
            var values = Valid();
            values.Remove("Oidc:ClientSecret");
            values["Oidc:ClientSecretFile"] = file;
            Assert.Empty(ProductionChecks.Problems(Config(values)));
        }
        finally
        {
            File.Delete(file);
        }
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
