using System.Collections.Concurrent;
using System.Net;
using System.Security.Cryptography;
using System.Text.Json;

namespace TravelPlanner.Tests.Infrastructure;

/// <summary>
/// Google (accesso OAuth e Firebase Cloud Messaging) e il servizio push di un browser, finti: registrano le richieste
/// e rispondono come quelli veri. Un token di FCM o un indirizzo che contiene "gone" non esiste più.
/// </summary>
public class FakePushService : HttpMessageHandler
{
    public const string TokenUrl = "https://oauth.google.test/token";
    public const string FcmUrl = "https://fcm.google.test";
    public const string ProjectId = "travel-planner-test";

    /// <summary>Chiave dell'account di servizio: il token OAuth si dà solo a un JWT firmato con questa.</summary>
    public RSA AccountKey { get; } = RSA.Create(2048);

    public record Request(HttpMethod Method, Uri Uri, Dictionary<string, string> Headers, byte[] Body);

    public ConcurrentQueue<Request> Requests { get; } = new();

    /// <summary>Servizio non raggiungibile: risponde 503 a tutto.</summary>
    public bool Down { get; set; }

    /// <summary>Dispositivi (token di FCM o indirizzo del browser) per cui il servizio risponde 503: errore temporaneo.</summary>
    public ConcurrentDictionary<string, byte> Failing { get; } = new();

    public string ServiceAccountJson => JsonSerializer.Serialize(new
    {
        type = "service_account",
        project_id = ProjectId,
        client_email = "push@travel-planner-test.iam.gserviceaccount.com",
        private_key = AccountKey.ExportPkcs8PrivateKeyPem(),
    });

    public static string GoogleServicesJson(string package) => JsonSerializer.Serialize(new
    {
        project_info = new { project_number = "123456789", project_id = ProjectId },
        client = new object[]
        {
            new { client_info = new { mobilesdk_app_id = "1:123:android:other", android_client_info = new { package_name = "altro.pacchetto" } }, api_key = new[] { new { current_key = "other" } } },
            new { client_info = new { mobilesdk_app_id = "1:123:android:abc", android_client_info = new { package_name = package } }, api_key = new[] { new { current_key = "AIza-test" } } },
        },
    });

    /// <summary>Messaggi consegnati a Firebase (richieste di invio, non quelle del token).</summary>
    public List<Request> Fcm => Requests.Where(r => r.Uri.AbsoluteUri.StartsWith(FcmUrl, StringComparison.Ordinal)).ToList();

    public List<Request> Web => Requests.Where(r => r.Uri.Host == "localhost").ToList();

    /// <summary>Aspetta che arrivino almeno <paramref name="count"/> richieste che soddisfano la condizione.</summary>
    public async Task<List<Request>> WaitAsync(Func<Request, bool> filter, int count = 1)
    {
        var until = DateTime.UtcNow.AddSeconds(15);
        while (DateTime.UtcNow < until)
        {
            var found = Requests.Where(filter).ToList();
            if (found.Count >= count)
                return found;
            await Task.Delay(50);
        }
        throw new TimeoutException($"Arrivate {Requests.Count(filter)} richieste push su {count}.");
    }

    protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct)
    {
        var body = request.Content is null ? [] : await request.Content.ReadAsByteArrayAsync(ct);
        var headers = request.Headers.Concat(request.Content?.Headers ?? Enumerable.Empty<KeyValuePair<string, IEnumerable<string>>>())
            .ToDictionary(h => h.Key, h => string.Join(", ", h.Value), StringComparer.OrdinalIgnoreCase);
        var record = new Request(request.Method, request.RequestUri!, headers, body);
        Requests.Enqueue(record);
        if (Down)
            return new HttpResponseMessage(HttpStatusCode.ServiceUnavailable);

        var uri = request.RequestUri!.AbsoluteUri;
        if (uri == TokenUrl)
            return Json(new { access_token = "google-access-token", expires_in = 3600 });
        if (uri.StartsWith(FcmUrl, StringComparison.Ordinal))
        {
            if (headers.GetValueOrDefault("Authorization") != "Bearer google-access-token")
                return new HttpResponseMessage(HttpStatusCode.Unauthorized);
            var token = JsonDocument.Parse(body).RootElement.GetProperty("message").GetProperty("token").GetString()!;
            if (Failing.ContainsKey(token))
                return new HttpResponseMessage(HttpStatusCode.ServiceUnavailable);
            if (token.Contains("rejected") || token.Contains("malformed"))
                return new HttpResponseMessage(HttpStatusCode.BadRequest)
                {
                    Content = new StringContent(token.Contains("rejected") ? "Android message is too big" : "The registration token is not a valid FCM registration token"),
                };
            return token.Contains("gone") ? new HttpResponseMessage(HttpStatusCode.NotFound) : Json(new { name = "projects/x/messages/1" });
        }
        if (Failing.ContainsKey(uri))
            return new HttpResponseMessage(HttpStatusCode.ServiceUnavailable);
        return uri.Contains("gone") ? new HttpResponseMessage(HttpStatusCode.Gone) : new HttpResponseMessage(HttpStatusCode.Created);
    }

    private static HttpResponseMessage Json(object value) => new(HttpStatusCode.OK)
    {
        Content = new StringContent(JsonSerializer.Serialize(value), System.Text.Encoding.UTF8, "application/json"),
    };
}
