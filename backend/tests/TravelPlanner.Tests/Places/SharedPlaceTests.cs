using System.Net;
using System.Net.Http.Json;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Options;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Places;
using TravelPlanner.Infrastructure.Geocoding;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Places;

public class SharedLinkParserTests
{
    private static SharedPlace Parse(string text)
    {
        var (link, lines) = SharedLinkParser.Split(text);
        return SharedLinkParser.Parse(link, lines);
    }

    /// <summary>Forme vere dei link a cui portano quelli brevi (dicembre 2026).</summary>
    [Theory]
    [InlineData("https://www.google.com/maps/place/Basislager+Coworking+Leipzig/@51.3409024,12.3797504,13z/data=!4m6!3m5!1s0x47a6f82f1f5eb8c3:0x3da92b1753b54cb4!8m2!3d51.332104!4d12.37352!16s%2Fg%2F11bc8ym0cd!5m1!1e1?entry=tts", "Basislager Coworking Leipzig", 51.332104, 12.37352)]
    [InlineData("https://www.google.com/maps/place/-32.939134,-60.665011/data=!4m6!3m5!1s0!7e2!8m2!3d-32.939133999999996!4d-60.665011!18m1!1e1", null, -32.939134, -60.665011)]
    [InlineData("https://www.google.com/maps/search/53.510369,+10.098904/data=!18m1!1e1?entry=tts", null, 53.510369, 10.098904)]
    [InlineData("https://maps.google.it/?q=41.8902,12.4922", null, 41.8902, 12.4922)]
    [InlineData("https://www.openstreetmap.org/?mlat=41.8902&mlon=12.4922#map=17/41.89/12.49", null, 41.8902, 12.4922)]
    [InlineData("https://maps.apple.com/?ll=41.8902,12.4922&q=Colosseo", "Colosseo", 41.8902, 12.4922)]
    [InlineData("https://maps.apple.com/place?coordinate=41.8902,12.4922&name=Colosseo&address=Piazza%20del%20Colosseo", "Colosseo", 41.8902, 12.4922)]
    [InlineData("geo:41.8902,12.4922", null, 41.8902, 12.4922)]
    [InlineData("geo:0,0?q=41.8902,12.4922(Il%20Colosseo)", "Il Colosseo", 41.8902, 12.4922)]
    public void LinksWithThePosition(string text, string? name, double lat, double lon)
    {
        var place = Parse(text);
        Assert.Equal((name, (double?)lat, (double?)lon), (place.Name, place.Latitude, place.Longitude));
    }

    [Fact]
    public void WithoutThePin_TheNameAndAddressAreSearched()
    {
        var place = Parse("https://www.google.com/maps/place/Leopold+Hotel+Oudenaarde,+De+Ham+14,+9700+Oudenaarde/data=!4m2!3m1!1s0x47c311d0ca6dc975:0xb46d065655810f2d!18m1!1e1");
        Assert.False(place.HasPosition);
        Assert.Equal("Leopold Hotel Oudenaarde", place.Name);
        Assert.Equal("Leopold Hotel Oudenaarde, De Ham 14, 9700 Oudenaarde", place.Query);
    }

    [Fact]
    public void TheMapCentre_IsNotThePlace()
    {
        var place = Parse("https://www.google.com/maps/place/Hippocrates+Square/@36.4436214,28.2282752,3a,75y,90t/data=!3m8!1e2!3m6!1sCIHM0og!2e10");
        Assert.False(place.HasPosition);
        Assert.Equal((36.443621, 28.228275), (place.NearLatitude!.Value, place.NearLongitude!.Value));
        Assert.Equal("Hippocrates Square", place.Query);
    }

    [Fact]
    public void TextAroundTheLink_GivesTheName()
    {
        var place = Parse("Trattoria da Enzo\nVia dei Vascellari, 29, Roma\nhttps://www.openstreetmap.org/?mlat=41.888&mlon=12.477");
        Assert.Equal(("Trattoria da Enzo", (double?)41.888), (place.Name, place.Latitude));
        Assert.Equal("Trattoria da Enzo, Via dei Vascellari, 29, Roma", Parse("Trattoria da Enzo\nVia dei Vascellari, 29, Roma").Query);
    }

    [Theory]
    [InlineData("https://www.google.com/maps/@/data=!3m1!4b1!4m3!11m2!2spz4Lz54cq6RodKvvNZbI85htJHaqkw!3e1")]
    [InlineData("https://www.google.com/maps/dir/Roma/Milano/data=!3d41.9!4d12.5")]
    [InlineData("https://example.com/maps/place/Colosseo/data=!3d41.9!4d12.5")]
    [InlineData("https://google.com.evil.example/maps/place/Colosseo/data=!3d41.9!4d12.5")]
    [InlineData("https://maps.google.it/?q=91.5,12.4")]
    public void WithoutAPlace_NoPosition(string text) => Assert.False(Parse(text).HasPosition);

    [Theory]
    [InlineData("https://maps.app.goo.gl/abc", true)]
    [InlineData("https://goo.gl/maps/abc", true)]
    [InlineData("https://goo.gl/abc", false)]
    [InlineData("http://maps.app.goo.gl/abc", false)]
    [InlineData("https://maps.app.goo.gl:8443/abc", false)]
    [InlineData("https://utente@maps.app.goo.gl/abc", false)]
    [InlineData("https://maps.app.goo.gl.evil.example/abc", false)]
    public void OnlyGoogleShortLinks_AreOpened(string link, bool expected) => Assert.Equal(expected, SharedLinkParser.IsShort(new Uri(link)));
}

public class SharedPlaceServiceTests
{
    private const string Short = "https://maps.app.goo.gl/abc";

    private sealed class Redirects(Func<Uri, HttpResponseMessage> respond) : HttpMessageHandler
    {
        public List<Uri> Requests { get; } = [];

        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct)
        {
            Requests.Add(request.RequestUri!);
            return Task.FromResult(respond(request.RequestUri!));
        }
    }

    private static HttpResponseMessage To(string location) => new(HttpStatusCode.Found) { Headers = { Location = new Uri(location, UriKind.RelativeOrAbsolute) } };

    private static SharedPlaceService Service(Redirects handler, bool enabled = true) =>
        new(new ShortLinkResolver(new HttpClient(handler)), Options.Create(new SharedLinkOptions { ResolveShortLinks = enabled }), NullLogger<SharedPlaceService>.Instance);

    [Fact]
    public async Task ShortLink_IsFollowedUpToGoogleMaps_WithoutOpeningIt()
    {
        var handler = new Redirects(uri => uri.Host == "goo.gl" ? To(Short) : To("https://www.google.com/maps/place/Colosseo/data=!8m2!3d41.8902!4d12.4922"));
        var result = await Service(handler).ResolveAsync("Guarda qui: https://goo.gl/maps/xyz");
        Assert.Equal(("Colosseo", (double?)41.8902), (result.Value!.Name, result.Value.Latitude));
        Assert.Equal(["goo.gl", "maps.app.goo.gl"], handler.Requests.Select(r => r.Host));
    }

    [Theory]
    [InlineData("http://169.254.169.254/latest/meta-data")]
    [InlineData("https://travel-planner-api:8080/api")]
    [InlineData("http://maps.app.goo.gl/abc")]
    public async Task RedirectElsewhere_IsNeverCalled(string target)
    {
        var handler = new Redirects(_ => To(target));
        var result = await Service(handler).ResolveAsync(Short);
        Assert.Contains("text", result.ValidationErrors!.Keys);
        Assert.Single(handler.Requests);
    }

    [Fact]
    public async Task RedirectLoop_Stops()
    {
        var handler = new Redirects(_ => To(Short));
        Assert.NotNull((await Service(handler).ResolveAsync(Short)).Error);
        Assert.Equal(ShortLinkResolver.MaxSteps, handler.Requests.Count);
    }

    [Fact]
    public async Task ServiceDown_TheNameNextToTheLinkIsStillUsed()
    {
        var handler = new Redirects(_ => throw new HttpRequestException("giù"));
        Assert.Equal("Colosseo", (await Service(handler).ResolveAsync($"Colosseo\n{Short}")).Value!.Query);
        Assert.Equal(ServiceError.Unavailable, (await Service(handler).ResolveAsync(Short)).Error);
    }

    [Fact]
    public async Task TurnedOff_NothingIsOpened()
    {
        var handler = new Redirects(_ => To(Short));
        Assert.Equal("Colosseo", (await Service(handler, enabled: false).ResolveAsync($"Colosseo\n{Short}")).Value!.Query);
        Assert.Empty(handler.Requests);
    }
}

public class SharedPlaceEndpointTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    [Fact]
    public async Task ResolvesALink_OnlySignedIn()
    {
        var body = new { text = "https://www.google.com/maps/place/Colosseo/data=!8m2!3d41.8902!4d12.4922" };
        Assert.Equal(HttpStatusCode.Unauthorized, (await factory.CreateClient().PostAsJsonAsync("/api/places/resolve-link", body)).StatusCode);

        var client = await factory.CreateUserClientAsync();
        var place = await (await client.PostAsJsonAsync("/api/places/resolve-link", body)).Content.ReadFromJsonAsync<SharedPlace>(ApiJson.Options);
        Assert.Equal(("Colosseo", (double?)41.8902, (double?)12.4922), (place!.Name, place.Latitude, place.Longitude));
        Assert.Equal(HttpStatusCode.BadRequest, (await client.PostAsJsonAsync("/api/places/resolve-link", new { text = "" })).StatusCode);
    }
}
