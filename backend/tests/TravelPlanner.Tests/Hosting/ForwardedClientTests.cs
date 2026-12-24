using System.Net;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.HttpOverrides;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Options;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Hosting;

/// <summary>Quale indirizzo vede l'API (limiti sulle richieste di accesso) a seconda di chi scrive X-Forwarded-For.</summary>
public class ForwardedClientTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static async Task<string> SeenAsync(IServiceProvider services, string peer, string forwardedFor)
    {
        var configured = services.GetRequiredService<IOptions<ForwardedHeadersOptions>>().Value;
        // In produzione questa la accende ASPNETCORE_FORWARDEDHEADERS_ENABLED.
        var options = new ForwardedHeadersOptions { ForwardedHeaders = ForwardedHeaders.XForwardedFor, ForwardLimit = configured.ForwardLimit };
        options.KnownProxies.Clear();
        options.KnownIPNetworks.Clear();
        foreach (var network in configured.KnownIPNetworks)
            options.KnownIPNetworks.Add(network);
        var context = new DefaultHttpContext();
        context.Connection.RemoteIpAddress = IPAddress.Parse(peer);
        context.Request.Headers["X-Forwarded-For"] = forwardedFor;
        await new ForwardedHeadersMiddleware(_ => Task.CompletedTask, NullLoggerFactory.Instance, Options.Create(options)).Invoke(context);
        return context.Connection.RemoteIpAddress!.ToString();
    }

    [Fact]
    public async Task OnlyTheProjectNetworkIsBelieved()
    {
        using var configured = factory.WithWebHostBuilder(b => b.UseSetting("Proxy:TrustedNetworks", "10.213.1.0/24"));
        // Caddy, dalla rete interna del progetto.
        Assert.Equal("203.0.113.7", await SeenAsync(configured.Services, "10.213.1.3", "203.0.113.7"));
        // Un altro container della rete edge che chiama l'API direttamente e si inventa un indirizzo.
        Assert.Equal("10.213.0.131", await SeenAsync(configured.Services, "10.213.0.131", "203.0.113.7"));
        // Un client di casa resta sé stesso.
        Assert.Equal("192.168.1.20", await SeenAsync(configured.Services, "10.213.1.3", "192.168.1.20"));
    }

    [Fact]
    public async Task WithoutTheSetting_PrivateNetworksAreBelieved()
    {
        Assert.Equal("203.0.113.7", await SeenAsync(factory.Services, "172.20.0.3", "203.0.113.7"));
        Assert.Equal("198.51.100.9", await SeenAsync(factory.Services, "198.51.100.9", "203.0.113.7"));
    }
}
