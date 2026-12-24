using System.Collections.Concurrent;
using System.Net;
using System.Net.Http.Json;
using System.Text;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.DependencyInjection;
using TravelPlanner.Api.Status;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Weather;
using TravelPlanner.Domain.Users;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Hosting;

/// <summary>API con tutti i servizi facoltativi configurati, raggiunti tramite <see cref="FakeStatusEndpoints"/>.</summary>
public class StatusApiFactory : ApiFactory
{
    public const string ImmichApiKey = "chiave-segreta-di-immich";

    /// <summary>Dentro la cartella degli allegati, così si cancella con lei alla fine.</summary>
    public string BackupDirectory => Path.Combine(StorageRoot, "backups");
    public string AccessBackupDirectory => Path.Combine(StorageRoot, "access-backups");
    public string DatabaseBackupDirectory => Path.Combine(StorageRoot, "database-backups");

    public FakeStatusEndpoints Endpoints { get; } = new();

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        base.ConfigureWebHost(builder);
        builder.UseSetting("Status:BackupDirectory", BackupDirectory);
        builder.UseSetting("Status:AccessBackupDirectory", AccessBackupDirectory);
        builder.UseSetting("Status:DatabaseBackupDirectory", DatabaseBackupDirectory);
        builder.UseSetting("Status:LldapUrl", "http://lldap.test:17170");
        builder.UseSetting("Status:ProbeTimeout", "00:00:02");
        builder.UseSetting("Status:SlowAfter", "00:00:01");
        builder.UseSetting("Geocoding:FallbackBaseUrl", "https://riserva.photon.test");
        builder.UseSetting("Nearby:OverpassUrl", "https://overpass.test/api/interpreter");
        builder.UseSetting("Photos:ApiKey", ImmichApiKey);
        builder.UseSetting("Photos:BaseUrl", "http://immich.test:2283");
        builder.ConfigureTestServices(services =>
            services.AddHttpClient(SystemStatusService.HttpClientName).ConfigurePrimaryHttpMessageHandler(() => Endpoints));
    }
}

/// <summary>Risponde 200 a tutto (Photon con un elenco vuoto); per host si possono simulare errori e lentezze.</summary>
public class FakeStatusEndpoints : HttpMessageHandler
{
    public ConcurrentDictionary<string, HttpStatusCode> Failing { get; } = new();

    public ConcurrentDictionary<string, TimeSpan> Delays { get; } = new();

    public ConcurrentBag<string> Requests { get; } = [];

    protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
    {
        var host = request.RequestUri!.Host;
        Requests.Add($"{request.Method} {request.RequestUri}");
        if (Delays.TryGetValue(host, out var delay))
            await Task.Delay(delay, cancellationToken);
        if (Failing.TryGetValue(host, out var code))
            return new HttpResponseMessage(code);
        var body = request.RequestUri.AbsolutePath.EndsWith("/api", StringComparison.Ordinal) ? """{"type":"FeatureCollection","features":[]}""" : "{}";
        return new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent(body, Encoding.UTF8, "application/json") };
    }
}

public class SystemStatusTests(StatusApiFactory factory) : IClassFixture<StatusApiFactory>
{
    private async Task<HttpClient> AdminAsync()
    {
        var admin = await factory.LoginAsync(factory.CreateClient(), await factory.RegisterUserAsync(role: UserRole.Admin));
        return factory.CreateAuthenticatedClient(admin.AccessToken);
    }

    private static async Task<SystemStatusDto> StatusAsync(HttpClient admin)
    {
        var response = await admin.GetAsync("/api/admin/status?refresh=true");
        Assert.True(response.IsSuccessStatusCode, await response.Content.ReadAsStringAsync());
        return (await response.Content.ReadFromJsonAsync<SystemStatusDto>(ApiJson.Options))!;
    }

    private static StatusItemDto Item(SystemStatusDto status, string key) => Assert.Single(status.Items, i => i.Key == key);

    private static string? Fact(StatusItemDto item, string key) => item.Facts.SingleOrDefault(f => f.Key == key)?.Value;

    [Fact]
    public async Task OnlyAdminsSeeTheStatus()
    {
        var user = await factory.LoginAsync(factory.CreateClient(), await factory.RegisterUserAsync());

        Assert.Equal(HttpStatusCode.Unauthorized, (await factory.CreateClient().GetAsync("/api/admin/status")).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await factory.CreateAuthenticatedClient(user.AccessToken).GetAsync("/api/admin/status")).StatusCode);
    }

    [Fact]
    public async Task ListsEveryServiceInOrder_WithoutSecrets()
    {
        var admin = await AdminAsync();

        var response = await admin.GetAsync("/api/admin/status?refresh=true");
        var json = await response.Content.ReadAsStringAsync();
        var status = (await response.Content.ReadFromJsonAsync<SystemStatusDto>(ApiJson.Options))!;

        Assert.Equal(
            ["api", "database", "storage", "databaseBackup", "backup", "authelia", "lldap", "users", "accessBackup", "valhalla", "otp", "photon",
                "photonFallback", "overpass", "weather", "exchangeRates", "immich", "rainJob", "folderJob", "ratesJob", "debtJob",
                "cleanupJob"],
            status.Items.Select(i => i.Key));
        Assert.DoesNotContain(StatusApiFactory.ImmichApiKey, json);
        Assert.DoesNotContain(FakeOidcProvider.ClientSecret, json);

        var database = Item(status, "database");
        Assert.NotEqual(StatusLevel.Error, database.Level);
        Assert.Equal("0", Fact(database, "pendingMigrations"));
        Assert.StartsWith("3.", Fact(database, "postgis"));
        Assert.NotNull(Fact(database, "lastMigration"));

        var authelia = Item(status, "authelia");
        Assert.Equal((StatusLevel.Ok, StatusStates.Working), (authelia.Level, authelia.State));
        Assert.Equal(FakeOidcProvider.Issuer, Fact(authelia, "url"));

        Assert.Equal(StatusLevel.Ok, Item(status, "lldap").Level);
        Assert.Contains("GET http://lldap.test:17170/health", factory.Endpoints.Requests);
        Assert.Equal(StatusLevel.Ok, Item(status, "photon").Level);
        Assert.Equal(StatusLevel.Ok, Item(status, "photonFallback").Level);
        Assert.Equal(StatusLevel.Ok, Item(status, "overpass").Level);
        Assert.Equal(StatusLevel.Ok, Item(status, "weather").Level);
        Assert.Equal(StatusLevel.Ok, Item(status, "exchangeRates").Level);
        Assert.Equal((StatusLevel.Off, StatusStates.Disabled), (Item(status, "valhalla").Level, Item(status, "valhalla").State));
        Assert.Equal(StatusLevel.Off, Item(status, "otp").Level);

        var immich = Item(status, "immich");
        Assert.Equal(StatusLevel.Ok, immich.Level);
        Assert.Equal("3.4.2", Fact(immich, "version"));
        Assert.Equal("false", Fact(immich, "serviceUserAdmin"));
        Assert.Equal("https://foto.example", Fact(immich, "url"));

        var storage = Item(status, "storage");
        Assert.NotNull(Fact(storage, "free"));
        Assert.NotNull(Fact(storage, "files"));

        Assert.Equal(StatusGroup.Jobs, Item(status, "rainJob").Group);
        Assert.Contains(Item(status, "api").Facts, f => f.Key == "version");
    }

    [Fact]
    public async Task ServicesThatDoNotAnswer_AreRedOrYellow()
    {
        var admin = await AdminAsync();
        factory.Endpoints.Failing["api.open-meteo.com"] = HttpStatusCode.ServiceUnavailable;
        factory.Endpoints.Failing["riserva.photon.test"] = HttpStatusCode.BadGateway;
        factory.Endpoints.Delays["photon.komoot.io"] = TimeSpan.FromSeconds(1.3);
        factory.Endpoints.Delays["www.ecb.europa.eu"] = TimeSpan.FromSeconds(10);
        factory.Photos.Fail = true;
        try
        {
            var status = await StatusAsync(admin);

            var weather = Item(status, "weather");
            Assert.Equal((StatusLevel.Error, StatusStates.HttpError, "HTTP 503"), (weather.Level, weather.State, weather.Error));
            // La riserva di Photon non blocca la ricerca: solo giallo.
            Assert.Equal((StatusLevel.Warning, StatusStates.HttpError), (Item(status, "photonFallback").Level, Item(status, "photonFallback").State));
            Assert.Equal((StatusLevel.Warning, StatusStates.Slow), (Item(status, "photon").Level, Item(status, "photon").State));
            Assert.Equal((StatusLevel.Error, StatusStates.Timeout), (Item(status, "exchangeRates").Level, Item(status, "exchangeRates").State));
            Assert.Equal((StatusLevel.Error, StatusStates.Unreachable), (Item(status, "immich").Level, Item(status, "immich").State));
            Assert.Equal(StatusLevel.Error, status.Overall);
        }
        finally
        {
            factory.Endpoints.Failing.Clear();
            factory.Endpoints.Delays.Clear();
            factory.Photos.Fail = false;
        }
    }

    [Fact]
    public async Task WithoutRefresh_TheLastCheckIsReused()
    {
        var admin = await AdminAsync();
        var first = await StatusAsync(admin);

        var again = (await admin.GetFromJsonAsync<SystemStatusDto>("/api/admin/status", ApiJson.Options))!;
        var refreshed = await StatusAsync(admin);

        Assert.Equal(first.CheckedAt, again.CheckedAt);
        Assert.Equal(first.Items.Count, refreshed.Items.Count);
    }

    /// <summary>Cartella chiusa all'API (umask stretto sul server): una voce rossa, non tutta la pagina in errore.</summary>
    [Fact]
    public async Task Backup_UnreadableDirectory_IsOneRedItem()
    {
        var closed = Path.Combine(factory.StorageRoot, "closed-backups");
        Directory.CreateDirectory(closed);
        using var configured = factory.WithWebHostBuilder(b => b.UseSetting("Status:BackupDirectory", closed));
        SetClosed(closed, true);
        try
        {
            // Chi può leggere tutto (root) non vede la cartella chiusa: non c'è niente da provare.
            try { _ = Directory.GetFiles(closed); return; }
            catch (UnauthorizedAccessException) { }

            var admin = await AdminAsync();
            var client = configured.CreateClient();
            client.DefaultRequestHeaders.Authorization = admin.DefaultRequestHeaders.Authorization;
            var status = await StatusAsync(client);
            var item = Item(status, "backup");
            Assert.Equal((StatusLevel.Error, StatusStates.BackupMissing), (item.Level, item.State));
            Assert.NotNull(item.Error);
            Assert.True(status.Items.Count > 5);
        }
        finally { SetClosed(closed, false); }
    }

    private static void SetClosed(string directory, bool closed)
    {
        if (!OperatingSystem.IsWindows())
        {
            File.SetUnixFileMode(directory, closed ? UnixFileMode.None : UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute);
            return;
        }
        var rule = new System.Security.AccessControl.FileSystemAccessRule(Environment.UserDomainName + "\\" + Environment.UserName,
            System.Security.AccessControl.FileSystemRights.ListDirectory, System.Security.AccessControl.AccessControlType.Deny);
        var info = new DirectoryInfo(directory);
        var security = info.GetAccessControl();
        if (closed) security.AddAccessRule(rule); else security.RemoveAccessRule(rule);
        info.SetAccessControl(security);
    }

    [Fact]
    public async Task Backup_AgeAndFailures()
    {
        var admin = await AdminAsync();
        Directory.CreateDirectory(factory.BackupDirectory);
        foreach (var file in Directory.GetFiles(factory.BackupDirectory))
            File.Delete(file);

        var missing = Item(await StatusAsync(admin), "backup");
        Assert.Equal((StatusLevel.Error, StatusStates.BackupMissing), (missing.Level, missing.State));

        var now = factory.Clock.GetUtcNow();
        void Write(string stamp, TimeSpan age)
        {
            var path = Path.Combine(factory.BackupDirectory, $"attachments-{stamp}.tar.gz");
            File.WriteAllBytes(path, new byte[2000]);
            File.SetLastWriteTimeUtc(path, (now - age).UtcDateTime);
        }

        // Solo gli allegati: il database lo salva homelab-edge (DatabaseBackup_ReadsTheEdgeStatusFiles).
        Write("20261130-030000", TimeSpan.FromHours(27));
        Write("20261201-030000", TimeSpan.FromHours(3));
        var fresh = Item(await StatusAsync(admin), "backup");
        Assert.Equal((StatusLevel.Ok, StatusStates.Working), (fresh.Level, fresh.State));
        Assert.Equal("2000", Fact(fresh, "backupSize"));
        Assert.Equal("2", Fact(fresh, "backups"));

        File.SetLastWriteTimeUtc(Path.Combine(factory.BackupDirectory, "attachments-20261201-030000.tar.gz"), (now - TimeSpan.FromHours(30)).UtcDateTime);
        var old = Item(await StatusAsync(admin), "backup");
        Assert.Equal((StatusLevel.Warning, StatusStates.BackupOld), (old.Level, old.State));

        // backup.sh scrive l'esito: un errore dopo l'ultimo backup riuscito è rosso, con il messaggio.
        await File.WriteAllTextAsync(Path.Combine(factory.BackupDirectory, SystemStatusService.BackupStatusFile),
            $$"""{"time":"{{now:yyyy-MM-ddTHH:mm:sszzz}}","ok":false,"error":"tar: disco pieno"}""");
        var failed = Item(await StatusAsync(admin), "backup");
        Assert.Equal((StatusLevel.Error, StatusStates.BackupFailed, "tar: disco pieno"), (failed.Level, failed.State, failed.Error));
    }

    [Fact]
    public async Task DatabaseBackup_ReadsTheEdgeStatusFiles()
    {
        var admin = await AdminAsync();
        var directory = factory.DatabaseBackupDirectory;
        if (Directory.Exists(directory))
            Directory.Delete(directory, recursive: true);

        var absent = Item(await StatusAsync(admin), "databaseBackup");
        Assert.Equal((StatusGroup.Server, StatusLevel.Error, StatusStates.BackupMissing), (absent.Group, absent.Level, absent.State));

        // Cartella di homelab-edge senza ancora un backup (prima notte).
        Directory.CreateDirectory(Path.Combine(directory, "daily"));
        var missing = Item(await StatusAsync(admin), "databaseBackup");
        Assert.Equal((StatusLevel.Error, StatusStates.BackupMissing), (missing.Level, missing.State));

        var now = factory.Clock.GetUtcNow();
        async Task Status(string file, TimeSpan age, bool ok, string? error = null, string extra = "") =>
            await File.WriteAllTextAsync(Path.Combine(directory, file),
                $$"""{"time":"{{now - age:yyyy-MM-ddTHH:mm:sszzz}}","ok":{{(ok ? "true" : "false")}},"error":{{(error is null ? "null" : $"\"{error}\"")}}{{extra}}}""");

        File.WriteAllBytes(Path.Combine(directory, "daily", "travelplanner-20261201-033000.dump"), new byte[10]);
        File.WriteAllBytes(Path.Combine(directory, "daily", "travelplanner-20261130-033000.dump"), new byte[10]);
        await Status(SystemStatusService.BackupStatusFile, TimeSpan.FromHours(2), true, extra: ""","file":"daily/travelplanner-20261201-033000.dump","bytes":4096""");
        var fresh = Item(await StatusAsync(admin), "databaseBackup");
        Assert.Equal((StatusLevel.Ok, StatusStates.Working), (fresh.Level, fresh.State));
        Assert.Equal(("4096", "2", null), (Fact(fresh, "backupSize"), Fact(fresh, "backups"), Fact(fresh, "lastCheck")));

        // Controllo di integrità settimanale: vecchio = giallo, non riuscito = rosso con il messaggio.
        await Status(SystemStatusService.IntegrityStatusFile, TimeSpan.FromDays(9), true);
        var late = Item(await StatusAsync(admin), "databaseBackup");
        Assert.Equal((StatusLevel.Warning, StatusStates.IntegrityOld), (late.Level, late.State));
        Assert.NotNull(Fact(late, "lastCheck"));

        await Status(SystemStatusService.IntegrityStatusFile, TimeSpan.FromDays(1), false, "pg_amcheck: indice rovinato");
        var broken = Item(await StatusAsync(admin), "databaseBackup");
        Assert.Equal((StatusLevel.Error, StatusStates.IntegrityFailed, "pg_amcheck: indice rovinato"), (broken.Level, broken.State, broken.Error));

        await Status(SystemStatusService.IntegrityStatusFile, TimeSpan.FromDays(1), true);
        await Status(SystemStatusService.BackupStatusFile, TimeSpan.FromHours(30), true, extra: ""","file":"daily/travelplanner-20261201-033000.dump","bytes":4096""");
        var old = Item(await StatusAsync(admin), "databaseBackup");
        Assert.Equal((StatusLevel.Warning, StatusStates.BackupOld), (old.Level, old.State));

        await Status(SystemStatusService.BackupStatusFile, TimeSpan.FromHours(1), false, "pg_dump: connessione rifiutata", ""","file":null,"bytes":null""");
        var failed = Item(await StatusAsync(admin), "databaseBackup");
        Assert.Equal((StatusLevel.Error, StatusStates.BackupFailed, "pg_dump: connessione rifiutata"), (failed.Level, failed.State, failed.Error));
        Assert.Null(Fact(failed, "lastBackup"));
    }

    [Fact]
    public async Task AccessBackup_ReadsTheEdgeKitArchives()
    {
        var admin = await AdminAsync();
        Directory.CreateDirectory(factory.AccessBackupDirectory);
        foreach (var file in Directory.GetFiles(factory.AccessBackupDirectory))
            File.Delete(file);

        var missing = Item(await StatusAsync(admin), "accessBackup");
        Assert.Equal((StatusGroup.Access, StatusLevel.Error, StatusStates.BackupMissing), (missing.Group, missing.Level, missing.State));

        // Il backup del kit di homelab-edge: edge-<data>.tar.gz e lo stesso last-backup.json di backup.sh.
        var now = factory.Clock.GetUtcNow();
        var path = Path.Combine(factory.AccessBackupDirectory, "edge-20261201-030000.tar.gz");
        File.WriteAllBytes(path, new byte[500]);
        File.SetLastWriteTimeUtc(path, (now - TimeSpan.FromHours(2)).UtcDateTime);
        var fresh = Item(await StatusAsync(admin), "accessBackup");
        Assert.Equal((StatusLevel.Ok, StatusStates.Working), (fresh.Level, fresh.State));
        Assert.Equal(("500", "1"), (Fact(fresh, "backupSize"), Fact(fresh, "backups")));

        await File.WriteAllTextAsync(Path.Combine(factory.AccessBackupDirectory, SystemStatusService.BackupStatusFile),
            $$"""{"time":"{{now:yyyy-MM-ddTHH:mm:sszzz}}","ok":false,"error":"lldap: database bloccato"}""");
        var failed = Item(await StatusAsync(admin), "accessBackup");
        Assert.Equal((StatusLevel.Error, StatusStates.BackupFailed, "lldap: database bloccato"), (failed.Level, failed.State, failed.Error));
    }

    [Fact]
    public async Task Jobs_ShowTheLastRunAndTheLastError()
    {
        var admin = await AdminAsync();
        using (var scope = factory.Services.CreateScope())
            await scope.ServiceProvider.GetRequiredService<RainAlertService>().CheckAsync();
        factory.Services.GetRequiredService<BackgroundJobMonitor>().Report(BackgroundJob.TripFolders, 2, "Immich non raggiungibile", 7);

        var status = await StatusAsync(admin);

        var rain = Item(status, "rainJob");
        Assert.Equal((StatusLevel.Ok, StatusStates.Working), (rain.Level, rain.State));
        Assert.NotNull(Fact(rain, "lastRun"));
        Assert.Equal("1800", Fact(rain, "interval"));
        var folders = Item(status, "folderJob");
        Assert.Equal((StatusLevel.Warning, StatusStates.JobFailed, "Immich non raggiungibile"), (folders.Level, folders.State, folders.Error));
        Assert.Equal("2", Fact(folders, "failures"));
        Assert.Equal("7", Fact(folders, "tripsChecked"));
        Assert.Equal("0", Fact(folders, "queue"));
    }

    [Fact]
    public async Task Users_CountsAccountsAndSessions()
    {
        var admin = await AdminAsync();
        var blocked = await factory.LoginAsync(factory.CreateClient(), await factory.RegisterUserAsync());
        await admin.PatchAsJsonAsync($"/api/admin/users/{blocked.User.Id}", new { isActive = false });

        var users = Item(await StatusAsync(admin), "users");

        Assert.Equal(StatusStates.Info, users.State);
        Assert.True(int.Parse(Fact(users, "accounts")!) >= 2);
        Assert.True(int.Parse(Fact(users, "blocked")!) >= 1);
        Assert.True(int.Parse(Fact(users, "sessions")!) >= 1);
    }

    [Theory]
    [InlineData(50, 100, StatusLevel.Ok, "working")]
    [InlineData(8, 100, StatusLevel.Warning, "diskLow")]
    [InlineData(2, 100, StatusLevel.Error, "diskCritical")]
    // Disco grande quasi pieno: 2% ma 19 GB liberi, solo giallo.
    [InlineData(19, 988, StatusLevel.Warning, "diskLow")]
    [InlineData(1.5, 20, StatusLevel.Warning, "diskLow")]
    [InlineData(0.5, 4, StatusLevel.Error, "diskCritical")]
    public void Disk_LevelsByPercentAndGigabytes(double freeGb, double totalGb, StatusLevel level, string state)
    {
        const double gb = 1024L * 1024 * 1024;
        var space = new TravelPlanner.Application.Abstractions.StorageSpace((long)(freeGb * gb), (long)(totalGb * gb));
        Assert.Equal((level, state), SystemStatusService.DiskLevel(space, new StatusOptions()));
        Assert.Equal((StatusLevel.Warning, StatusStates.SpaceUnknown), SystemStatusService.DiskLevel(null, new StatusOptions()));
    }

    [Theory]
    [InlineData("https://utente:password@foto.example:8443/api/?key=segreto#x", "https://foto.example:8443/api")]
    [InlineData("http://photon:2322/", "http://photon:2322")]
    [InlineData("non un indirizzo", "")]
    public void Display_RemovesCredentialsAndQuery(string url, string expected) => Assert.Equal(expected, SystemStatusService.Display(url));
}
