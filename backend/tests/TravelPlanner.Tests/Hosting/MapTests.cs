using System.Net.Http.Json;
using Microsoft.AspNetCore.Hosting;
using TravelPlanner.Api.Endpoints;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Hosting;

public class MapTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    [Fact]
    public async Task WithoutBasemap_TheAppUsesRasterTiles()
    {
        var client = await factory.CreateUserClientAsync();
        var config = await client.GetFromJsonAsync<MapConfigDto>("/api/map");
        Assert.Null(config!.Basemap);
        Assert.Null(config.Tiles);
    }

    [Fact]
    public async Task ConfiguredRasterTiles_ArePublishedToTheApp()
    {
        using var configured = factory.WithWebHostBuilder(b => b
            .UseSetting("Map:TileUrl", "https://tiles.example.com/{z}/{x}/{y}.png")
            .UseSetting("Map:TileAttribution", "© Esempio, © OpenStreetMap"));
        var auth = await factory.LoginAsync(factory.CreateClient(), await factory.RegisterUserAsync());
        var client = configured.CreateClient();
        client.DefaultRequestHeaders.Authorization = new("Bearer", auth.AccessToken);

        var config = await client.GetFromJsonAsync<MapConfigDto>("/api/map");
        Assert.Equal("https://tiles.example.com/{z}/{x}/{y}.png", config!.Tiles!.Url);
        Assert.Equal("© Esempio, © OpenStreetMap", config.Tiles.Attribution);
    }

    [Fact]
    public async Task ConfiguredBasemap_IsPublishedToTheApp()
    {
        using var configured = factory.WithWebHostBuilder(b => b.UseSetting("Map:BasemapUrl", "/tiles/basemap.pmtiles"));
        // Stessa chiave di firma: il token emesso dall'app di prova vale anche qui.
        var auth = await factory.LoginAsync(factory.CreateClient(), await factory.RegisterUserAsync());
        var client = configured.CreateClient();
        client.DefaultRequestHeaders.Authorization = new("Bearer", auth.AccessToken);

        var config = await client.GetFromJsonAsync<MapConfigDto>("/api/map");
        Assert.Equal("/tiles/basemap.pmtiles", config!.Basemap!.Url);
        Assert.Contains("OpenStreetMap", config.Basemap.Attribution);
    }

    [Fact]
    public async Task MapConfig_RequiresLogin()
    {
        var response = await factory.CreateClient().GetAsync("/api/map");
        Assert.Equal(System.Net.HttpStatusCode.Unauthorized, response.StatusCode);
    }
}
