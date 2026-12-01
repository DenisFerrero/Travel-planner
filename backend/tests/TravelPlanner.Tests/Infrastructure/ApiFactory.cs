using System.Collections.Concurrent;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.RegularExpressions;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using Microsoft.Extensions.Time.Testing;
using Testcontainers.PostgreSql;
using TravelPlanner.Api.Endpoints;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Auth;
using TravelPlanner.Application.Users;
using TravelPlanner.Application.Photos;
using TravelPlanner.Application.ExchangeRates;
using TravelPlanner.Application.Weather;
using TravelPlanner.Domain.Users;

namespace TravelPlanner.Tests.Infrastructure;

/// <summary>API reale su Postgres/PostGIS in container, con email e orologio finti.</summary>
public class ApiFactory : WebApplicationFactory<Program>, IAsyncLifetime
{
    private readonly PostgreSqlContainer _db = new PostgreSqlBuilder("postgis/postgis:17-3.5")
        .Build();

    public FakeEmailSender Emails { get; } = new();

    public FakeTimeProvider Clock { get; } = new(DateTimeOffset.UtcNow);

    /// <summary>Cartella temporanea degli allegati, cancellata alla fine.</summary>
    public string StorageRoot { get; } = Path.Combine(Path.GetTempPath(), $"travel-planner-tests-{Guid.NewGuid():N}");

    public const int MaxAttachmentBytes = 64 * 1024;

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        builder.UseEnvironment("Testing");
        builder.UseSetting("ConnectionStrings:Default", _db.GetConnectionString());
        builder.UseSetting("Database:MigrateOnStartup", "true");
        builder.UseSetting("Jwt:SigningKey", "test-signing-key-0123456789-0123456789");
        builder.UseSetting("Security:HashPepper", "test-hash-pepper-0123456789-0123456789");
        builder.UseSetting("RateLimiting:AuthPermitPerMinute", "10000");
        builder.UseSetting("Auth:BootstrapAdmins:0", BootstrapAdminEmail);
        builder.UseSetting("Storage:RootPath", StorageRoot);
        builder.UseSetting("Attachments:MaxBytes", MaxAttachmentBytes.ToString());
        builder.UseSetting("Photos:Enabled", "true");
        builder.UseSetting("Photos:PublicUrl", "https://foto.example");
        builder.ConfigureTestServices(services =>
        {
            services.RemoveAll<IEmailSender>();
            services.AddSingleton<IEmailSender>(Emails);
            services.RemoveAll<TimeProvider>();
            services.AddSingleton<TimeProvider>(Clock);
            services.RemoveAll<IGeocodingService>();
            services.AddSingleton<IGeocodingService>(Geocoding);
            services.RemoveAll<IWeatherProvider>();
            services.AddSingleton<IWeatherProvider>(Weather);
            services.RemoveAll<IPhotoLibrary>();
            services.AddSingleton<IPhotoLibrary>(Photos);
            services.RemoveAll<IEcbRatesSource>();
            services.AddSingleton<IEcbRatesSource>(ExchangeRates);
        });
    }

    public FakeGeocodingService Geocoding { get; } = new();

    public FakeWeatherProvider Weather { get; } = new();

    public FakePhotoLibrary Photos { get; } = new();

    public FakeEcbRatesSource ExchangeRates => _exchangeRates ??= new FakeEcbRatesSource(Clock);

    private FakeEcbRatesSource? _exchangeRates;

    /// <summary>Registra un nuovo utente, effettua l'accesso e restituisce un client autenticato.</summary>
    public async Task<HttpClient> CreateUserClientAsync()
    {
        var auth = await LoginAsync(CreateClient(), await RegisterUserAsync());
        return CreateAuthenticatedClient(auth.AccessToken);
    }

    /// <summary>Come <see cref="CreateUserClientAsync"/>, restituendo anche l'utente creato.</summary>
    public async Task<(HttpClient Client, UserDto User)> CreateUserAsync()
    {
        var auth = await LoginAsync(CreateClient(), await RegisterUserAsync());
        return (CreateAuthenticatedClient(auth.AccessToken), auth.User);
    }

    public const string BootstrapAdminEmail = "admin@example.com";

    /// <summary>Registra un account come farebbe l'amministratore e ne restituisce l'email.</summary>
    public async Task<string> RegisterUserAsync(string? email = null, UserRole role = UserRole.User)
    {
        email ??= $"user-{Guid.NewGuid():N}@example.com";
        using var scope = Services.CreateScope();
        var result = await scope.ServiceProvider.GetRequiredService<UserAdminService>()
            .CreateAsync(new CreateUserRequest(email, null, role));
        Assert.NotNull(result.User);
        return result.User.Email;
    }

    public async Task<AuthResponse> LoginAsync(HttpClient client, string email)
    {
        (await client.PostAsJsonAsync("/api/auth/otp/request", new { email })).EnsureSuccessStatusCode();
        var verify = await client.PostAsJsonAsync("/api/auth/otp/verify", new { email, code = Emails.LastCodeFor(email) });
        verify.EnsureSuccessStatusCode();
        return (await verify.Content.ReadFromJsonAsync<AuthResponse>())!;
    }

    public HttpClient CreateAuthenticatedClient(string accessToken)
    {
        var client = CreateClient();
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", accessToken);
        return client;
    }

    public Task InitializeAsync() => _db.StartAsync();

    async Task IAsyncLifetime.DisposeAsync()
    {
        await base.DisposeAsync();
        await _db.DisposeAsync();
        if (Directory.Exists(StorageRoot))
            Directory.Delete(StorageRoot, recursive: true);
    }
}

public partial class FakeEmailSender : IEmailSender
{
    private readonly ConcurrentQueue<EmailMessage> _sent = new();

    public IReadOnlyCollection<EmailMessage> Sent => _sent;

    /// <summary>Se vero, simula un server di posta che rifiuta l'invio.</summary>
    public bool Fail { get; set; }

    public Task SendAsync(EmailMessage message, CancellationToken cancellationToken = default)
    {
        if (Fail)
            throw new IOException("SMTP non raggiungibile");
        _sent.Enqueue(message);
        return Task.CompletedTask;
    }

    public string LastCodeFor(string email)
    {
        var message = _sent.Last(m => m.To == email.Trim().ToLowerInvariant());
        return CodeRegex().Match(message.Subject).Value;
    }

    [GeneratedRegex(@"\d{6}")]
    private static partial Regex CodeRegex();
}
