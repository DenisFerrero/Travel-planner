using Npgsql;

namespace TravelPlanner.Api;

/// <summary>
/// Segreti letti da file montati in sola lettura (in produzione /run/secrets/...). Le variabili d'ambiente di un
/// container le legge chiunque possa chiederne la configurazione all'API di Docker: dietro homelab-edge Traefik, CrowdSec
/// e il monitoraggio, attraverso il proxy in sola lettura. Per ogni chiave <c>X</c> di <see cref="Keys"/> la chiave
/// <c>XFile</c> indica il file; <c>Database:PasswordFile</c> aggiunge la password alla stringa di connessione (il file
/// dell'account dedicato generato da homelab-edge). Senza <c>XFile</c> vale la configurazione: in sviluppo e nei test
/// i segreti arrivano dagli user-secrets o da appsettings.
/// </summary>
public static class SecretFiles
{
    public static readonly string[] Keys = ["Jwt:SigningKey", "Security:HashPepper", "Photos:ApiKey", "Push:FcmServiceAccount"];

    public const string DatabasePasswordFile = "Database:PasswordFile";

    /// <summary>Valori letti dai file, da aggiungere alla configurazione.</summary>
    public static Dictionary<string, string?> Read(IConfiguration configuration)
    {
        var values = new Dictionary<string, string?>();
        foreach (var key in Keys)
        {
            var path = configuration[key + "File"];
            if (!string.IsNullOrWhiteSpace(path))
                values[key] = ReadFile(path, key + "File");
        }

        var connection = new NpgsqlConnectionStringBuilder(configuration.GetConnectionString("Default") ?? "");
        var passwordFile = configuration[DatabasePasswordFile];
        if (!string.IsNullOrWhiteSpace(passwordFile))
        {
            connection.Password = ReadFile(passwordFile, DatabasePasswordFile);
            values["ConnectionStrings:Default"] = connection.ConnectionString;
        }
        return values;
    }

    private static string ReadFile(string path, string key) => File.Exists(path)
        ? File.ReadAllText(path).Trim()
        : throw new InvalidOperationException($"{key}: il file {path} non esiste (o non è leggibile dall'API).");
}
