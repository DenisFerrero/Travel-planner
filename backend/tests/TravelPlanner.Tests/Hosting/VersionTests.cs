using System.Net.Http.Json;
using System.Reflection;
using System.Text.Json;
using TravelPlanner.Api;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Hosting;

public class VersionTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    [Theory]
    [InlineData("1.0.0-rc.1+abc123", "1.0.0-rc.1", "abc123")]
    [InlineData("1.2.0", "1.2.0", null)]
    [InlineData("1.2.0+", "1.2.0", null)]
    [InlineData(null, "", null)]
    public void Parse_SeparatesVersionAndCommit(string? value, string version, string? commit) =>
        Assert.Equal(new AppVersion(version, commit), AppVersion.Parse(value));

    [Fact]
    public async Task VersionEndpoint_TellsTheReleaseVersion_WithoutTheCommit()
    {
        var response = await factory.CreateClient().GetFromJsonAsync<JsonElement>("/api/version");

        Assert.Equal("TravelPlanner.Api", response.GetProperty("name").GetString());
        var expected = typeof(Program).Assembly.GetCustomAttribute<AssemblyInformationalVersionAttribute>()!.InformationalVersion;
        Assert.Equal(expected.Split('+')[0], response.GetProperty("version").GetString());
    }
}
