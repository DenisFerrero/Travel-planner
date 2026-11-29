using System.Net;
using System.Net.Http.Json;
using Microsoft.AspNetCore.Hosting;
using TravelPlanner.Api.Endpoints;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Hosting;

public class RegionTests(ApiFactory factory) : IClassFixture<ApiFactory>, IDisposable
{
    private readonly string _directory = Directory.CreateTempSubdirectory("regions").FullName;

    public void Dispose() => Directory.Delete(_directory, recursive: true);

    private async Task<HttpClient> ClientAsync(params (string Key, string Value)[] settings)
    {
        var configured = factory.WithWebHostBuilder(b =>
        {
            b.UseSetting("Regions:Directory", _directory);
            foreach (var (key, value) in settings)
                b.UseSetting(key, value);
        });
        var auth = await factory.LoginAsync(factory.CreateClient(), await factory.RegisterUserAsync());
        var client = configured.CreateClient();
        client.DefaultRequestHeaders.Authorization = new("Bearer", auth.AccessToken);
        return client;
    }

    [Fact]
    public async Task WithoutActiveRegions_NothingIsDeclared()
    {
        var client = await factory.CreateUserClientAsync();
        Assert.Empty((await client.GetFromJsonAsync<List<RegionDto>>("/api/regions"))!);
    }

    [Fact]
    public async Task ActiveRegions_AreReadFromTheirFiles()
    {
        File.WriteAllText(Path.Combine(_directory, "torino.env"), """
            # Torino
            NAME="Torino e cintura"
            GTFS_URLS="https://example.com/gtt.zip"
            BBOX=7.55,44.98,7.78,45.14
            """);
        File.WriteAllText(Path.Combine(_directory, "aosta.env"), "BBOX='7.2, 45.6, 7.4, 45.8'\n");
        File.WriteAllText(Path.Combine(_directory, "rotta.env"), "BBOX=7.8,45,7.5,45.2\n");

        var client = await ClientAsync(
            ("Regions:Active", "torino, aosta rotta mancante ../segreti"),
            ("Routing:Valhalla:Enabled", "true"),
            ("Routing:Transit:Enabled", "true"),
            ("Map:BasemapUrl", "/tiles/basemap.pmtiles"));

        var regions = (await client.GetFromJsonAsync<List<RegionDto>>("/api/regions"))!;

        // Senza file o con un riquadro non valido la regione si salta (e finisce nei log).
        Assert.Equal(["torino", "aosta"], regions.Select(r => r.Id));
        var torino = regions[0];
        Assert.Equal("Torino e cintura", torino.Name);
        Assert.Equal([7.55, 44.98, 7.78, 45.14], torino.Bbox);
        Assert.True(torino.Routing);
        Assert.True(torino.Transit);
        Assert.True(torino.Basemap);
        var aosta = regions[1];
        Assert.Equal("aosta", aosta.Name);
        Assert.Equal([7.2, 45.6, 7.4, 45.8], aosta.Bbox);
        Assert.False(aosta.Transit);
    }

    [Fact]
    public async Task ServicesSwitchedOff_AreReportedPerRegion()
    {
        File.WriteAllText(Path.Combine(_directory, "torino.env"), "GTFS_URLS=x\nBBOX=7.55,44.98,7.78,45.14\n");
        var client = await ClientAsync(
            ("Regions:Active", "torino"),
            ("Routing:Valhalla:Enabled", "false"),
            ("Routing:Transit:Enabled", "false"),
            ("Map:BasemapUrl", ""));

        var torino = Assert.Single((await client.GetFromJsonAsync<List<RegionDto>>("/api/regions"))!);
        Assert.False(torino.Routing);
        Assert.False(torino.Transit);
        Assert.False(torino.Basemap);
    }

    [Fact]
    public async Task Regions_RequireLogin()
    {
        Assert.Equal(HttpStatusCode.Unauthorized, (await factory.CreateClient().GetAsync("/api/regions")).StatusCode);
    }
}
