namespace TravelPlanner.Domain.Notifications;

/// <summary>Dove arrivano le notifiche push: l'app Android (Firebase Cloud Messaging) o un browser (Web Push).</summary>
public enum PushKind
{
    Fcm,
    Web,
}

/// <summary>
/// Telefono o browser che riceve le notifiche push di un utente. Il testo lo scrive il server nella lingua del
/// dispositivo e lo cifra per lui: con <see cref="Key"/> (AES-256-GCM, chiave generata dall'app) per Android, con
/// <see cref="Key"/> e <see cref="Auth"/> dell'iscrizione (RFC 8291) per il browser. L'app lo registra a ogni avvio
/// (<see cref="SeenAt"/>) e lo toglie uscendo dall'account.
/// </summary>
public class PushTarget
{
    public const int AddressMaxLength = 2048;

    public Guid Id { get; set; } = Guid.CreateVersion7();

    public Guid UserId { get; set; }

    public PushKind Kind { get; set; }

    /// <summary>Token di FCM o indirizzo dell'iscrizione del browser: identifica il dispositivo, mai nei log.</summary>
    public required string Address { get; set; }

    /// <summary>Chiave AES di 32 byte (Android) o chiave pubblica P-256 dell'iscrizione (browser).</summary>
    public required byte[] Key { get; set; }

    /// <summary>Segreto di autenticazione dell'iscrizione del browser (16 byte); null per Android.</summary>
    public byte[]? Auth { get; set; }

    /// <summary>Lingua dei testi: it, en o es.</summary>
    public required string Language { get; set; }

    public DateTimeOffset CreatedAt { get; set; }

    /// <summary>Ultima registrazione dall'app: un dispositivo che non si fa vivo da tempo non ha più una sessione.</summary>
    public DateTimeOffset SeenAt { get; set; }
}
