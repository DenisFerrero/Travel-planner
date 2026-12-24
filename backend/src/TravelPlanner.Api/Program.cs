using System.Text.Json.Serialization;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Diagnostics.HealthChecks;
using Microsoft.AspNetCore.HttpOverrides;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using Microsoft.IdentityModel.Tokens;
using TravelPlanner.Api;
using TravelPlanner.Api.Auth;
using TravelPlanner.Api.Endpoints;
using TravelPlanner.Api.Localization;
using TravelPlanner.Api.Realtime;
using TravelPlanner.Api.Status;
using TravelPlanner.Application;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Auth;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Realtime;
using TravelPlanner.Infrastructure;
using TravelPlanner.Infrastructure.Persistence;

var builder = WebApplication.CreateBuilder(args);

// Segreti dai file montati (Jwt:SigningKeyFile, Database:PasswordFile...): prima dei controlli di produzione.
var secretValues = SecretFiles.Read(builder.Configuration);
builder.Configuration.AddInMemoryCollection(secretValues);

if (builder.Environment.IsProduction())
{
    ProductionChecks.Ensure(builder.Configuration);
    // Una riga JSON per evento: la leggono `docker compose logs` e qualunque raccoglitore di log.
    builder.Logging.ClearProviders();
    builder.Logging.AddJsonConsole(options =>
    {
        options.UseUtcTimestamp = true;
        options.TimestampFormat = "yyyy-MM-ddTHH:mm:ss.fffZ";
    });
}

builder.Services.AddOpenApi();
builder.Services.AddTravelPlannerLocalization();
// Senza, fuori dallo sviluppo una richiesta malformata riceve un 400 vuoto: così passa dal gestore delle eccezioni.
builder.Services.Configure<Microsoft.AspNetCore.Routing.RouteHandlerOptions>(o => o.ThrowOnBadRequest = true);
builder.Services.AddApplication(builder.Configuration);
builder.Services.AddInfrastructure(builder.Configuration);

var jwtOptions = builder.Configuration.GetSection(JwtOptions.SectionName).Get<JwtOptions>() ?? new JwtOptions();
builder.Services.Configure<JwtOptions>(builder.Configuration.GetSection(JwtOptions.SectionName));
builder.Services.Configure<BasemapOptions>(builder.Configuration.GetSection(BasemapOptions.SectionName));
builder.Services.Configure<RegionOptions>(builder.Configuration.GetSection(RegionOptions.SectionName));
builder.Services.AddSingleton<IAccessTokenIssuer, JwtAccessTokenIssuer>();
// Il blocco deve durare almeno quanto l'ultimo token emesso.
builder.Services.AddSingleton(services =>
{
    var tokens = services.GetRequiredService<IOptions<JwtOptions>>().Value.AccessTokenLifetime + TimeSpan.FromMinutes(5);
    return new RevokedUsers(services.GetRequiredService<TimeProvider>()) { Memory = tokens > TimeSpan.FromHours(1) ? tokens : TimeSpan.FromHours(1) };
});
builder.Services.AddOidcClient(builder.Configuration, builder.Environment.ContentRootPath);
builder.Services.AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
    .AddJwtBearer(options =>
    {
        options.MapInboundClaims = false;
        options.TokenValidationParameters = new TokenValidationParameters
        {
            ValidIssuer = jwtOptions.Issuer,
            ValidAudience = jwtOptions.Audience,
            IssuerSigningKey = jwtOptions.GetSecurityKey(),
            ClockSkew = TimeSpan.FromSeconds(30),
        };
        // I WebSocket del browser non mandano intestazioni: il token arriva nella query della connessione all'hub.
        options.Events = new JwtBearerEvents
        {
            OnMessageReceived = context =>
            {
                var token = context.Request.Query["access_token"];
                if (!string.IsNullOrEmpty(token) && context.HttpContext.Request.Path.StartsWithSegments("/hubs"))
                    context.Token = token;
                return Task.CompletedTask;
            },
            // Account bloccato o eliminato: il suo access token smette di valere subito, non alla scadenza.
            OnTokenValidated = context =>
            {
                if (context.Principal is { } principal
                    && context.HttpContext.RequestServices.GetRequiredService<RevokedUsers>().IsRevoked(principal.GetUserId()))
                    context.Fail("Account bloccato o eliminato.");
                return Task.CompletedTask;
            },
        };
    });
builder.Services.AddTravelPlannerAuthorization();
builder.Services.AddSignalR().AddJsonProtocol(options => options.PayloadSerializerOptions.Converters.Add(new JsonStringEnumConverter()));
builder.Services.AddSingleton<PresenceTracker>();
builder.Services.AddSingleton<HubConnections>();
builder.Services.AddSingleton<ITripNotifier, SignalRTripNotifier>();
// Account bloccati ricaricati all'avvio (anche nei test).
builder.Services.AddHostedService<RevokedUsersLoader>();
// Notifiche push: anche nei test, che le ricevono da servizi push finti.
builder.Services.AddHostedService<PushWorker>();
// Nei test gli avvisi di pioggia si controllano chiamando il servizio, con l'orologio finto; le cartelle dei viaggi
// si riallineano chiamando TripFolderService, i promemoria dei conti chiamando DebtReminderService, la pulizia dei dati
// chiamando DataRetentionService.
if (!builder.Environment.IsEnvironment("Testing"))
{
    builder.Services.AddHostedService<RainAlertWorker>();
    builder.Services.AddHostedService<DebtReminderWorker>();
    builder.Services.AddHostedService<DataRetentionWorker>();
    builder.Services.AddHostedService<TripFolderWorker>();
}
builder.Services.ConfigureHttpJsonOptions(options =>
{
    options.SerializerOptions.Converters.Add(new JsonStringEnumConverter());
    options.SerializerOptions.Converters.Add(new PrintableStringConverter());
    options.SerializerOptions.TypeInfoResolver = JsonLists.RejectNullElements(options.SerializerOptions.TypeInfoResolver);
});
builder.Services.AddTravelPlannerRateLimiting(builder.Configuration);
// In produzione (ASPNETCORE_FORWARDEDHEADERS_ENABLED) le richieste passano da Traefik e poi da Caddy, che scrive in
// X-Forwarded-For solo il client vero (limiti sulle richieste di accesso). Gli si crede solo se arriva dalla rete
// interna del progetto (Proxy:TrustedNetworks nel compose): un altro container del server potrebbe scrivere qualsiasi
// indirizzo. Senza l'impostazione valgono tutti gli indirizzi privati.
builder.Services.Configure<ForwardedHeadersOptions>(options =>
{
    options.ForwardLimit = null;
    options.KnownProxies.Clear();
    options.KnownIPNetworks.Clear();
    var trusted = builder.Configuration["Proxy:TrustedNetworks"] is { Length: > 0 } configured
        ? configured
        : "10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16, 127.0.0.0/8, ::1/128, fc00::/7";
    foreach (var network in trusted.Split([',', ' '], StringSplitOptions.RemoveEmptyEntries))
        options.KnownIPNetworks.Add(System.Net.IPNetwork.Parse(network));
});
// Pagina Stato del sistema: ogni controllo ha la sua attesa massima (Status:ProbeTimeout), il client solo un limite di sicurezza.
builder.Services.Configure<StatusOptions>(builder.Configuration.GetSection(StatusOptions.SectionName));
builder.Services.AddHttpClient(SystemStatusService.HttpClientName, client =>
{
    client.Timeout = TimeSpan.FromSeconds(30);
    client.DefaultRequestHeaders.UserAgent.ParseAdd("TravelPlanner/1.0");
});
builder.Services.AddScoped<SystemStatusService>();

builder.Services.AddCors(options => options.AddDefaultPolicy(policy =>
{
    var allowedOrigins = builder.Configuration.GetSection("Cors:AllowedOrigins").Get<string[]>() ?? [];
    if (builder.Environment.IsDevelopment())
        // Flutter web in sviluppo gira su porte casuali di localhost.
        policy.SetIsOriginAllowed(origin => Uri.TryCreate(origin, UriKind.Absolute, out var uri) && uri.IsLoopback);
    else
        policy.WithOrigins(allowedOrigins);
    policy.AllowAnyHeader().AllowAnyMethod().AllowCredentials();
}));

builder.Services.AddHealthChecks()
    .AddDbContextCheck<AppDbContext>("database")
    // I servizi di percorso non rendono l'API "unhealthy": al massimo "degraded" (si usano le stime).
    .AddCheck<RoutingHealthCheck>("routing");

var app = builder.Build();
// Subito, non al primo uso: il suo orario di avvio dice se un lavoro periodico è in ritardo o non è ancora partito.
app.Services.GetRequiredService<BackgroundJobMonitor>();

if (app.Configuration.GetValue<bool>("Database:MigrateOnStartup"))
{
    using var scope = app.Services.CreateScope();
    await scope.ServiceProvider.GetRequiredService<AppDbContext>().Database.MigrateAsync();
}

if (app.Environment.IsDevelopment())
{
    app.MapOpenApi();
}

// Prima di tutto il resto, per vedere lo stato finale (anche i 500 del gestore delle eccezioni).
app.UseRequestLogging();

// JSON malformato, valori non ammessi o parametri mancanti: 400 con il motivo (vedi ThrowOnBadRequest), non 500.
app.UseExceptionHandler(new ExceptionHandlerOptions
{
    StatusCodeSelector = e => e is BadHttpRequestException bad ? bad.StatusCode : StatusCodes.Status500InternalServerError,
    SuppressDiagnosticsCallback = c => c.Exception is BadHttpRequestException,
});
app.UseTravelPlannerLocalization();
app.UseCors();
app.UseAuthentication();
app.UseAuthorization();
app.UseRateLimiter();
app.UseEditContext();

// Indirizzo che questa versione non conosce (app più nuova del server): si riconosce da "code", così l'app tiene in coda
// la modifica invece di scartarla come se l'elemento non ci fosse più. Non un MapFallback: prenderebbe anche le richieste
// senza corpo verso gli indirizzi che lo accettano (es. l'uscita).
app.Use((http, next) => http.GetEndpoint() is null && http.Request.Path.StartsWithSegments("/api")
    ? Results.Problem(
        title: "Il server non conosce questa funzione: va aggiornato.",
        statusCode: StatusCodes.Status404NotFound,
        extensions: new Dictionary<string, object?> { ["code"] = "unknown-route" }).ExecuteAsync(http)
    : next(http));

app.MapHealthChecks("/health");
// Per orchestratori e monitoraggio: "live" = il processo risponde, "ready" = anche il database è raggiungibile.
app.MapHealthChecks("/health/live", new HealthCheckOptions { Predicate = _ => false });
app.MapHealthChecks("/health/ready", new HealthCheckOptions { Predicate = check => check.Name == "database" });

app.MapGet("/api/version", () => new { name = "TravelPlanner.Api", version = AppVersion.Current.Version })
    .WithName("GetVersion");

app.MapAuthEndpoints();
app.MapMeEndpoints();
app.MapAdminUserEndpoints();
app.MapAdminStatusEndpoints();
app.MapPlaceEndpoints();
app.MapTripEndpoints();
app.MapBudgetEndpoints();
app.MapChecklistEndpoints();
app.MapChecklistTemplateEndpoints();
app.MapDiaryEndpoints();
app.MapProposalEndpoints();
app.MapExportEndpoints();
app.MapCalendarFeedEndpoints();
app.MapWeatherEndpoints();
app.MapPhotoEndpoints();
app.MapNotificationEndpoints();
app.MapPushEndpoints();
app.MapMapEndpoints();
app.MapRegionEndpoints();
// La connessione si chiude alla scadenza dell'access token (l'app si ricollega con uno nuovo): chi è stato bloccato
// o ha perso la sessione non resta collegato. Il blocco dalla pagina Utenti la chiude subito (HubConnections).
app.MapHub<TripHub>("/hubs/trips", options => options.CloseOnAuthenticationExpiration = true);


app.Run();

public partial class Program;
