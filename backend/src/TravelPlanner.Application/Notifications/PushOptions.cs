namespace TravelPlanner.Application.Notifications;

/// <summary>
/// Notifiche push (sezione "Push", docs/notifiche-push.md). I browser usano Web Push, sempre disponibile; l'app
/// Android Firebase Cloud Messaging, solo con il progetto Firebase configurato: la chiave dell'account di servizio
/// (segreto, letto da Push:FcmServiceAccountFile) e il google-services.json dell'app (Push:FcmAppFile).
/// </summary>
public class PushOptions
{
    public const string SectionName = "Push";

    /// <summary>Contenuto della chiave dell'account di servizio (JSON), dal file segreto.</summary>
    public string? FcmServiceAccount { get; set; }

    /// <summary>Percorso del google-services.json dell'app Android: le sue opzioni arrivano all'app da /api/push/config.</summary>
    public string? FcmAppFile { get; set; }

    /// <summary>Nome del pacchetto dell'app nel google-services.json (un'app compilata con un altro applicationId).</summary>
    public string AndroidPackage { get; set; } = "io.github.denisferrero.travelplanner";

    /// <summary>Indirizzi di Google, cambiati solo dai test.</summary>
    public string FcmTokenUrl { get; set; } = "https://oauth2.googleapis.com/token";

    public string FcmApiUrl { get; set; } = "https://fcm.googleapis.com";

    /// <summary>
    /// Contatto per i servizi push dei browser (VAPID "sub": un indirizzo https o mailto:); se manca,
    /// l'indirizzo dell'app web (Oidc:WebAppUrl).
    /// </summary>
    public string? Contact { get; set; }

    /// <summary>Ammette servizi push dei browser in locale (http://localhost): solo in sviluppo e nei test.</summary>
    public bool AllowLocalEndpoints { get; set; }

    /// <summary>Una notifica non consegnata entro questo tempo viene scartata dal servizio push (resta nell'app).</summary>
    public TimeSpan TimeToLive { get; set; } = TimeSpan.FromDays(1);

    /// <summary>Notifiche più vecchie di così non si mandano più (ad esempio dopo un riavvio lungo dell'API).</summary>
    public TimeSpan MaxDelay { get; set; } = TimeSpan.FromHours(1);
}
