using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.AspNetCore.WebUtilities;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using Microsoft.Extensions.Time.Testing;
using Testcontainers.PostgreSql;
using TravelPlanner.Api.Auth;
using TravelPlanner.Api.Endpoints;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Auth;
using TravelPlanner.Application.Photos;
using TravelPlanner.Application.ExchangeRates;

using TravelPlanner.Application.Weather;
using TravelPlanner.Application.Users;
using TravelPlanner.Domain.Auth;
using TravelPlanner.Domain.Users;
using TravelPlanner.Infrastructure.Push;

namespace TravelPlanner.Tests.Infrastructure;

/// <summary>API reale su Postgres/PostGIS in container, con Authelia e orologio finti.</summary>
public class ApiFactory : WebApplicationFactory<Program>, IAsyncLifetime
{
    private readonly PostgreSqlContainer _db = new PostgreSqlBuilder("postgis/postgis:17-3.6")
        .Build();

    public FakeOidcProvider Oidc { get; } = new();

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
        builder.UseSetting("Oidc:Authority", FakeOidcProvider.Issuer);
        builder.UseSetting("Oidc:ClientId", FakeOidcProvider.ClientId);
        builder.UseSetting("Oidc:ClientSecret", FakeOidcProvider.ClientSecret);
        builder.UseSetting("Oidc:RedirectUri", "http://localhost/api/auth/oidc/callback");
        builder.UseSetting("Oidc:WebAppUrl", WebAppUrl);
        builder.UseSetting("Oidc:UsersAdminUrl", "https://utenti.test");
        builder.UseSetting("Storage:RootPath", StorageRoot);
        builder.UseSetting("Attachments:MaxBytes", MaxAttachmentBytes.ToString());
        builder.UseSetting("Photos:Enabled", "true");
        builder.UseSetting("Photos:PublicUrl", "https://foto.example");
        // Notifiche push verso Google e un browser finti (FakePushService).
        Directory.CreateDirectory(StorageRoot);
        var googleServices = Path.Combine(StorageRoot, "google-services.json");
        File.WriteAllText(googleServices, FakePushService.GoogleServicesJson("io.github.denisferrero.travelplanner"));
        builder.UseSetting("Push:FcmServiceAccount", Push.ServiceAccountJson);
        builder.UseSetting("Push:FcmAppFile", googleServices);
        builder.UseSetting("Push:FcmTokenUrl", FakePushService.TokenUrl);
        builder.UseSetting("Push:FcmApiUrl", FakePushService.FcmUrl);
        builder.UseSetting("Push:AllowLocalEndpoints", "true");
        builder.ConfigureTestServices(services =>
        {
            services.AddHttpClient(OidcClient.HttpClientName).ConfigurePrimaryHttpMessageHandler(() => Oidc);
            services.AddHttpClient(PushTransport.HttpClientName).ConfigurePrimaryHttpMessageHandler(() => Push);
            services.RemoveAll<TimeProvider>();
            services.AddSingleton<TimeProvider>(Clock);
            services.RemoveAll<IGeocodingService>();
            services.AddSingleton<IGeocodingService>(Geocoding);
            services.RemoveAll<IWeatherProvider>();
            services.AddSingleton<IWeatherProvider>(Weather);
            services.RemoveAll<IPhotoLibrary>();
            services.AddSingleton<IPhotoLibrary>(Photos);
            services.RemoveAll<IMediaMetadataReader>();
            services.AddSingleton<IMediaMetadataReader>(Photos);
            services.RemoveAll<IEcbRatesSource>();
            services.AddSingleton<IEcbRatesSource>(ExchangeRates);
        });
    }

    public FakeGeocodingService Geocoding { get; } = new();

    public FakePushService Push { get; } = new();

    public FakeWeatherProvider Weather { get; } = new();

    public FakePhotoLibrary Photos { get; } = new();

    public FakeEcbRatesSource ExchangeRates => _exchangeRates ??= new FakeEcbRatesSource(Clock);

    private FakeEcbRatesSource? _exchangeRates;

    public const string WebAppUrl = "https://app.test";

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

    /// <summary>
    /// Crea direttamente nel database un account come quello nato da un accesso con Authelia (gruppi già verificati)
    /// e ne restituisce l'email. Il flusso OpenID Connect completo è in <see cref="OidcLoginAsync"/>.
    /// </summary>
    public async Task<string> RegisterUserAsync(string? email = null, UserRole role = UserRole.User)
    {
        email = (email ?? $"user-{Guid.NewGuid():N}@example.com").Trim().ToLowerInvariant();
        using var scope = Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<IAppDbContext>();
        db.Users.Add(new User
        {
            Email = email,
            DisplayName = email.Split('@')[0],
            Role = role,
            ExternalSubject = $"sub-{Guid.NewGuid():N}",
            CreatedAt = Clock.GetUtcNow(),
            IdentityCheckedAt = Clock.GetUtcNow(),
        });
        await db.SaveChangesAsync();
        return email;
    }

    /// <summary>Sessione per un account esistente, scritta direttamente nel database (senza passare da Authelia).</summary>
    public async Task<AuthResponse> LoginAsync(HttpClient client, string email)
    {
        using var scope = Services.CreateScope();
        var normalized = email.Trim().ToLowerInvariant();
        var db = scope.ServiceProvider.GetRequiredService<IAppDbContext>();
        var user = await db.Users.SingleAsync(u => u.Email == normalized);
        var token = $"test-{Guid.NewGuid():N}";
        var session = new RefreshToken
        {
            User = user,
            TokenHash = scope.ServiceProvider.GetRequiredService<ISecretHasher>().Hash(token),
            CreatedAt = Clock.GetUtcNow(),
            ExpiresAt = Clock.GetUtcNow().AddDays(30),
            Device = "test",
            SessionId = Guid.CreateVersion7(),
        };
        db.RefreshTokens.Add(session);
        await db.SaveChangesAsync();
        var access = scope.ServiceProvider.GetRequiredService<IAccessTokenIssuer>().Issue(user, session.SessionId);
        return new AuthResponse(access.Token, access.ExpiresAt, token, session.ExpiresAt, user.ToDto());
    }

    /// <summary>Client che non segue i redirect: per vedere dove l'API rimanda il browser.</summary>
    public HttpClient CreateBrowser() => CreateClient(new WebApplicationFactoryClientOptions { AllowAutoRedirect = false });

    /// <summary>Verificatore che l'app tiene per sé durante l'accesso dei test (da presentare a /oidc/exchange).</summary>
    public const string LoginVerifier = "verificatore-di-prova-dell-app-0123456789abcdefghij";

    /// <summary>Challenge di <see cref="LoginVerifier"/>, mandata a /oidc/start.</summary>
    public static string LoginChallenge(string verifier = LoginVerifier) =>
        System.Buffers.Text.Base64Url.EncodeToString(System.Security.Cryptography.SHA256.HashData(System.Text.Encoding.UTF8.GetBytes(verifier)));

    /// <summary>Indirizzo di /oidc/start come lo apre l'app, con la challenge di <paramref name="verifier"/>.</summary>
    public static string StartUrl(string? target = null, string? returnUrl = null, string verifier = LoginVerifier) =>
        QueryHelpers.AddQueryString("/api/auth/oidc/start", new Dictionary<string, string?>
        {
            ["target"] = target,
            ["returnUrl"] = returnUrl,
            ["challenge"] = LoginChallenge(verifier),
        }.Where(p => p.Value is not null));

    /// <summary>
    /// Accesso completo come dal browser: /oidc/start, pagina di Authelia (finta), /oidc/callback. Restituisce
    /// l'indirizzo a cui l'API rimanda l'app, con "login_code" o "login_error". Il codice si scambia con
    /// <see cref="LoginVerifier"/> (o con <paramref name="verifier"/>).
    /// </summary>
    public async Task<Uri> OidcLoginAsync(OidcUser user, string target = "web", string? returnUrl = null, string verifier = LoginVerifier)
    {
        var browser = CreateBrowser();
        var start = await browser.GetAsync(StartUrl(target, returnUrl, verifier));
        Assert.Equal(HttpStatusCode.Redirect, start.StatusCode);
        var callback = await browser.GetAsync(Oidc.Authorize(start.Headers.Location!.ToString(), user));
        Assert.Equal(HttpStatusCode.Redirect, callback.StatusCode);
        return callback.Headers.Location!;
    }

    public static string? QueryValue(Uri uri, string name) =>
        QueryHelpers.ParseQuery(uri.Query).TryGetValue(name, out var value) ? value.ToString() : null;

    /// <summary>Accesso completo fino ai token dell'app.</summary>
    public async Task<AuthResponse> OidcSignInAsync(OidcUser user)
    {
        var back = await OidcLoginAsync(user);
        var code = QueryValue(back, "login_code") ?? throw new InvalidOperationException($"Accesso rifiutato: {back}");
        var exchange = await CreateClient().PostAsJsonAsync("/api/auth/oidc/exchange", new { code, verifier = LoginVerifier, device = "test" });
        exchange.EnsureSuccessStatusCode();
        return (await exchange.Content.ReadFromJsonAsync<AuthResponse>())!;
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
