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

    [Fact]
    public void Secrets_ComeFromFiles_AndTheDatabasePasswordJoinsTheConnectionString()
    {
        var folder = Directory.CreateTempSubdirectory();
        try
        {
            string Secret(string name, string value)
            {
                var path = Path.Combine(folder.FullName, name);
                File.WriteAllText(path, value + "\n");
                return path;
            }
            var values = Valid();
            values["ConnectionStrings:Default"] = "Host=homelab-db;Database=travelplanner;Username=travelplanner";
            values.Remove("Jwt:SigningKey");
            values["Jwt:SigningKeyFile"] = Secret("jwt_signing_key", "f9Jw2VqR0sXcN5mTzA1bLp7eYhU3dFgK9oWiQ4rS6tV");
            values["Security:HashPepperFile"] = Secret("hash_pepper", "q3Lm9QaZ7xC2vB5nM8kJ1hG4fD6sA0wE3rT5yU7iO9p");
            values[SecretFiles.DatabasePasswordFile] = Secret("db_travelplanner", "0a1b2c3d");

            var (secrets, warnings) = SecretFiles.Read(Config(values));

            Assert.Equal("f9Jw2VqR0sXcN5mTzA1bLp7eYhU3dFgK9oWiQ4rS6tV", secrets["Jwt:SigningKey"]);
            Assert.Equal("q3Lm9QaZ7xC2vB5nM8kJ1hG4fD6sA0wE3rT5yU7iO9p", secrets["Security:HashPepper"]);
            Assert.Contains("Password=0a1b2c3d", secrets["ConnectionStrings:Default"]);
            Assert.Contains("Host=homelab-db", secrets["ConnectionStrings:Default"]);
            Assert.Empty(warnings);
            // I valori dei file vincono su quelli della configurazione (Security:HashPepper è anche in Valid()).
            var merged = new ConfigurationBuilder().AddInMemoryCollection(values).AddInMemoryCollection(secrets).Build();
            Assert.Empty(ProductionChecks.Problems(merged));
            Assert.Equal("q3Lm9QaZ7xC2vB5nM8kJ1hG4fD6sA0wE3rT5yU7iO9p", merged["Security:HashPepper"]);
        }
        finally
        {
            folder.Delete(recursive: true);
        }
    }

    [Fact]
    public void SecretsFromTheEnvironment_StillWork_WithAWarning()
    {
        var (secrets, warnings) = SecretFiles.Read(Config(Valid()));

        Assert.Empty(secrets);
        Assert.Equal(3, warnings.Count);
        Assert.Contains(warnings, w => w.StartsWith("Jwt:SigningKey arriva dalla configurazione"));
        Assert.Contains(warnings, w => w.StartsWith("La password del database è nella stringa di connessione"));
    }

    [Fact]
    public void AMissingSecretFile_StopsTheStart()
    {
        var values = Valid();
        values["Jwt:SigningKeyFile"] = Path.Combine(Path.GetTempPath(), "non-esiste", "jwt_signing_key");

        var error = Assert.Throws<InvalidOperationException>(() => SecretFiles.Read(Config(values)));
        Assert.Contains("Jwt:SigningKeyFile", error.Message);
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
