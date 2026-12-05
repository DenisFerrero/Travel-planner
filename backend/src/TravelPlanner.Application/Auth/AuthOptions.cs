namespace TravelPlanner.Application.Auth;

public class AuthOptions
{
    public const string SectionName = "Auth";

    public TimeSpan RefreshTokenLifetime { get; set; } = TimeSpan.FromDays(60);

    /// <summary>
    /// Ogni quanto si ripassa da Authelia: oltre questo tempo dall'ultimo accesso il refresh token non basta più e i
    /// gruppi in lldap vengono ricontrollati (chi è stato tolto dal gruppo resta fuori).
    /// </summary>
    public TimeSpan ReauthenticateAfter { get; set; } = TimeSpan.FromDays(30);

    /// <summary>
    /// Il calendario in abbonamento si apre senza accesso: smette di aggiornarsi se l'ultimo accesso con Authelia è più
    /// vecchio di così (chi è stato tolto dal gruppo in lldap non lo tiene per sempre) e riparte al primo accesso.
    /// </summary>
    public TimeSpan CalendarFeedMaxIdle { get; set; } = TimeSpan.FromDays(90);
}

/// <summary>Accesso con OpenID Connect (Authelia): Travel Planner è un client confidenziale con PKCE.</summary>
public class OidcOptions
{
    public const string SectionName = "Oidc";

    /// <summary>Indirizzo di Authelia (issuer), es. https://auth.viaggi.example.com.</summary>
    public string Authority { get; set; } = "";

    public string ClientId { get; set; } = "travel-planner";

    public string? ClientSecret { get; set; }

    /// <summary>In alternativa a <see cref="ClientSecret"/>: file con il segreto (secret di Docker).</summary>
    public string? ClientSecretFile { get; set; }

    /// <summary>Indirizzo pubblico di /api/auth/oidc/callback, registrato in Authelia.</summary>
    public string RedirectUri { get; set; } = "";

    /// <summary>App web a cui tornare dopo l'accesso, se la richiesta non ne indica una ammessa.</summary>
    public string? WebAppUrl { get; set; }

    /// <summary>Indirizzo con lo schema dell'app Android a cui tornare dopo l'accesso.</summary>
    public string AndroidRedirectUri { get; set; } = "travelplanner://auth";

    /// <summary>Gruppo di lldap di chi può entrare.</summary>
    public string AccessGroup { get; set; } = "travel-planner";

    /// <summary>Gruppo di lldap degli amministratori (dà anche l'accesso).</summary>
    public string AdminGroup { get; set; } = "travel-planner-admin";

    public string Scopes { get; set; } = "openid profile email groups";

    /// <summary>Tempo per completare l'accesso su Authelia (inserire la password).</summary>
    public TimeSpan LoginLifetime { get; set; } = TimeSpan.FromMinutes(10);

    /// <summary>Validità del codice monouso con cui l'app ritira i token dopo il ritorno da Authelia.</summary>
    public TimeSpan ExchangeCodeLifetime { get; set; } = TimeSpan.FromMinutes(2);

    /// <summary>Solo sviluppo: certificato autofirmato di Authelia da accettare (file PEM).</summary>
    public string? BackchannelCertificatePath { get; set; }

    /// <summary>Pagina di gestione di utenti e gruppi (lldap), mostrata agli amministratori.</summary>
    public string? UsersAdminUrl { get; set; }

    /// <summary>
    /// Ricollega per email anche gli account già legati a un altro utente di Authelia. Spento: altrimenti chi riesce
    /// a mettersi in lldap l'email di un altro entrerebbe nel suo account. Si accende solo per il tempo del primo
    /// accesso di tutti dopo aver perso il database di Authelia (identificativi "sub" nuovi), poi si rispegne.
    /// </summary>
    public bool RelinkByEmail { get; set; }

    public string? ResolveClientSecret()
    {
        if (!string.IsNullOrWhiteSpace(ClientSecret))
            return ClientSecret.Trim();
        if (!string.IsNullOrWhiteSpace(ClientSecretFile) && File.Exists(ClientSecretFile))
            return File.ReadAllText(ClientSecretFile).Trim();
        return null;
    }
}
