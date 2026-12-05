using System.Collections.Concurrent;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging;
using TravelPlanner.Api;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Hosting;

/// <summary>
/// Segreti negli indirizzi (token di SignalR, firme dei link, chiave del calendario, codici dell'accesso) mai nei log:
/// li legge anche il proxy dell'API di Docker di homelab-edge.
/// </summary>
public class RequestLoggingTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    [Theory]
    [InlineData("/api/trips/1", "", "/api/trips/1")]
    [InlineData("/hubs/trips", "?id=abc&access_token=eyJhbGci.segreto", "/hubs/trips?id=***&access_token=***")]
    [InlineData("/api/photos/t/p/thumbnail", "?expires=123&signature=FIRMA", "/api/photos/t/p/thumbnail?expires=***&signature=***")]
    [InlineData("/api/auth/oidc/callback", "?state=S&code=C", "/api/auth/oidc/callback?state=***&code=***")]
    [InlineData("/api/trips/1/export/pdf", "?download", "/api/trips/1/export/pdf?download")]
    [InlineData("/api/calendar/0b6c3e1e-1111-2222-3333-444455556666/CHIAVE.ics", "", "/api/calendar/0b6c3e1e-1111-2222-3333-444455556666/***.ics")]
    [InlineData("/api/calendar/utente/CHIAVE.ics/", "", "/api/calendar/utente/***")]
    [InlineData("/api/calendar/CHIAVE.ics", "", "/api/calendar/***.ics")]
    [InlineData("/api/me/calendar", "", "/api/me/calendar")]
    public void SafeTarget_MasksSecrets(string path, string query, string expected) =>
        Assert.Equal(expected, RequestLogging.SafeTarget(new PathString(path), new QueryString(query.Length == 0 ? null : query)));

    [Fact]
    public async Task Requests_AreLogged_WithoutSecrets()
    {
        var logs = new CapturingLoggerProvider();
        using var app = factory.WithWebHostBuilder(b => b.ConfigureLogging(l => l.AddProvider(logs)));
        var client = app.CreateClient();

        await client.GetAsync("/api/calendar/0b6c3e1e-1111-2222-3333-444455556666/CHIAVESEGRETA.ics");
        await client.GetAsync("/api/photos/0b6c3e1e-1111-2222-3333-444455556666/foto/thumbnail?expires=1&signature=FIRMASEGRETA");
        await client.GetAsync("/hubs/trips/negotiate?negotiateVersion=1&access_token=TOKENSEGRETO");
        await client.GetAsync("/api/auth/oidc/callback?state=STATOSEGRETO&code=CODICESEGRETO");

        var all = logs.Messages.ToList();
        Assert.DoesNotContain(all, m => m.Contains("SEGRET", StringComparison.Ordinal));
        var requests = logs.Messages.Where(m => m.StartsWith("GET ", StringComparison.Ordinal)).ToList();
        Assert.Contains(requests, m => m.StartsWith("GET /api/calendar/0b6c3e1e-1111-2222-3333-444455556666/***.ics 404 ", StringComparison.Ordinal));
        Assert.Contains(requests, m => m.StartsWith("GET /hubs/trips/negotiate?negotiateVersion=***&access_token=*** 401 ", StringComparison.Ordinal));
        Assert.Contains(requests, m => m.StartsWith("GET /api/auth/oidc/callback?state=***&code=*** 400 ", StringComparison.Ordinal) && m.EndsWith(" ms"));
    }

    [Fact]
    public void Production_DoesNotLogTheFullAddresses()
    {
        // "Request starting/finished" di ASP.NET (Hosting.Diagnostics) scrivono l'indirizzo completo; gli indirizzi
        // dei servizi push contengono l'identificativo del dispositivo.
        var root = Path.Combine(AppContext.BaseDirectory, "..", "..", "..", "..", "..", "src", "TravelPlanner.Api");
        var configuration = new ConfigurationBuilder()
            .AddJsonFile(Path.Combine(root, "appsettings.json"))
            .AddJsonFile(Path.Combine(root, "appsettings.Production.json"))
            .Build();
        var levels = configuration.GetSection("Logging:LogLevel");

        LogLevel LevelOf(string category)
        {
            // Come il filtro dei log: vale la regola con il prefisso più lungo.
            var rule = levels.GetChildren()
                .Where(c => c.Key == "Default" || category == c.Key || category.StartsWith(c.Key + ".", StringComparison.Ordinal))
                .OrderByDescending(c => c.Key == "Default" ? 0 : c.Key.Length)
                .First();
            return Enum.Parse<LogLevel>(rule.Value!);
        }

        Assert.True(LevelOf("Microsoft.AspNetCore.Hosting.Diagnostics") >= LogLevel.Warning);
        Assert.True(LevelOf("System.Net.Http.HttpClient.push.LogicalHandler") >= LogLevel.Warning);
        Assert.Equal(LogLevel.Information, LevelOf(RequestLogging.Category));
    }

    private sealed class CapturingLoggerProvider : ILoggerProvider
    {
        public ConcurrentQueue<string> Messages { get; } = new();

        public ILogger CreateLogger(string categoryName) => new Logger(this);

        public void Dispose()
        {
        }

        private sealed class Logger(CapturingLoggerProvider provider) : ILogger
        {
            public IDisposable? BeginScope<TState>(TState state) where TState : notnull => null;

            public bool IsEnabled(LogLevel logLevel) => true;

            public void Log<TState>(LogLevel logLevel, EventId eventId, TState state, Exception? exception, Func<TState, Exception?, string> formatter)
            {
                provider.Messages.Enqueue(formatter(state, exception));
                if (exception is not null)
                    provider.Messages.Enqueue(exception.ToString());
            }
        }
    }
}
