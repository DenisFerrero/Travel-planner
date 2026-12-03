namespace TravelPlanner.Api.Status;

public class StatusOptions
{
    public const string SectionName = "Status";

    /// <summary>
    /// Indirizzo interno di lldap (es. http://lldap:17170) per controllare che risponda. Vuoto = nella pagina solo il
    /// link a lldap: da fuori la sua pagina è dietro Authelia e non si può controllare.
    /// </summary>
    public string? LldapUrl { get; set; }

    /// <summary>
    /// Cartella dei backup notturni degli allegati montata in sola lettura (es. /backups). Vuota = backup non
    /// controllati.
    /// </summary>
    public string? BackupDirectory { get; set; }

    /// <summary>
    /// Cartella dei backup del database fatti da homelab-edge (database/backups/&lt;database&gt;), in sola lettura (es.
    /// /database-backups): last-backup.json e last-check.json (controllo di integrità settimanale). Vuota = non
    /// controllati.
    /// </summary>
    public string? DatabaseBackupDirectory { get; set; }

    /// <summary>
    /// Cartella dei backup dell'accesso (Authelia e lldap) fatti dal kit di homelab-edge, in sola lettura (es.
    /// /access-backups). Vuota = non controllati (es. homelab-edge su un altro server).
    /// </summary>
    public string? AccessBackupDirectory { get; set; }

    /// <summary>Oltre questa età l'ultimo backup è in ritardo (giallo); oltre il doppio è un errore (rosso).</summary>
    public TimeSpan BackupMaxAge { get; set; } = TimeSpan.FromHours(26);

    /// <summary>Oltre questa età l'ultimo controllo di integrità del database (settimanale) è in ritardo (giallo).</summary>
    public TimeSpan IntegrityCheckMaxAge { get; set; } = TimeSpan.FromDays(8);

    /// <summary>Attesa massima di ogni controllo: i controlli partono tutti insieme.</summary>
    public TimeSpan ProbeTimeout { get; set; } = TimeSpan.FromSeconds(5);

    /// <summary>Un servizio che risponde dopo questo tempo è lento (giallo).</summary>
    public TimeSpan SlowAfter { get; set; } = TimeSpan.FromSeconds(2);

    /// <summary>Per quanto si riusa l'ultimo controllo; "Ricontrolla" lo rifà comunque.</summary>
    public TimeSpan CacheDuration { get; set; } = TimeSpan.FromSeconds(30);

    /// <summary>Spazio libero sotto questa percentuale: giallo.</summary>
    public int DiskWarningPercent { get; set; } = 10;

    /// <summary>Spazio libero sotto questa percentuale: rosso.</summary>
    public int DiskErrorPercent { get; set; } = 3;
}

/// <summary>Verde, giallo, rosso; <see cref="Off"/> = disattivato o non configurato, non conta nel totale.</summary>
public enum StatusLevel
{
    Ok,
    Warning,
    Error,
    Off,
}

public enum StatusGroup
{
    Server,
    Access,
    Services,
    Jobs,
}

/// <summary>Come l'app mostra il valore: le date sono ISO 8601 in UTC, byte e conteggi sono numeri.</summary>
public enum StatusFactKind
{
    Text,
    DateTime,
    Date,
    Bytes,
    Count,
    Bool,
    Url,
    Duration,
}

/// <summary>Un dato della voce: <see cref="Key"/> è un codice che l'app traduce (es. "version", "lastRun").</summary>
public record StatusFactDto(string Key, string Value, StatusFactKind Kind = StatusFactKind.Text);

/// <summary>
/// Una voce della pagina. <see cref="State"/> è un codice che l'app traduce (es. "working", "unreachable",
/// "backupOld"); <see cref="Error"/> è il dettaglio tecnico così come arriva (es. "HTTP 502", un'eccezione), mai un
/// segreto.
/// </summary>
public record StatusItemDto(
    string Key,
    StatusGroup Group,
    StatusLevel Level,
    string State,
    IReadOnlyList<StatusFactDto> Facts,
    int? LatencyMs = null,
    string? Error = null);

public record SystemStatusDto(DateTimeOffset CheckedAt, StatusLevel Overall, IReadOnlyList<StatusItemDto> Items);

/// <summary>Codici di <see cref="StatusItemDto.State"/>.</summary>
public static class StatusStates
{
    public const string Working = "working";
    public const string Disabled = "disabled";
    public const string NotConfigured = "notConfigured";
    public const string Unreachable = "unreachable";
    public const string Timeout = "timeout";
    public const string HttpError = "httpError";
    public const string Slow = "slow";
    public const string IssuerMismatch = "issuerMismatch";
    public const string LinkOnly = "linkOnly";
    public const string PendingMigrations = "pendingMigrations";
    public const string DiskLow = "diskLow";
    public const string DiskCritical = "diskCritical";
    public const string SpaceUnknown = "spaceUnknown";
    public const string BackupOld = "backupOld";
    public const string BackupMissing = "backupMissing";
    public const string BackupFailed = "backupFailed";
    public const string IntegrityFailed = "integrityFailed";
    public const string IntegrityOld = "integrityOld";
    public const string NotRunYet = "notRunYet";
    public const string JobLate = "jobLate";
    public const string JobFailed = "jobFailed";
    public const string Info = "info";
}
