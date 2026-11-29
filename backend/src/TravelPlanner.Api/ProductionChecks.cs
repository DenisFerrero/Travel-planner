namespace TravelPlanner.Api;

/// <summary>
/// Controlli all'avvio in produzione: meglio non partire che partire con segreti di sviluppo
/// o senza un server di posta (senza email nessuno riceve il codice per entrare).
/// </summary>
public static class ProductionChecks
{
    public static List<string> Problems(IConfiguration configuration)
    {
        var problems = new List<string>();
        if (string.IsNullOrWhiteSpace(configuration.GetConnectionString("Default")))
            problems.Add("ConnectionStrings:Default non è impostata.");

        foreach (var key in new[] { "Jwt:SigningKey", "Security:HashPepper" })
        {
            var value = configuration[key] ?? "";
            if (value.Length < 32)
                problems.Add($"{key} deve essere lunga almeno 32 caratteri (generala con: openssl rand -base64 48).");
            else if (value.Contains("dev-only", StringComparison.OrdinalIgnoreCase) || value.Contains("change-me", StringComparison.OrdinalIgnoreCase))
                problems.Add($"{key} è ancora quella di sviluppo.");
        }

        var smtp = configuration["Smtp:Host"];
        if (string.IsNullOrWhiteSpace(smtp) || smtp is "localhost" or "127.0.0.1" or "mailpit")
            problems.Add("Smtp:Host deve puntare a un server di posta reale: senza email nessuno riceve il codice di accesso.");

        if (configuration.GetSection("Auth:BootstrapAdmins").Get<string[]>() is not { Length: > 0 })
            problems.Add("Auth:BootstrapAdmins è vuoto: indica almeno l'email di un amministratore, che potrà invitare gli altri.");
        return problems;
    }

    public static void Ensure(IConfiguration configuration)
    {
        var problems = Problems(configuration);
        if (problems.Count > 0)
            throw new InvalidOperationException("Configurazione di produzione incompleta:\n- " + string.Join("\n- ", problems));
    }
}
