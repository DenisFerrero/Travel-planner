using TravelPlanner.Application.Auth;

namespace TravelPlanner.Api;

/// <summary>
/// Controlli all'avvio in produzione: meglio non partire che partire con segreti di sviluppo
/// o senza Authelia configurata (nessuno potrebbe entrare).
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

        var oidc = configuration.GetSection(OidcOptions.SectionName).Get<OidcOptions>() ?? new OidcOptions();
        foreach (var (key, value) in new[] { ("Oidc:Authority", oidc.Authority), ("Oidc:RedirectUri", oidc.RedirectUri), ("Oidc:WebAppUrl", oidc.WebAppUrl) })
        {
            if (!Uri.TryCreate(value, UriKind.Absolute, out var uri) || uri.Scheme != "https")
                problems.Add($"{key} deve essere un indirizzo https (es. https://auth.viaggi.example.com per Authelia).");
        }
        if (oidc.ResolveClientSecret() is not { Length: >= 32 })
            problems.Add("Segreto del client OIDC mancante o troppo corto: Oidc:ClientSecretFile (o Oidc:ClientSecret), generato da kit/setup.sh di homelab-edge.");
        if (!string.IsNullOrWhiteSpace(oidc.BackchannelCertificatePath))
            problems.Add("Oidc:BackchannelCertificatePath è solo per lo sviluppo: in produzione Authelia ha un certificato valido.");
        return problems;
    }

    public static void Ensure(IConfiguration configuration)
    {
        var problems = Problems(configuration);
        if (problems.Count > 0)
            throw new InvalidOperationException("Configurazione di produzione incompleta:\n- " + string.Join("\n- ", problems));
    }
}
