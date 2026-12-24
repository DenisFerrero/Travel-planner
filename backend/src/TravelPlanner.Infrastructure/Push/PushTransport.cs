using System.Buffers.Binary;
using System.Buffers.Text;
using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Auth;
using TravelPlanner.Application.Notifications;
using TravelPlanner.Domain.Notifications;
using TravelPlanner.Infrastructure.Security;

namespace TravelPlanner.Infrastructure.Push;

/// <summary>
/// Consegna delle notifiche push, senza SDK di Google:
/// - Android: Firebase Cloud Messaging HTTP v1, solo messaggi dati con il contenuto cifrato AES-256-GCM con la chiave
///   del telefono (IV di 12 byte, testo cifrato, tag di 16 byte, in base64 nel campo "c"); l'app lo decifra e lo
///   mostra. Il token OAuth viene dalla chiave dell'account di servizio (JWT RS256) e dura 50 minuti.
/// - browser: Web Push standard, cifratura RFC 8291 (aes128gcm) e firma VAPID RFC 8292 con una chiave P-256 ricavata
///   da Security:HashPepper (cambiandolo, i browser devono iscriversi di nuovo: lo fa l'app al prossimo avvio).
/// </summary>
public sealed class PushTransport : IPushTransport
{
    public const string HttpClientName = "push";

    private readonly IHttpClientFactory _http;
    private readonly PushOptions _options;
    private readonly TimeProvider _clock;
    private readonly ServiceAccount? _account;
    private readonly ECDsa _vapid;
    private readonly string _contact;
    private readonly SemaphoreSlim _tokenLock = new(1, 1);
    private (string Value, DateTimeOffset Expires)? _token;

    public PushTransport(IHttpClientFactory http, IOptions<PushOptions> options, IOptions<SecurityOptions> security, IOptions<OidcOptions> oidc,
        TimeProvider clock, ILogger<PushTransport> logger)
    {
        _http = http;
        _options = options.Value;
        _clock = clock;
        // File vuoti (la configurazione iniziale di deploy.sh): niente push su Android, senza avvisi.
        var appFile = string.IsNullOrWhiteSpace(_options.FcmAppFile) || !File.Exists(_options.FcmAppFile) ? "" : File.ReadAllText(_options.FcmAppFile);
        if (!string.IsNullOrWhiteSpace(_options.FcmServiceAccount) || !string.IsNullOrWhiteSpace(appFile))
        {
            try
            {
                _account = ServiceAccount.Parse(_options.FcmServiceAccount);
                Android = ParseFirebaseApp(appFile, _options.AndroidPackage);
                logger.LogInformation("Notifiche push su Android attive (progetto Firebase {Project}).", Android.ProjectId);
            }
            catch (Exception e) when (e is IOException or JsonException or InvalidOperationException or ArgumentException or CryptographicException)
            {
                _account = null;
                logger.LogWarning("Notifiche push su Android spente: {Error}", e.Message);
            }
        }

        // Chiave VAPID stabile: ricavata dal pepe, così non serve un altro segreto da conservare.
        var seed = HMACSHA256.HashData(Encoding.UTF8.GetBytes(security.Value.HashPepper), "travel-planner/web-push/v1"u8);
        _vapid = ECDsa.Create(new ECParameters { Curve = ECCurve.NamedCurves.nistP256, D = seed });
        WebPublicKey = Base64Url.EncodeToString(PublicKey(_vapid.ExportParameters(false)));
        _contact = !string.IsNullOrWhiteSpace(_options.Contact) ? _options.Contact
            : !string.IsNullOrWhiteSpace(oidc.Value.WebAppUrl) ? oidc.Value.WebAppUrl
            : "mailto:admin@travel-planner.invalid";
    }

    public FirebaseAppOptions? Android { get; }

    public string WebPublicKey { get; }

    public Task<PushResult> SendAsync(PushTarget target, byte[] payload, CancellationToken ct) => target.Kind switch
    {
        PushKind.Fcm => SendFcmAsync(target, payload, ct),
        _ => SendWebAsync(target, payload, ct),
    };

    // --- Firebase Cloud Messaging

    private sealed record ServiceAccount(string ProjectId, string ClientEmail, RSA Key)
    {
        public static ServiceAccount Parse(string? json)
        {
            var file = JsonSerializer.Deserialize<Dictionary<string, JsonElement>>(json ?? "") ?? [];
            string Text(string name) => file.TryGetValue(name, out var v) && v.ValueKind == JsonValueKind.String && v.GetString() is { Length: > 0 } s
                ? s
                : throw new InvalidOperationException($"Push:FcmServiceAccount non è la chiave di un account di servizio di Firebase (manca {name}).");
            var key = RSA.Create();
            key.ImportFromPem(Text("private_key"));
            return new ServiceAccount(Text("project_id"), Text("client_email"), key);
        }
    }

    /// <summary>Il client del pacchetto Android in un google-services.json.</summary>
    internal static FirebaseAppOptions ParseFirebaseApp(string json, string package)
    {
        using var document = JsonDocument.Parse(json);
        var root = document.RootElement;
        string? Get(JsonElement element, params string[] path)
        {
            foreach (var name in path)
                if (element.ValueKind != JsonValueKind.Object || !element.TryGetProperty(name, out element))
                    return null;
            return element.ValueKind == JsonValueKind.String ? element.GetString() : null;
        }
        var clients = root.TryGetProperty("client", out var list) && list.ValueKind == JsonValueKind.Array ? list.EnumerateArray() : default;
        foreach (var client in clients)
        {
            if (Get(client, "client_info", "android_client_info", "package_name") != package)
                continue;
            var apiKey = client.TryGetProperty("api_key", out var keys) && keys.ValueKind == JsonValueKind.Array && keys.GetArrayLength() > 0
                ? Get(keys[0], "current_key")
                : null;
            var app = new FirebaseAppOptions(apiKey ?? "", Get(client, "client_info", "mobilesdk_app_id") ?? "",
                Get(root, "project_info", "project_number") ?? "", Get(root, "project_info", "project_id") ?? "");
            if (new[] { app.ApiKey, app.AppId, app.SenderId, app.ProjectId }.All(v => v.Length > 0))
                return app;
        }
        throw new InvalidOperationException($"Push:FcmAppFile: nessuna app Android {package} nel google-services.json.");
    }

    /// <summary>Contenuto per l'app Android: IV, testo cifrato e tag, in base64.</summary>
    internal static string SealForPhone(byte[] payload, byte[] key)
    {
        var sealed_ = new byte[12 + payload.Length + 16];
        RandomNumberGenerator.Fill(sealed_.AsSpan(0, 12));
        using var aes = new AesGcm(key, 16);
        aes.Encrypt(sealed_.AsSpan(0, 12), payload, sealed_.AsSpan(12, payload.Length), sealed_.AsSpan(12 + payload.Length));
        return Convert.ToBase64String(sealed_);
    }

    private async Task<PushResult> SendFcmAsync(PushTarget target, byte[] payload, CancellationToken ct)
    {
        if (_account is null)
            return PushResult.Failed;
        var http = _http.CreateClient(HttpClientName);
        using var request = new HttpRequestMessage(HttpMethod.Post, $"{_options.FcmApiUrl.TrimEnd('/')}/v1/projects/{_account.ProjectId}/messages:send")
        {
            Content = JsonContent.Create(new
            {
                message = new
                {
                    token = target.Address,
                    data = new Dictionary<string, string> { ["c"] = SealForPhone(payload, target.Key) },
                    android = new { priority = "high", ttl = $"{(int)_options.TimeToLive.TotalSeconds}s" },
                },
            }),
        };
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", await AccessTokenAsync(http, ct));
        using var response = await http.SendAsync(request, ct);
        if (response.IsSuccessStatusCode)
            return PushResult.Sent;
        // UNREGISTERED (app disinstallata, token sostituito) o un token che non lo è.
        if (response.StatusCode == HttpStatusCode.NotFound)
            return PushResult.Invalid;
        // 400 anche per un messaggio sbagliato (es. troppo lungo): il telefono si toglie solo se l'errore è sul token.
        if (response.StatusCode == HttpStatusCode.BadRequest)
            return (await response.Content.ReadAsStringAsync(ct)).Contains("registration token", StringComparison.OrdinalIgnoreCase) ? PushResult.Invalid : PushResult.Rejected;
        if (response.StatusCode == HttpStatusCode.Unauthorized)
            _token = null;
        return PushResult.Failed;
    }

    private async Task<string> AccessTokenAsync(HttpClient http, CancellationToken ct)
    {
        await _tokenLock.WaitAsync(ct);
        try
        {
            var now = _clock.GetUtcNow();
            if (_token is { } cached && cached.Expires > now)
                return cached.Value;

            var unsigned = $"{Json(new { alg = "RS256", typ = "JWT" })}.{Json(new
            {
                iss = _account!.ClientEmail,
                scope = "https://www.googleapis.com/auth/firebase.messaging",
                aud = _options.FcmTokenUrl,
                iat = now.ToUnixTimeSeconds(),
                exp = now.ToUnixTimeSeconds() + 3600,
            })}";
            var signature = _account.Key.SignData(Encoding.ASCII.GetBytes(unsigned), HashAlgorithmName.SHA256, RSASignaturePadding.Pkcs1);
            using var response = await http.PostAsync(_options.FcmTokenUrl, new FormUrlEncodedContent(new Dictionary<string, string>
            {
                ["grant_type"] = "urn:ietf:params:oauth:grant-type:jwt-bearer",
                ["assertion"] = $"{unsigned}.{Base64Url.EncodeToString(signature)}",
            }), ct);
            if (!response.IsSuccessStatusCode)
                throw new HttpRequestException($"Accesso a Firebase non riuscito: HTTP {(int)response.StatusCode}");
            var token = (await response.Content.ReadFromJsonAsync<TokenResponse>(ct))?.AccessToken
                ?? throw new HttpRequestException("Accesso a Firebase non riuscito: risposta senza token");
            _token = (token, now.AddMinutes(50));
            return token;
        }
        finally
        {
            _tokenLock.Release();
        }
    }

    private sealed record TokenResponse([property: JsonPropertyName("access_token")] string? AccessToken);

    // --- Web Push

    private async Task<PushResult> SendWebAsync(PushTarget target, byte[] payload, CancellationToken ct)
    {
        var endpoint = new Uri(target.Address);
        using var request = new HttpRequestMessage(HttpMethod.Post, endpoint)
        {
            Content = new ByteArrayContent(EncryptForBrowser(payload, target.Key, target.Auth!)),
        };
        request.Content.Headers.ContentType = new MediaTypeHeaderValue("application/octet-stream");
        request.Content.Headers.ContentEncoding.Add("aes128gcm");
        request.Headers.Add("TTL", ((int)_options.TimeToLive.TotalSeconds).ToString());
        request.Headers.Add("Urgency", "normal");
        request.Headers.TryAddWithoutValidation("Authorization", $"vapid t={VapidToken(endpoint)}, k={WebPublicKey}");
        using var response = await _http.CreateClient(HttpClientName).SendAsync(request, ct);
        if (response.IsSuccessStatusCode)
            return PushResult.Sent;
        // Iscrizione scaduta o tolta dal browser.
        return response.StatusCode switch
        {
            HttpStatusCode.NotFound or HttpStatusCode.Gone => PushResult.Invalid,
            HttpStatusCode.BadRequest or HttpStatusCode.RequestEntityTooLarge => PushResult.Rejected,
            _ => PushResult.Failed,
        };
    }

    /// <summary>Firma VAPID (JWT ES256) per l'origine del servizio push, valida 12 ore.</summary>
    private string VapidToken(Uri endpoint)
    {
        var unsigned = $"{Json(new { typ = "JWT", alg = "ES256" })}.{Json(new
        {
            aud = endpoint.GetLeftPart(UriPartial.Authority),
            exp = _clock.GetUtcNow().AddHours(12).ToUnixTimeSeconds(),
            sub = _contact,
        })}";
        var signature = _vapid.SignData(Encoding.ASCII.GetBytes(unsigned), HashAlgorithmName.SHA256);
        return $"{unsigned}.{Base64Url.EncodeToString(signature)}";
    }

    /// <summary>
    /// RFC 8291: chiave effimera P-256, segreto condiviso con quella dell'iscrizione, chiave e nonce ricavati con HKDF,
    /// un solo record aes128gcm (intestazione: sale, dimensione del record, chiave pubblica del server).
    /// </summary>
    internal static byte[] EncryptForBrowser(byte[] payload, byte[] userPublicKey, byte[] authSecret)
    {
        using var server = ECDiffieHellman.Create(ECCurve.NamedCurves.nistP256);
        var serverPublic = PublicKey(server.ExportParameters(false));
        using var user = ECDiffieHellman.Create(new ECParameters
        {
            Curve = ECCurve.NamedCurves.nistP256,
            Q = new ECPoint { X = userPublicKey[1..33], Y = userPublicKey[33..65] },
        });
        var shared = server.DeriveRawSecretAgreement(user.PublicKey);

        var keyInfo = Encoding.ASCII.GetBytes("WebPush: info\0").Concat(userPublicKey).Concat(serverPublic).ToArray();
        var ikm = HKDF.DeriveKey(HashAlgorithmName.SHA256, shared, 32, authSecret, keyInfo);
        var salt = RandomNumberGenerator.GetBytes(16);
        var cek = HKDF.DeriveKey(HashAlgorithmName.SHA256, ikm, 16, salt, Encoding.ASCII.GetBytes("Content-Encoding: aes128gcm\0"));
        var nonce = HKDF.DeriveKey(HashAlgorithmName.SHA256, ikm, 12, salt, Encoding.ASCII.GetBytes("Content-Encoding: nonce\0"));

        // Delimitatore dell'ultimo (e unico) record.
        var plain = payload.Append((byte)2).ToArray();
        var header = new byte[16 + 4 + 1 + serverPublic.Length];
        salt.CopyTo(header, 0);
        BinaryPrimitives.WriteUInt32BigEndian(header.AsSpan(16), 4096);
        header[20] = (byte)serverPublic.Length;
        serverPublic.CopyTo(header, 21);

        var body = new byte[header.Length + plain.Length + 16];
        header.CopyTo(body, 0);
        using var aes = new AesGcm(cek, 16);
        aes.Encrypt(nonce, plain, body.AsSpan(header.Length, plain.Length), body.AsSpan(header.Length + plain.Length));
        return body;
    }

    private static byte[] PublicKey(ECParameters parameters) => [0x04, .. parameters.Q.X!, .. parameters.Q.Y!];

    private static string Json(object value) => Base64Url.EncodeToString(JsonSerializer.SerializeToUtf8Bytes(value));
}
