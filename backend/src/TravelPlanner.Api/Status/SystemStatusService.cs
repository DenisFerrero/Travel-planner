using System.Diagnostics;
using System.Globalization;
using System.Runtime.InteropServices;
using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Options;
using TravelPlanner.Api.Auth;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Auth;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.ExchangeRates;
using TravelPlanner.Application.Photos;
using TravelPlanner.Application.Places;
using TravelPlanner.Application.Routing;
using TravelPlanner.Application.Trips;
using TravelPlanner.Application.Weather;
using TravelPlanner.Infrastructure.Geocoding;
using TravelPlanner.Infrastructure.Persistence;
using TravelPlanner.Infrastructure.Storage;

namespace TravelPlanner.Api.Status;

/// <summary>
/// Pagina "Stato del sistema" per l'amministratore: quali servizi rispondono, spazio su disco, ultimo backup, lavori
/// periodici e account. I controlli partono tutti insieme, ognuno con un'attesa massima breve
/// (<see cref="StatusOptions.ProbeTimeout"/>), e il risultato si riusa per <see cref="StatusOptions.CacheDuration"/>.
/// Nella risposta non finiscono mai segreti: degli indirizzi si mostrano solo schema, host e percorso.
/// </summary>
public class SystemStatusService(
    AppDbContext db,
    IHttpClientFactory httpFactory,
    IStreetRoutingProvider street,
    ITransitRoutingProvider transit,
    RoutingAvailability routing,
    IPhotoLibrary photos,
    IFileStorage storage,
    BackgroundJobMonitor jobs,
    TripFolderQueue folderQueue,
    IMemoryCache cache,
    TimeProvider clock,
    IHostEnvironment environment,
    IOptions<StatusOptions> statusOptions,
    IOptions<OidcOptions> oidcOptions,
    IOptions<RoutingOptions> routingOptions,
    IOptions<GeocodingOptions> geocodingOptions,
    IOptions<NearbyOptions> nearbyOptions,
    IOptions<WeatherOptions> weatherOptions,
    IOptions<ExchangeRateOptions> rateOptions,
    IOptions<PhotosOptions> photoOptions)
{
    public const string HttpClientName = "status";

    /// <summary>
    /// File scritto alla fine di ogni backup, riuscito o no: da infra/backup/backup.sh (allegati), dal kit di homelab-edge
    /// (accesso) e dal backup del database di homelab-edge.
    /// </summary>
    public const string BackupStatusFile = "last-backup.json";

    /// <summary>Esito dell'ultimo controllo di integrità del database (pg_amcheck di homelab-edge, ogni settimana).</summary>
    public const string IntegrityStatusFile = "last-check.json";

    private const string CacheKey = "system-status";

    /// <summary>Margine oltre il doppio dell'intervallo prima di dire che un lavoro periodico è fermo.</summary>
    private static readonly TimeSpan JobGrace = TimeSpan.FromMinutes(2);

    private StatusOptions Options => statusOptions.Value;

    public async Task<SystemStatusDto> GetAsync(bool refresh, CancellationToken ct = default)
    {
        if (!refresh && cache.TryGetValue(CacheKey, out SystemStatusDto? cached) && cached is not null)
            return cached;
        var status = await CheckAsync(ct);
        cache.Set(CacheKey, status, Options.CacheDuration);
        return status;
    }

    private async Task<SystemStatusDto> CheckAsync(CancellationToken ct)
    {
        var now = clock.GetUtcNow();

        // Prima il database (un DbContext fa una query alla volta), poi tutti i servizi esterni insieme.
        var database = await DatabaseAsync(ct);
        var dbUp = database.Level != StatusLevel.Error;
        var users = dbUp ? await UsersAsync(now, ct) : Unknown("users", StatusGroup.Access);
        var lastRates = dbUp && rateOptions.Value.Enabled ? await db.ExchangeRates.MaxAsync(r => (DateOnly?)r.Date, ct) : null;
        var attachments = dbUp ? await db.Attachments.GroupBy(_ => 1).Select(g => new { Count = g.Count(), Bytes = g.Sum(a => a.Size) }).FirstOrDefaultAsync(ct) : null;

        var geocoding = geocodingOptions.Value;
        var routes = routingOptions.Value;
        var probes = await Task.WhenAll(
            AutheliaAsync(ct),
            LldapAsync(ct),
            RoutingAsync("valhalla", RoutingService.Valhalla, routes.Valhalla, street.ProbeAsync, ct),
            RoutingAsync("otp", RoutingService.Transit, routes.Transit, transit.ProbeAsync, ct),
            PhotonAsync("photon", geocoding.PhotonBaseUrl, StatusLevel.Error, ct),
            PhotonAsync("photonFallback", geocoding.FallbackBaseUrl, StatusLevel.Warning, ct),
            OverpassAsync(ct),
            WeatherAsync(ct),
            ExchangeRatesAsync(lastRates, ct),
            ImmichAsync(ct));
        var probe = probes.ToDictionary(p => p.Key);

        var weather = weatherOptions.Value;
        List<StatusItemDto> items =
        [
            Api(),
            database,
            Storage(attachments?.Count ?? 0, attachments?.Bytes ?? 0, dbUp),
            DatabaseBackup(now),
            Backup(now),
            probe["authelia"],
            probe["lldap"],
            users,
            AccessBackup(now),
            probe["valhalla"],
            probe["otp"],
            probe["photon"],
            probe["photonFallback"],
            probe["overpass"],
            probe["weather"],
            probe["exchangeRates"],
            probe["immich"],
            Job("rainJob", BackgroundJob.RainAlerts, weather.Enabled && weather.RainAlerts, weather.RainCheckInterval, "alertsSent", now),
            Job("folderJob", BackgroundJob.TripFolders, true, TripFolderWorker.FullSyncInterval, "tripsChecked", now,
                [new StatusFactDto("queue", folderQueue.Pending.ToString(CultureInfo.InvariantCulture), StatusFactKind.Count)]),
            Job("ratesJob", BackgroundJob.ExchangeRates, rateOptions.Value.Enabled, null, "ratesDays", now),
            Job("debtJob", BackgroundJob.DebtReminders, true, DebtReminderWorker.Interval, "remindersSent", now),
            Job("cleanupJob", BackgroundJob.DataRetention, true, DataRetentionWorker.Interval, "rowsDeleted", now),
        ];
        var overall = items.Where(i => i.Level != StatusLevel.Off).Select(i => i.Level).DefaultIfEmpty(StatusLevel.Ok).Max();
        return new SystemStatusDto(now, overall, items);
    }

    // ---- Server ----

    private StatusItemDto Api()
    {
        var (version, commit) = AppVersion.Current;
        var facts = new List<StatusFactDto> { new("version", version) };
        if (!string.IsNullOrEmpty(commit))
            facts.Add(new("commit", commit.Length > 12 ? commit[..12] : commit));
        facts.Add(new("environment", environment.EnvironmentName));
        facts.Add(new("startedAt", Iso(jobs.StartedAt), StatusFactKind.DateTime));
        facts.Add(new("runtime", RuntimeInformation.FrameworkDescription));
        facts.Add(new("memory", Environment.WorkingSet.ToString(CultureInfo.InvariantCulture), StatusFactKind.Bytes));
        return new StatusItemDto("api", StatusGroup.Server, StatusLevel.Ok, StatusStates.Working, facts);
    }

    private async Task<StatusItemDto> DatabaseAsync(CancellationToken ct)
    {
        var facts = new List<StatusFactDto>();
        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(ct);
        timeout.CancelAfter(Options.ProbeTimeout);
        var watch = Stopwatch.StartNew();
        try
        {
            var server = await Scalar<string>("SELECT current_setting('server_version') AS \"Value\"", timeout.Token);
            var latency = (int)watch.ElapsedMilliseconds;
            facts.Add(new("postgres", server));
            facts.Add(new("postgis", await Scalar<string>("SELECT postgis_lib_version() AS \"Value\"", timeout.Token)));
            facts.Add(new("databaseSize", (await Scalar<long>("SELECT pg_database_size(current_database()) AS \"Value\"", timeout.Token))
                .ToString(CultureInfo.InvariantCulture), StatusFactKind.Bytes));
            var applied = (await db.Database.GetAppliedMigrationsAsync(timeout.Token)).ToList();
            var pending = (await db.Database.GetPendingMigrationsAsync(timeout.Token)).ToList();
            if (applied.Count > 0)
                facts.Add(new("lastMigration", applied[^1]));
            facts.Add(new("pendingMigrations", pending.Count.ToString(CultureInfo.InvariantCulture), StatusFactKind.Count));
            var (level, state) = pending.Count > 0 ? (StatusLevel.Warning, StatusStates.PendingMigrations) : Speed(watch.Elapsed);
            return new StatusItemDto("database", StatusGroup.Server, level, state, facts, latency);
        }
        catch (Exception e) when (!ct.IsCancellationRequested)
        {
            var state = timeout.IsCancellationRequested ? StatusStates.Timeout : StatusStates.Unreachable;
            return new StatusItemDto("database", StatusGroup.Server, StatusLevel.Error, state, facts, Error: Describe(e));
        }
    }

    private Task<T> Scalar<T>(string sql, CancellationToken ct) => db.Database.SqlQueryRaw<T>(sql).SingleAsync(ct);

    private StatusItemDto Storage(int attachmentCount, long attachmentBytes, bool counted)
    {
        var facts = new List<StatusFactDto>();
        var space = storage.Space();
        if (space is not null)
        {
            facts.Add(new("free", space.FreeBytes.ToString(CultureInfo.InvariantCulture), StatusFactKind.Bytes));
            facts.Add(new("total", space.TotalBytes.ToString(CultureInfo.InvariantCulture), StatusFactKind.Bytes));
        }
        if (counted)
        {
            facts.Add(new("files", attachmentCount.ToString(CultureInfo.InvariantCulture), StatusFactKind.Count));
            facts.Add(new("filesSize", attachmentBytes.ToString(CultureInfo.InvariantCulture), StatusFactKind.Bytes));
        }
        var (level, state) = DiskLevel(space, Options);
        return new StatusItemDto("storage", StatusGroup.Server, level, state, facts);
    }

    private const long GiB = 1024L * 1024 * 1024;

    /// <summary>
    /// Rosso sotto <see cref="StatusOptions.DiskErrorPercent"/> se restano anche meno di 10 GB (su un disco grande il 2%
    /// sono ancora molti GB), o comunque sotto 1 GB; giallo sotto <see cref="StatusOptions.DiskWarningPercent"/> o 2 GB.
    /// </summary>
    public static (StatusLevel Level, string State) DiskLevel(StorageSpace? space, StatusOptions options)
    {
        if (space is null || space.TotalBytes <= 0)
            return (StatusLevel.Warning, StatusStates.SpaceUnknown);
        var percent = space.FreeBytes * 100.0 / space.TotalBytes;
        if (space.FreeBytes < GiB || (percent < options.DiskErrorPercent && space.FreeBytes < 10 * GiB))
            return (StatusLevel.Error, StatusStates.DiskCritical);
        return percent < options.DiskWarningPercent || space.FreeBytes < 2 * GiB
            ? (StatusLevel.Warning, StatusStates.DiskLow)
            : (StatusLevel.Ok, StatusStates.Working);
    }

    // Allegati: attachments-<data>.tar.gz. Il database lo salva homelab-edge (DatabaseBackup).
    private StatusItemDto Backup(DateTimeOffset now) =>
        BackupItem("backup", StatusGroup.Server, Options.BackupDirectory, "attachments-", ".tar.gz", now);

    /// <summary>
    /// Backup del database fatto da homelab-edge: i dump stanno in daily/, weekly/ e monthly/ (forse non leggibili da
    /// qui), l'esito in last-backup.json ({time, ok, error, file, bytes}) e quello del controllo di integrità settimanale
    /// in last-check.json ({time, ok, error}).
    /// </summary>
    private StatusItemDto DatabaseBackup(DateTimeOffset now)
    {
        const string key = "databaseBackup";
        var directory = Options.DatabaseBackupDirectory;
        if (string.IsNullOrWhiteSpace(directory))
            return new StatusItemDto(key, StatusGroup.Server, StatusLevel.Off, StatusStates.NotConfigured, []);
        if (!Directory.Exists(directory))
            return new StatusItemDto(key, StatusGroup.Server, StatusLevel.Error, StatusStates.BackupMissing, [], Error: directory);

        var facts = new List<StatusFactDto>();
        var last = ReadStatus<DatabaseBackupStatus>(Path.Combine(directory, BackupStatusFile));
        if (last is { Ok: true })
        {
            facts.Add(new("lastBackup", Iso(last.Time), StatusFactKind.DateTime));
            if (last.Bytes is { } bytes)
                facts.Add(new("backupSize", bytes.ToString(CultureInfo.InvariantCulture), StatusFactKind.Bytes));
        }
        if (CountDumps(directory) is { } count)
            facts.Add(new("backups", count.ToString(CultureInfo.InvariantCulture), StatusFactKind.Count));
        var check = ReadStatus<BackupStatus>(Path.Combine(directory, IntegrityStatusFile));
        if (check is not null)
            facts.Add(new("lastCheck", Iso(check.Time), StatusFactKind.DateTime));
        if (DiskSpace.Of(directory) is { } space)
            facts.Add(new("free", space.FreeBytes.ToString(CultureInfo.InvariantCulture), StatusFactKind.Bytes));

        if (last is null)
            return new StatusItemDto(key, StatusGroup.Server, StatusLevel.Error, StatusStates.BackupMissing, facts);
        if (!last.Ok)
            return new StatusItemDto(key, StatusGroup.Server, StatusLevel.Error, StatusStates.BackupFailed, facts, Error: last.Error);
        if (check is { Ok: false })
            return new StatusItemDto(key, StatusGroup.Server, StatusLevel.Error, StatusStates.IntegrityFailed, facts, Error: check.Error);
        var age = now - last.Time;
        if (age > Options.BackupMaxAge)
            return new StatusItemDto(key, StatusGroup.Server, age > Options.BackupMaxAge * 2 ? StatusLevel.Error : StatusLevel.Warning,
                StatusStates.BackupOld, facts);
        // Il primo controllo arriva entro una settimana dall'installazione: senza file nessun avviso.
        if (check is not null && now - check.Time > Options.IntegrityCheckMaxAge)
            return new StatusItemDto(key, StatusGroup.Server, StatusLevel.Warning, StatusStates.IntegrityOld, facts);
        return new StatusItemDto(key, StatusGroup.Server, StatusLevel.Ok, StatusStates.Working, facts);
    }

    // Dump conservati (giornalieri, settimanali, mensili); null se le cartelle non ci sono o non sono leggibili da qui.
    private static int? CountDumps(string directory)
    {
        try
        {
            var folders = new[] { "daily", "weekly", "monthly" }.Select(f => Path.Combine(directory, f)).Where(Directory.Exists).ToList();
            return folders.Count == 0 ? null : folders.Sum(f => Directory.GetFiles(f, "*.dump").Length);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            return null;
        }
    }

    // Accesso (Authelia e lldap) salvato dal backup del kit di homelab-edge: edge-<data>.tar.gz con lo stesso
    // last-backup.json. Dietro homelab-edge è la sua cartella dei backup (ACCESS_BACKUP_DIR nel compose).
    private StatusItemDto AccessBackup(DateTimeOffset now) =>
        BackupItem("accessBackup", StatusGroup.Access, Options.AccessBackupDirectory, "edge-", ".tar.gz", now);

    private StatusItemDto BackupItem(string key, StatusGroup group, string? directory, string prefix, string suffix, DateTimeOffset now)
    {
        if (string.IsNullOrWhiteSpace(directory))
            return new StatusItemDto(key, group, StatusLevel.Off, StatusStates.NotConfigured, []);
        try
        {
            return ReadBackups(key, group, directory, prefix, suffix, now);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            // Cartella chiusa all'API, o file tolto mentre lo si leggeva: una voce rossa, non tutta la pagina in errore.
            return new StatusItemDto(key, group, StatusLevel.Error, StatusStates.BackupMissing, [], Error: e.Message);
        }
    }

    private StatusItemDto ReadBackups(string key, StatusGroup group, string directory, string prefix, string suffix, DateTimeOffset now)
    {
        if (!Directory.Exists(directory))
            return new StatusItemDto(key, group, StatusLevel.Error, StatusStates.BackupMissing, [], Error: directory);

        var facts = new List<StatusFactDto>();
        var dumps = new DirectoryInfo(directory).GetFiles($"{prefix}*{suffix}").OrderByDescending(f => f.LastWriteTimeUtc).ToList();
        var newest = dumps.FirstOrDefault();
        if (newest is not null)
        {
            facts.Add(new("lastBackup", Iso(newest.LastWriteTimeUtc), StatusFactKind.DateTime));
            // Dimensione di tutti i file con la stessa data (oggi un solo archivio per backup).
            var stamp = newest.Name[prefix.Length..^suffix.Length];
            var size = new DirectoryInfo(directory).GetFiles($"*-{stamp}.*").Where(f => !f.Name.EndsWith(".part", StringComparison.Ordinal)).Sum(f => f.Length);
            facts.Add(new("backupSize", size.ToString(CultureInfo.InvariantCulture), StatusFactKind.Bytes));
        }
        facts.Add(new("backups", dumps.Count.ToString(CultureInfo.InvariantCulture), StatusFactKind.Count));
        if (DiskSpace.Of(directory) is { } space)
            facts.Add(new("free", space.FreeBytes.ToString(CultureInfo.InvariantCulture), StatusFactKind.Bytes));

        var last = ReadBackupStatus(directory);
        if (last is { Ok: false } failed && (newest is null || failed.Time > newest.LastWriteTimeUtc))
            return new StatusItemDto(key, group, StatusLevel.Error, StatusStates.BackupFailed, facts, Error: failed.Error);
        if (newest is null)
            return new StatusItemDto(key, group, StatusLevel.Error, StatusStates.BackupMissing, facts);
        var age = now - new DateTimeOffset(newest.LastWriteTimeUtc, TimeSpan.Zero);
        var (level, state) = age > Options.BackupMaxAge * 2 ? (StatusLevel.Error, StatusStates.BackupOld)
            : age > Options.BackupMaxAge ? (StatusLevel.Warning, StatusStates.BackupOld)
            : (StatusLevel.Ok, StatusStates.Working);
        return new StatusItemDto(key, group, level, state, facts);
    }

    private sealed record BackupStatus(DateTimeOffset Time, bool Ok, string? Error);

    private sealed record DatabaseBackupStatus(DateTimeOffset Time, bool Ok, string? Error, string? File, long? Bytes);

    private static BackupStatus? ReadBackupStatus(string directory) => ReadStatus<BackupStatus>(Path.Combine(directory, BackupStatusFile));

    private static T? ReadStatus<T>(string path) where T : class
    {
        try
        {
            return File.Exists(path) ? JsonSerializer.Deserialize<T>(File.ReadAllText(path), JsonSerializerOptions.Web) : null;
        }
        catch (Exception e) when (e is IOException or JsonException or UnauthorizedAccessException)
        {
            return null;
        }
    }

    // ---- Accesso ----

    private async Task<StatusItemDto> AutheliaAsync(CancellationToken ct)
    {
        var authority = oidcOptions.Value.Authority.TrimEnd('/');
        if (string.IsNullOrWhiteSpace(authority))
            return new StatusItemDto("authelia", StatusGroup.Access, StatusLevel.Error, StatusStates.NotConfigured, []);
        return await ProbeAsync("authelia", StatusGroup.Access, [new("url", Display(authority), StatusFactKind.Url)], async t =>
        {
            using var response = await Send(OidcClient.HttpClientName, HttpMethod.Get, $"{authority}/.well-known/openid-configuration", t);
            using var json = await JsonDocument.ParseAsync(await response.Content.ReadAsStreamAsync(t), cancellationToken: t);
            // Un issuer diverso fa rifiutare tutti i token: l'accesso non funzionerebbe.
            var issuer = json.RootElement.TryGetProperty("issuer", out var value) ? value.GetString() : null;
            if (!string.Equals(issuer?.TrimEnd('/'), authority, StringComparison.Ordinal))
                throw new ProbeProblem(StatusStates.IssuerMismatch, $"issuer: {issuer}");
        }, StatusLevel.Error, ct);
    }

    private async Task<StatusItemDto> LldapAsync(CancellationToken ct)
    {
        var link = oidcOptions.Value.UsersAdminUrl;
        List<StatusFactDto> facts = string.IsNullOrWhiteSpace(link) ? [] : [new("url", link, StatusFactKind.Url)];
        if (string.IsNullOrWhiteSpace(Options.LldapUrl))
            return new StatusItemDto("lldap", StatusGroup.Access, StatusLevel.Off,
                facts.Count > 0 ? StatusStates.LinkOnly : StatusStates.NotConfigured, facts);
        var url = Options.LldapUrl.TrimEnd('/');
        return await ProbeAsync("lldap", StatusGroup.Access, facts, async t => (await Send(HttpClientName, HttpMethod.Get, $"{url}/health", t)).Dispose(),
            StatusLevel.Error, ct);
    }

    private async Task<StatusItemDto> UsersAsync(DateTimeOffset now, CancellationToken ct)
    {
        var since = now.AddDays(-30);
        var counts = await db.Users.Where(u => u.DeletedAt == null).GroupBy(_ => 1).Select(g => new
        {
            Total = g.Count(),
            Blocked = g.Count(u => !u.IsActive),
            Recent = g.Count(u => u.LastLoginAt >= since),
        }).FirstOrDefaultAsync(ct);
        var sessions = await db.RefreshTokens.CountAsync(t => t.RevokedAt == null && t.ExpiresAt > now, ct);
        string N(int value) => value.ToString(CultureInfo.InvariantCulture);
        return new StatusItemDto("users", StatusGroup.Access, StatusLevel.Ok, StatusStates.Info,
        [
            new("accounts", N(counts?.Total ?? 0), StatusFactKind.Count),
            new("blocked", N(counts?.Blocked ?? 0), StatusFactKind.Count),
            new("recentLogins", N(counts?.Recent ?? 0), StatusFactKind.Count),
            new("sessions", N(sessions), StatusFactKind.Count),
        ]);
    }

    private static StatusItemDto Unknown(string key, StatusGroup group) =>
        new(key, group, StatusLevel.Warning, StatusStates.Unreachable, []);

    // ---- Servizi ----

    private async Task<StatusItemDto> RoutingAsync(string key, RoutingService service, RoutingServiceOptions options,
        Func<CancellationToken, Task<bool>> probe, CancellationToken ct)
    {
        List<StatusFactDto> facts = [new("url", Display(options.BaseUrl), StatusFactKind.Url)];
        if (!options.Enabled)
            return new StatusItemDto(key, StatusGroup.Services, StatusLevel.Off, StatusStates.Disabled, facts);
        var item = await ProbeAsync(key, StatusGroup.Services, facts, async t =>
        {
            if (!await probe(t))
                throw new ProbeProblem(StatusStates.Unreachable, null);
        }, StatusLevel.Error, ct);
        // Come il controllo di /health: se non risponde, le richieste successive passano subito alle stime.
        if (item.Level == StatusLevel.Error)
            routing.ReportFailure(service);
        else
            routing.ReportSuccess(service);
        return item;
    }

    private async Task<StatusItemDto> PhotonAsync(string key, string? baseUrl, StatusLevel failure, CancellationToken ct)
    {
        if (string.IsNullOrWhiteSpace(baseUrl))
            return new StatusItemDto(key, StatusGroup.Services, StatusLevel.Off, StatusStates.NotConfigured, []);
        return await ProbeAsync(key, StatusGroup.Services, [new("url", Display(baseUrl), StatusFactKind.Url)], async t =>
        {
            using var response = await Send(HttpClientName, HttpMethod.Get, Combine(baseUrl, "api?q=Torino&limit=1"), t);
            using var json = await JsonDocument.ParseAsync(await response.Content.ReadAsStreamAsync(t), cancellationToken: t);
            if (!json.RootElement.TryGetProperty("features", out _))
                throw new ProbeProblem(StatusStates.HttpError, "risposta senza \"features\"");
        }, failure, ct);
    }

    private async Task<StatusItemDto> OverpassAsync(CancellationToken ct)
    {
        var url = nearbyOptions.Value.OverpassUrl;
        if (string.IsNullOrWhiteSpace(url))
            return new StatusItemDto("overpass", StatusGroup.Services, StatusLevel.Off, StatusStates.NotConfigured, []);
        return await ProbeAsync("overpass", StatusGroup.Services, [new("url", Display(url), StatusFactKind.Url)], async t =>
        {
            // La richiesta più piccola possibile: un solo nodo, solo l'id.
            using var content = new FormUrlEncodedContent([new("data", "[out:json][timeout:5];node(1);out ids;")]);
            (await Send(HttpClientName, HttpMethod.Post, url, t, content)).Dispose();
        }, StatusLevel.Warning, ct);
    }

    private async Task<StatusItemDto> WeatherAsync(CancellationToken ct)
    {
        var options = weatherOptions.Value;
        List<StatusFactDto> facts =
        [
            new("url", Display(options.BaseUrl), StatusFactKind.Url),
            new("rainAlerts", options.RainAlerts ? "true" : "false", StatusFactKind.Bool),
        ];
        if (!options.Enabled)
            return new StatusItemDto("weather", StatusGroup.Services, StatusLevel.Off, StatusStates.Disabled, facts);
        return await ProbeAsync("weather", StatusGroup.Services, facts, async t => (await Send(HttpClientName, HttpMethod.Get,
                Combine(options.BaseUrl, "v1/forecast?latitude=45.07&longitude=7.69&daily=weather_code&forecast_days=1&timezone=UTC"), t)).Dispose(),
            StatusLevel.Error, ct);
    }

    private async Task<StatusItemDto> ExchangeRatesAsync(DateOnly? lastRates, CancellationToken ct)
    {
        var options = rateOptions.Value;
        List<StatusFactDto> facts = [new("url", Display(options.BaseUrl), StatusFactKind.Url)];
        if (lastRates is { } date)
            facts.Add(new("lastRates", date.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture), StatusFactKind.Date));
        if (!options.Enabled)
            return new StatusItemDto("exchangeRates", StatusGroup.Services, StatusLevel.Off, StatusStates.Disabled, facts);
        return await ProbeAsync("exchangeRates", StatusGroup.Services, facts,
            async t => (await Send(HttpClientName, HttpMethod.Get, Combine(options.BaseUrl, "eurofxref-daily.xml"), t)).Dispose(), StatusLevel.Error, ct);
    }

    private async Task<StatusItemDto> ImmichAsync(CancellationToken ct)
    {
        var options = photoOptions.Value;
        var url = string.IsNullOrWhiteSpace(options.PublicUrl) ? options.BaseUrl : options.PublicUrl;
        List<StatusFactDto> facts = string.IsNullOrWhiteSpace(url) ? [] : [new("url", Display(url), StatusFactKind.Url)];
        if (!options.Enabled)
            return new StatusItemDto("immich", StatusGroup.Services, StatusLevel.Off, StatusStates.Disabled, facts);
        return await ProbeAsync("immich", StatusGroup.Services, facts, async t =>
        {
            var server = await photos.ServerStatusAsync(t);
            facts.Add(new("version", server.Version));
            facts.Add(new("serviceUser", server.UserEmail));
            facts.Add(new("serviceUserAdmin", server.UserIsAdmin ? "true" : "false", StatusFactKind.Bool));
        }, StatusLevel.Error, ct);
    }

    // ---- Lavori periodici ----

    private StatusItemDto Job(string key, BackgroundJob job, bool enabled, TimeSpan? interval, string countKey, DateTimeOffset now,
        IReadOnlyList<StatusFactDto>? extra = null)
    {
        var facts = new List<StatusFactDto>();
        if (interval is { } every)
            facts.Add(new("interval", ((long)every.TotalSeconds).ToString(CultureInfo.InvariantCulture), StatusFactKind.Duration));
        if (!enabled)
            return new StatusItemDto(key, StatusGroup.Jobs, StatusLevel.Off, StatusStates.Disabled, facts);

        var status = jobs.Get(job);
        if (status is not null)
        {
            facts.Add(new("lastRun", Iso(status.LastRunAt), StatusFactKind.DateTime));
            if (status.LastSuccessAt is { } success && success != status.LastRunAt)
                facts.Add(new("lastSuccess", Iso(success), StatusFactKind.DateTime));
            if (status.Count is { } count)
                facts.Add(new(countKey, count.ToString(CultureInfo.InvariantCulture), StatusFactKind.Count));
            if (status.Failures > 0)
                facts.Add(new("failures", status.Failures.ToString(CultureInfo.InvariantCulture), StatusFactKind.Count));
        }
        facts.AddRange(extra ?? []);

        // Un lavoro con intervallo che non gira da più di due giri è fermo; quello dei cambi gira solo al bisogno.
        var late = interval is { } i && now - (status?.LastRunAt ?? jobs.StartedAt) > i * 2 + JobGrace;
        if (status is { Failures: > 0 })
            return new StatusItemDto(key, StatusGroup.Jobs, StatusLevel.Warning, StatusStates.JobFailed, facts, Error: status.LastError);
        if (late)
            return new StatusItemDto(key, StatusGroup.Jobs, StatusLevel.Warning, StatusStates.JobLate, facts);
        return new StatusItemDto(key, StatusGroup.Jobs, StatusLevel.Ok, status is null ? StatusStates.NotRunYet : StatusStates.Working, facts);
    }

    // ---- Controlli ----

    /// <summary>Problema riconosciuto durante un controllo, con il suo codice di stato.</summary>
    private sealed class ProbeProblem(string state, string? message) : Exception(message ?? state)
    {
        public string State => state;

        public string? Detail => message;
    }

    /// <summary>
    /// Esegue il controllo con l'attesa massima e lo traduce in una voce: riuscito = verde (giallo se lento), non
    /// riuscito = <paramref name="failure"/>.
    /// </summary>
    private async Task<StatusItemDto> ProbeAsync(string key, StatusGroup group, List<StatusFactDto> facts, Func<CancellationToken, Task> probe,
        StatusLevel failure, CancellationToken ct)
    {
        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(ct);
        timeout.CancelAfter(Options.ProbeTimeout);
        var watch = Stopwatch.StartNew();
        try
        {
            await probe(timeout.Token);
            var (level, state) = Speed(watch.Elapsed);
            return new StatusItemDto(key, group, level, state, facts, (int)watch.ElapsedMilliseconds);
        }
        catch (Exception e) when (!ct.IsCancellationRequested)
        {
            // Molti client trasformano la cancellazione in un loro errore: conta che l'attesa sia finita.
            if (timeout.IsCancellationRequested)
                return new StatusItemDto(key, group, failure, StatusStates.Timeout, facts,
                    Error: $"> {Options.ProbeTimeout.TotalSeconds.ToString("0.#", CultureInfo.InvariantCulture)} s");
            return e is ProbeProblem problem
                ? new StatusItemDto(key, group, failure, problem.State, facts, (int)watch.ElapsedMilliseconds, problem.Detail)
                : new StatusItemDto(key, group, failure, StatusStates.Unreachable, facts, Error: Describe(e));
        }
    }

    private (StatusLevel, string) Speed(TimeSpan elapsed) =>
        elapsed > Options.SlowAfter ? (StatusLevel.Warning, StatusStates.Slow) : (StatusLevel.Ok, StatusStates.Working);

    /// <summary>Richiesta con risposta 2xx, altrimenti <see cref="ProbeProblem"/> con il codice HTTP.</summary>
    private async Task<HttpResponseMessage> Send(string clientName, HttpMethod method, string url, CancellationToken ct, HttpContent? content = null)
    {
        using var request = new HttpRequestMessage(method, url) { Content = content };
        var response = await httpFactory.CreateClient(clientName).SendAsync(request, HttpCompletionOption.ResponseHeadersRead, ct);
        if (response.IsSuccessStatusCode)
            return response;
        var code = (int)response.StatusCode;
        response.Dispose();
        throw new ProbeProblem(StatusStates.HttpError, $"HTTP {code}");
    }

    private static string Describe(Exception e) => e.InnerException is HttpRequestException or System.Net.Sockets.SocketException
        ? $"{e.Message}: {e.InnerException.Message}"
        : e.Message;

    private static string Combine(string baseUrl, string relative) => $"{baseUrl.TrimEnd('/')}/{relative}";

    /// <summary>Indirizzo senza credenziali, query e frammento: schema, host, porta e percorso.</summary>
    public static string Display(string url) =>
        Uri.TryCreate(url, UriKind.Absolute, out var uri) ? $"{uri.Scheme}://{uri.Authority}{uri.AbsolutePath}".TrimEnd('/') : "";

    private static string Iso(DateTimeOffset value) => value.ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ", CultureInfo.InvariantCulture);

    private static string Iso(DateTime utc) => Iso(new DateTimeOffset(DateTime.SpecifyKind(utc, DateTimeKind.Utc)));
}
