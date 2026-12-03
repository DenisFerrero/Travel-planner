using Npgsql;

namespace TravelPlanner.Api;

/// <summary>
/// Segreti letti da file montati in sola lettura (in produzione /run/secrets/...). Le variabili d'ambiente di un
/// container le legge chiunque possa chiederne la configurazione all'API di Docker: dietro homelab-edge Traefik, CrowdSec
/// e il monitoraggio, attraverso il proxy in sola lettura. Per ogni chiave <c>X</c> di <see cref="Keys"/> la chiave
/// <c>XFile</c> indica il file; <c>Database:PasswordFile</c> aggiunge la password alla stringa di connessione (il file
/// dell'account dedicato generato da homelab-edge).
/// </summary>
public static class SecretFiles
{
    public static readonly string[] Keys = ["Jwt:SigningKey", "Security:HashPepper", "Photos:ApiKey", "Push:FcmServiceAccount"];

    public const string DatabasePasswordFile = "Database:PasswordFile";

    /// <summary>
    /// Valori letti dai file, da aggiungere alla configurazione, e avvisi per i segreti che arrivano ancora dalle
    /// variabili d'ambiente (installazioni precedenti alla M48: funzionano, ma vanno spostati).
    /// </summary>
    public static (Dictionary<string, string?> Values, List<string> Warnings) Read(IConfiguration configuration)
    {
        var values = new Dictionary<string, string?>();
        var warnings = new List<string>();
        foreach (var key in Keys)
        {
            var path = configuration[key + "File"];
            if (!string.IsNullOrWhiteSpace(path))
                values[key] = ReadFile(path, key + "File");
            else if (!string.IsNullOrEmpty(configuration[key]))
                warnings.Add($"{key} arriva dalla configurazione e non da un file ({key}File): spostalo in un file (docs/produzione.md).");
        }

        var connection = new NpgsqlConnectionStringBuilder(configuration.GetConnectionString("Default") ?? "");
        var passwordFile = configuration[DatabasePasswordFile];
        if (!string.IsNullOrWhiteSpace(passwordFile))
        {
            connection.Password = ReadFile(passwordFile, DatabasePasswordFile);
            values["ConnectionStrings:Default"] = connection.ConnectionString;
        }
        else if (!string.IsNullOrEmpty(connection.Password))
        {
            warnings.Add($"La password del database è nella stringa di connessione: usa {DatabasePasswordFile} (docs/produzione.md).");
        }
        return (values, warnings);
    }

    private static string ReadFile(string path, string key) => File.Exists(path)
        ? File.ReadAllText(path).Trim()
        : throw new InvalidOperationException($"{key}: il file {path} non esiste (o non è leggibile dall'API).");
}
