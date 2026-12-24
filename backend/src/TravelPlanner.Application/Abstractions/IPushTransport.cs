using TravelPlanner.Domain.Notifications;

namespace TravelPlanner.Application.Abstractions;

public enum PushResult
{
    Sent,

    /// <summary>Il dispositivo non esiste più (app disinstallata, iscrizione scaduta): va tolto.</summary>
    Invalid,

    /// <summary>Messaggio rifiutato, ma il dispositivo va bene: riprovare non serve.</summary>
    Rejected,

    /// <summary>Servizio push non raggiungibile o errore temporaneo.</summary>
    Failed,
}

/// <summary>Opzioni dell'app Android nel progetto Firebase: l'app le riceve dal server e avvia Firebase con queste.</summary>
public record FirebaseAppOptions(string ApiKey, string AppId, string SenderId, string ProjectId);

/// <summary>Consegna di una notifica già scritta a un dispositivo, cifrata per lui (Firebase Cloud Messaging o Web Push).</summary>
public interface IPushTransport
{
    /// <summary>Firebase dell'app Android; null se il progetto non è configurato (niente push su Android).</summary>
    FirebaseAppOptions? Android { get; }

    /// <summary>Chiave pubblica VAPID (P-256, base64url) per le iscrizioni dei browser.</summary>
    string WebPublicKey { get; }

    Task<PushResult> SendAsync(PushTarget target, byte[] payload, CancellationToken ct);
}
