using System.Buffers.Text;
using System.Collections.Concurrent;
using System.Security.Cryptography;
using System.Text.Json;
using System.Threading.Channels;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Auth;
using TravelPlanner.Application.Common;
using TravelPlanner.Domain.Notifications;

namespace TravelPlanner.Application.Notifications;

/// <summary>Configurazione per l'app: Firebase dell'app Android (null = niente push su Android) e chiave di Web Push.</summary>
public record PushConfigDto(FirebaseAppOptions? Android, string WebKey);

/// <summary>
/// Dispositivo da registrare. Android: <paramref name="Address"/> = token di FCM, <paramref name="Key"/> = chiave
/// AES di 32 byte in base64. Browser: <paramref name="Address"/> = endpoint dell'iscrizione, <paramref name="Key"/> e
/// <paramref name="Auth"/> = chiavi "p256dh" e "auth" in base64url.
/// </summary>
public record PushRegistrationInput(PushKind? Kind, string? Address, string? Key, string? Auth, string? Language);

/// <summary>
/// Dispositivo da togliere: l'indirizzo e, come prova di averlo in mano, la sua chiave segreta (la chiave AES per
/// Android, il segreto "auth" per il browser). Così si toglie anche dopo l'uscita dall'account, senza più una sessione.
/// </summary>
public record PushRemovalInput(string? Address, string? Key);

/// <summary>Utenti con notifiche nuove da mandare: li elabora il servizio in background dell'API, uno alla volta.</summary>
public class PushQueue
{
    private readonly Channel<Guid> channel = Channel.CreateUnbounded<Guid>();
    private readonly ConcurrentDictionary<Guid, byte> pending = new();

    public void Enqueue(IEnumerable<Guid> userIds)
    {
        foreach (var userId in userIds)
            if (pending.TryAdd(userId, 0))
                channel.Writer.TryWrite(userId);
    }

    public async ValueTask<Guid> DequeueAsync(CancellationToken ct)
    {
        var userId = await channel.Reader.ReadAsync(ct);
        pending.TryRemove(userId, out _);
        return userId;
    }
}

/// <summary>
/// Notifiche push: registrazione dei dispositivi e invio delle notifiche appena salvate. Il testo lo scrive il server
/// (<see cref="PushTexts"/>) nella lingua del dispositivo e il trasporto lo cifra per lui: Google e i servizi push dei
/// browser vedono solo che arriva un messaggio.
/// </summary>
public class PushService(IAppDbContext db, IPushTransport transport, IOptions<PushOptions> options, IOptions<AuthOptions> auth,
    TimeProvider clock, ILogger<PushService> logger)
{
    /// <summary>Servizi push dei browser ammessi (anche i loro sottodomini): il server non chiama altri indirizzi.</summary>
    public static readonly string[] WebPushHosts =
        ["fcm.googleapis.com", "updates.push.services.mozilla.com", "push.services.mozilla.com", "push.apple.com", "notify.windows.com"];

    /// <summary>Firebase accetta 4096 byte: cifrato e in base64 questo ci sta. Con i browser il limite è più alto.</summary>
    public const int MaxPayloadBytes = 2900;

    /// <summary>Dispositivi per persona: oltre, si toglie quello che non si vede da più tempo.</summary>
    public const int MaxDevices = 20;

    private static readonly JsonSerializerOptions PayloadJson = new() { Encoder = System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping };

    /// <summary>
    /// Attese prima di riprovare dopo un errore temporaneo (servizio push che non risponde, errore 5xx): dopo l'ultima
    /// si rinuncia. Si rinuncia comunque oltre <see cref="PushOptions.MaxDelay"/> dalla notifica, che resta nell'app.
    /// </summary>
    public static readonly TimeSpan[] RetryDelays = [TimeSpan.FromMinutes(1), TimeSpan.FromMinutes(5), TimeSpan.FromMinutes(15)];

    /// <summary>Notifiche da mandare adesso: nuove o cresciute, non lette, recenti e non in attesa di un nuovo tentativo.</summary>
    public static IQueryable<Notification> Pending(IQueryable<Notification> notifications, DateTimeOffset now, TimeSpan maxDelay)
    {
        var from = now - maxDelay;
        return notifications.Where(n => n.ReadAt == null && n.CreatedAt >= from && (n.PushedAt == null || n.PushedAt < n.CreatedAt)
            && (n.PushRetryAt == null || n.PushRetryAt <= now || n.PushAttemptAt != n.CreatedAt));
    }

    public PushConfigDto Config() => new(transport.Android, transport.WebPublicKey);

    public async Task<ServiceResult<bool>> RegisterAsync(Guid userId, PushRegistrationInput input, CancellationToken ct = default)
    {
        var errors = new ValidationErrors();
        var address = input.Address?.Trim() ?? "";
        var language = PushTexts.Language(input.Language);
        errors.Require(language is not null, "language", "Lingua non valida.");
        byte[]? key = null, secret = null;
        switch (input.Kind)
        {
            case PushKind.Fcm:
                if (transport.Android is null)
                    return ServiceResult<bool>.Invalid(new() { ["kind"] = ["Le notifiche push sull'app Android non sono attive su questo server."] });
                errors.Require(address.Length is >= 20 and <= PushTarget.AddressMaxLength, "address", "Indirizzo del dispositivo non valido.");
                key = Decode(input.Key, url: false, 32);
                errors.Require(key is not null, "key", "Chiave del dispositivo non valida.");
                break;
            case PushKind.Web:
                errors.Require(address.Length <= PushTarget.AddressMaxLength && AllowedEndpoint(address), "address", "Servizio push del browser non ammesso.");
                key = Decode(input.Key, url: true, 65);
                secret = Decode(input.Auth, url: true, 16);
                errors.Require(key is [0x04, ..] && secret is not null, "key", "Chiave del dispositivo non valida.");
                break;
            default:
                errors.Add("kind", "Tipo di dispositivo non valido.");
                break;
        }
        if (errors.Any)
            return ServiceResult<bool>.Invalid(errors.ToDictionary());

        // Lo stesso dispositivo dopo un nuovo accesso (anche di un'altra persona) sostituisce la registrazione di prima,
        // ma solo se è dello stesso utente o se chi registra ha la chiave di prima (stesso telefono o stessa iscrizione
        // del browser): conoscere il solo indirizzo non basta per portarsi via le notifiche di un altro.
        var now = clock.GetUtcNow();
        var target = await db.PushTargets.FirstOrDefaultAsync(t => t.Address == address, ct);
        if (target is not null && target.UserId != userId && !SameDevice(target, input.Kind!.Value, key!, secret))
            return ServiceResult<bool>.Conflict("Questo dispositivo è registrato da un altro account.");
        if (target is null)
        {
            target = new PushTarget { Address = address, Key = key!, Language = language!, CreatedAt = now };
            db.PushTargets.Add(target);
        }
        target.UserId = userId;
        target.Kind = input.Kind!.Value;
        target.Key = key!;
        target.Auth = secret;
        target.Language = language!;
        target.SeenAt = now;
        await db.SaveChangesAsync(ct);
        var extra = await db.PushTargets.Where(t => t.UserId == userId && t.Id != target.Id)
            .OrderByDescending(t => t.SeenAt).ThenBy(t => t.Id).Skip(MaxDevices - 1).Select(t => t.Id).ToListAsync(ct);
        if (extra.Count > 0)
            await db.PushTargets.Where(t => extra.Contains(t.Id)).ExecuteDeleteAsync(ct);
        return ServiceResult<bool>.Ok(true);
    }

    /// <summary>Prova di avere in mano il dispositivo già registrato: la sua chiave segreta (Android) o il segreto "auth" (browser).</summary>
    private static bool SameDevice(PushTarget target, PushKind kind, byte[] key, byte[]? secret) =>
        target.Kind == kind && (kind == PushKind.Web
            ? target.Auth is { } auth && secret is not null && CryptographicOperations.FixedTimeEquals(auth, secret)
            : CryptographicOperations.FixedTimeEquals(target.Key, key));

    /// <summary>Dispositivo tolto: notifiche spente o uscita dall'account. False se indirizzo e chiave non corrispondono.</summary>
    public async Task<bool> UnregisterAsync(PushRemovalInput input, CancellationToken ct = default)
    {
        var target = await db.PushTargets.FirstOrDefaultAsync(t => t.Address == input.Address, ct);
        if (target is null)
            return true;
        var secret = Decode(input.Key, url: target.Kind == PushKind.Web, target.Kind == PushKind.Web ? 16 : 32);
        var expected = target.Kind == PushKind.Web ? target.Auth : target.Key;
        if (secret is null || expected is null || !CryptographicOperations.FixedTimeEquals(secret, expected))
            return false;
        db.PushTargets.Remove(target);
        await db.SaveChangesAsync(ct);
        return true;
    }

    /// <summary>
    /// Manda ai dispositivi di un utente le notifiche nuove o cresciute (una modifica in più al programma) e non
    /// ancora lette. Senza dispositivi le segna soltanto, così accendere le notifiche non ne fa arrivare di vecchie.
    /// Se un dispositivo non si raggiunge per un errore temporaneo si riprova più tardi (<see cref="RetryDelays"/>), solo
    /// verso i dispositivi che non l'hanno ancora ricevuta; un dispositivo che non esiste più si toglie.
    /// </summary>
    public async Task<int> SendPendingAsync(Guid userId, CancellationToken ct = default)
    {
        var now = clock.GetUtcNow();
        var notifications = await Pending(db.Notifications.Where(n => n.UserId == userId), now, options.Value.MaxDelay)
            .OrderBy(n => n.CreatedAt)
            .ToListAsync(ct);
        if (notifications.Count == 0)
            return 0;

        var active = await db.Users.AnyAsync(u => u.Id == userId && u.IsActive && u.DeletedAt == null, ct);
        var targets = active ? await db.PushTargets.Where(t => t.UserId == userId).ToListAsync(ct) : [];
        // Firebase tolto dalla configurazione: i telefoni aspettano che torni.
        targets.RemoveAll(t => t.Kind == PushKind.Fcm && transport.Android is null);
        var tripIds = notifications.Where(n => n.Kind == NotificationKind.RainExpected && n.TripId is not null).Select(n => n.TripId!.Value).Distinct().ToList();
        var zones = tripIds.Count == 0 ? [] : await db.Trips.Where(t => tripIds.Contains(t.Id)).ToDictionaryAsync(t => t.Id, t => t.TimeZone, ct);

        // Versione nuova (o cresciuta dopo un tentativo): i tentativi ripartono da zero.
        foreach (var n in notifications.Where(n => n.PushAttemptAt != n.CreatedAt))
            (n.PushAttemptAt, n.PushAttempts, n.PushRetryAt, n.PushedTo) = (n.CreatedAt, 0, null, []);

        var sent = 0;
        var failed = new HashSet<Guid>();
        foreach (var target in targets)
        {
            foreach (var n in notifications.Where(n => !n.PushedTo.Contains(target.Id)))
            {
                var zone = n.TripId is { } id && zones.TryGetValue(id, out var name) && TimeZoneInfo.TryFindSystemTimeZoneById(name, out var z) ? z : null;
                var result = await SendAsync(target, Payload(n, PushTexts.Body(n, target.Language, zone)), ct);
                if (result == PushResult.Invalid)
                {
                    db.PushTargets.Remove(target);
                    break;
                }
                if (result == PushResult.Failed)
                {
                    // Il servizio non risponde: il resto per questo dispositivo al prossimo tentativo.
                    failed.UnionWith(notifications.Where(x => !x.PushedTo.Contains(target.Id)).Select(x => x.Id));
                    break;
                }
                if (result == PushResult.Rejected)
                    logger.LogWarning("Notifica push {NotificationId} rifiutata ({Kind}): resta solo nell'app", n.Id, target.Kind);
                else
                    sent++;
                n.PushedTo = [.. n.PushedTo, target.Id];
            }
        }
        foreach (var n in notifications)
        {
            if (failed.Contains(n.Id) && n.PushAttempts < RetryDelays.Length)
            {
                n.PushRetryAt = now + RetryDelays[n.PushAttempts++];
                continue;
            }
            if (failed.Contains(n.Id))
                logger.LogWarning("Notifica push {NotificationId} non consegnata dopo {Attempts} tentativi: resta solo nell'app", n.Id, n.PushAttempts + 1);
            n.PushedAt = n.CreatedAt;
            n.PushRetryAt = null;
        }
        await db.SaveChangesAsync(ct);
        return sent;
    }

    /// <summary>
    /// Contenuto della notifica entro <see cref="MaxPayloadBytes"/>: il testo troppo lungo si accorcia. Accenti, cirillico
    /// e ideogrammi restano come sono (in "\uXXXX" occuperebbero fino a sei byte l'uno); il messaggio parte cifrato.
    /// </summary>
    public static byte[] Payload(Notification n, string body)
    {
        while (true)
        {
            var payload = JsonSerializer.SerializeToUtf8Bytes(new { id = n.Id, trip = n.TripId, title = n.TripName, body, route = PushTexts.Route(n) }, PayloadJson);
            if (payload.Length <= MaxPayloadBytes || body.Length <= 1)
                return payload;
            body = Text.Truncate(body, body.Length * 3 / 4) + "…";
        }
    }

    /// <summary>
    /// Toglie i dispositivi che non si registrano da più di <see cref="AuthOptions.ReauthenticateAfter"/> (la loro
    /// sessione non può più rinnovarsi) e quelli degli account bloccati o eliminati.
    /// </summary>
    public async Task<int> CleanupAsync(CancellationToken ct = default)
    {
        var limit = clock.GetUtcNow() - auth.Value.ReauthenticateAfter - TimeSpan.FromDays(1);
        return await db.PushTargets
            .Where(t => t.SeenAt < limit || !db.Users.Any(u => u.Id == t.UserId && u.IsActive && u.DeletedAt == null))
            .ExecuteDeleteAsync(ct);
    }

    private async Task<PushResult> SendAsync(PushTarget target, byte[] payload, CancellationToken ct)
    {
        try
        {
            return await transport.SendAsync(target, payload, ct);
        }
        catch (Exception e) when (e is not OperationCanceledException || !ct.IsCancellationRequested)
        {
            // L'indirizzo del dispositivo lo identifica: mai nei log.
            logger.LogWarning("Notifica push non consegnata ({Kind}): {Error}", target.Kind, e.Message);
            return PushResult.Failed;
        }
    }

    private bool AllowedEndpoint(string address)
    {
        if (!Uri.TryCreate(address, UriKind.Absolute, out var uri) || !string.IsNullOrEmpty(uri.UserInfo))
            return false;
        if (uri.Scheme == Uri.UriSchemeHttps && uri.IsDefaultPort && WebPushHosts.Any(h => uri.Host == h || uri.Host.EndsWith("." + h, StringComparison.Ordinal)))
            return true;
        // Sviluppo e test: un servizio push locale.
        return options.Value.AllowLocalEndpoints && uri.IsLoopback;
    }

    private static byte[]? Decode(string? value, bool url, int length)
    {
        if (string.IsNullOrEmpty(value))
            return null;
        try
        {
            var bytes = url ? Base64Url.DecodeFromChars(value) : Convert.FromBase64String(value);
            return bytes.Length == length ? bytes : null;
        }
        catch (FormatException)
        {
            return null;
        }
    }
}
