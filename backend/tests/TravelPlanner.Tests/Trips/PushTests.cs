using System.Buffers.Binary;
using System.Buffers.Text;
using System.Net;
using System.Net.Http.Json;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Notifications;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Notifications;
using TravelPlanner.Domain.Trips;
using TravelPlanner.Infrastructure.Push;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Trips;

public class PushTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private record Message(string Id, string? Trip, string Title, string Body, string Route);

    private static async Task<TripDto> Read(HttpResponseMessage response)
    {
        Assert.True(response.IsSuccessStatusCode, await response.Content.ReadAsStringAsync());
        return (await response.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
    }

    /// <summary>Viaggio "Napoli" con un'altra partecipante (Editor), che riceve le notifiche.</summary>
    private async Task<(HttpClient Owner, HttpClient Editor, Guid EditorId, TripDto Trip)> SharedTripAsync()
    {
        var (owner, _) = await factory.CreateUserAsync();
        var (editor, editorUser) = await factory.CreateUserAsync();
        var trip = await Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Napoli", startDate = "2027-05-01", endDate = "2027-05-02" }));
        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = editorUser.Email, role = "Editor" }));
        return (owner, editor, editorUser.Id, trip);
    }

    private static Task<HttpResponseMessage> AddStopAsync(HttpClient client, TripDto trip, string name) =>
        client.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/stops", new { name, latitude = 40.85, longitude = 14.25 });

    private static string NewToken() => $"fcm-token-{Guid.NewGuid():N}";

    private static async Task RegisterPhoneAsync(HttpClient client, string token, byte[] key, string language = "it")
    {
        var response = await client.PutAsJsonAsync("/api/push", new { kind = "Fcm", address = token, key = Convert.ToBase64String(key), language });
        Assert.Equal(HttpStatusCode.NoContent, response.StatusCode);
    }

    private static Message OpenPhoneMessage(FakePushService.Request request, byte[] key)
    {
        var sealed_ = Convert.FromBase64String(JsonDocument.Parse(request.Body).RootElement.GetProperty("message").GetProperty("data").GetProperty("c").GetString()!);
        var plain = new byte[sealed_.Length - 28];
        using var aes = new AesGcm(key, 16);
        aes.Decrypt(sealed_.AsSpan(0, 12), sealed_.AsSpan(12, plain.Length), sealed_.AsSpan(12 + plain.Length), plain);
        return JsonSerializer.Deserialize<Message>(plain, ApiJson.Options)!;
    }

    private static string TokenOf(FakePushService.Request request) =>
        JsonDocument.Parse(request.Body).RootElement.GetProperty("message").GetProperty("token").GetString()!;

    private static bool ToPhone(FakePushService.Request request, string token) =>
        request.Uri.AbsoluteUri.StartsWith(FakePushService.FcmUrl, StringComparison.Ordinal) && TokenOf(request) == token;

    /// <summary>Il messaggio arrivato al telefono che soddisfa la condizione (prima possono arrivarne altri, es. l'aggiunta al viaggio).</summary>
    private async Task<(FakePushService.Request Request, Message Message)> PhoneMessageAsync(string token, byte[] key, Func<Message, bool> match)
    {
        for (var i = 0; i < 300; i++)
        {
            foreach (var request in factory.Push.Requests.Where(r => ToPhone(r, token)))
                if (OpenPhoneMessage(request, key) is var message && match(message))
                    return (request, message);
            await Task.Delay(50);
        }
        throw new TimeoutException("Messaggio non arrivato al telefono.");
    }

    /// <summary>Browser che si iscrive: chiavi dell'iscrizione come le crea il browser.</summary>
    private sealed class Browser : IDisposable
    {
        public ECDiffieHellman Key { get; } = ECDiffieHellman.Create(ECCurve.NamedCurves.nistP256);
        public byte[] Auth { get; } = RandomNumberGenerator.GetBytes(16);
        public string Endpoint { get; init; } = $"http://localhost/push/{Guid.NewGuid():N}";

        public byte[] PublicKey
        {
            get
            {
                var q = Key.ExportParameters(false).Q;
                return [0x04, .. q.X!, .. q.Y!];
            }
        }

        /// <summary>RFC 8291 dal lato del browser.</summary>
        public Message Decrypt(byte[] body)
        {
            var salt = body[..16];
            var recordSize = BinaryPrimitives.ReadUInt32BigEndian(body.AsSpan(16));
            Assert.Equal(4096u, recordSize);
            var serverKey = body[21..(21 + body[20])];
            using var server = ECDiffieHellman.Create(new ECParameters
            {
                Curve = ECCurve.NamedCurves.nistP256,
                Q = new ECPoint { X = serverKey[1..33], Y = serverKey[33..65] },
            });
            var shared = Key.DeriveRawSecretAgreement(server.PublicKey);
            var info = Encoding.ASCII.GetBytes("WebPush: info\0").Concat(PublicKey).Concat(serverKey).ToArray();
            var ikm = HKDF.DeriveKey(HashAlgorithmName.SHA256, shared, 32, Auth, info);
            var cek = HKDF.DeriveKey(HashAlgorithmName.SHA256, ikm, 16, salt, Encoding.ASCII.GetBytes("Content-Encoding: aes128gcm\0"));
            var nonce = HKDF.DeriveKey(HashAlgorithmName.SHA256, ikm, 12, salt, Encoding.ASCII.GetBytes("Content-Encoding: nonce\0"));
            var cipher = body[(21 + serverKey.Length)..];
            var plain = new byte[cipher.Length - 16];
            using var aes = new AesGcm(cek, 16);
            aes.Decrypt(nonce, cipher.AsSpan(0, plain.Length), cipher.AsSpan(plain.Length), plain);
            Assert.Equal(2, plain[^1]);
            return JsonSerializer.Deserialize<Message>(plain.AsSpan(0, plain.Length - 1), ApiJson.Options)!;
        }

        public void Dispose() => Key.Dispose();
    }

    private static Task<HttpResponseMessage> SubscribeAsync(HttpClient client, Browser browser, string language = "en") =>
        client.PutAsJsonAsync("/api/push", new
        {
            kind = "Web",
            address = browser.Endpoint,
            key = Base64Url.EncodeToString(browser.PublicKey),
            auth = Base64Url.EncodeToString(browser.Auth),
            language,
        });

    private async Task<T> InScopeAsync<T>(Func<IServiceProvider, Task<T>> action)
    {
        using var scope = factory.Services.CreateScope();
        return await action(scope.ServiceProvider);
    }

    [Fact]
    public async Task Config_GivesFirebaseOfTheAndroidAppAndTheWebKey()
    {
        var client = await factory.CreateUserClientAsync();
        var config = (await client.GetFromJsonAsync<PushConfigDto>("/api/push/config", ApiJson.Options))!;
        Assert.Equal(new FirebaseAppOptions("AIza-test", "1:123:android:abc", "123456789", FakePushService.ProjectId), config.Android);
        var key = Base64Url.DecodeFromChars(config.WebKey);
        Assert.Equal((65, (byte)4), (key.Length, key[0]));
        // Solo con l'accesso.
        Assert.Equal(HttpStatusCode.Unauthorized, (await factory.CreateClient().GetAsync("/api/push/config")).StatusCode);
    }

    [Fact]
    public async Task Phone_ReceivesTheTextEncryptedForItsKey_InItsLanguage()
    {
        var (owner, editor, _, trip) = await SharedTripAsync();
        var key = RandomNumberGenerator.GetBytes(32);
        var token = NewToken();
        await RegisterPhoneAsync(editor, token, key);

        await Read(await AddStopAsync(owner, trip, "Castel dell'Ovo"));
        var (first, message) = await PhoneMessageAsync(token, key, m => m.Body.Contains("programma"));
        Assert.Equal($"/v1/projects/{FakePushService.ProjectId}/messages:send", first.Uri.AbsolutePath);
        var root = JsonDocument.Parse(first.Body).RootElement.GetProperty("message");
        // Solo dati, ad alta priorità: niente testo in chiaro per Google.
        Assert.False(root.TryGetProperty("notification", out _));
        Assert.Equal("high", root.GetProperty("android").GetProperty("priority").GetString());
        Assert.DoesNotContain("Napoli", Encoding.UTF8.GetString(first.Body));
        // Il token OAuth viene da un JWT firmato con la chiave dell'account di servizio.
        var assertion = Encoding.ASCII.GetString(factory.Push.Requests.First(r => r.Uri.AbsoluteUri == FakePushService.TokenUrl).Body);
        var jwt = Uri.UnescapeDataString(assertion.Split("assertion=")[1]).Split('.');
        Assert.True(factory.Push.AccountKey.VerifyData(Encoding.ASCII.GetBytes($"{jwt[0]}.{jwt[1]}"), Base64Url.DecodeFromChars(jwt[2]),
            HashAlgorithmName.SHA256, RSASignaturePadding.Pkcs1));

        Assert.Equal("Napoli", message.Title);
        Assert.EndsWith("ha modificato il programma", message.Body);
        Assert.Equal($"/trips/{trip.Id}?section=plan", message.Route);
        Assert.Equal(trip.Id.ToString(), message.Trip);

        // La seconda modifica fa crescere la stessa notifica: stesso id, testo nuovo (e data nuova: l'orologio dei
        // test è fermo).
        factory.Clock.Advance(TimeSpan.FromSeconds(1));
        await Read(await AddStopAsync(owner, trip, "Spaccanapoli"));
        var (_, second) = await PhoneMessageAsync(token, key, m => m.Body.EndsWith("ha fatto 2 modifiche al programma"));
        Assert.Equal(message.Id, second.Id);

        // Chi modifica non riceve nulla per le proprie modifiche, e una notifica letta non riparte.
        await editor.PostAsJsonAsync("/api/notifications/read", new { });
        var sent = await InScopeAsync(sp => sp.GetRequiredService<PushService>().SendPendingAsync(trip.Members.Single(m => m.Role == TripRole.Editor).UserId));
        Assert.Equal(0, sent);
    }

    [Fact]
    public async Task Browser_ReceivesWebPush_EncryptedAndSigned()
    {
        var (owner, editor, editorId, trip) = await SharedTripAsync();
        using var browser = new Browser();
        Assert.Equal(HttpStatusCode.NoContent, (await SubscribeAsync(editor, browser)).StatusCode);
        var ownerId = trip.Members.Single(m => m.Role == TripRole.Owner).UserId;

        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses", new
        {
            description = "Pizza", category = "Food", amount = 1234.5m, currency = "EUR", paidByUserId = ownerId, splitBetween = new[] { ownerId, editorId },
        }));
        FakePushService.Request? request = null;
        Message? message = null;
        for (var i = 0; i < 300 && message is null; i++)
        {
            await Task.Delay(50);
            request = factory.Push.Requests.FirstOrDefault(r => r.Uri.AbsoluteUri == browser.Endpoint && browser.Decrypt(r.Body).Body.Contains("Pizza"));
            message = request is null ? null : browser.Decrypt(request.Body);
        }
        Assert.NotNull(message);
        Assert.Equal("aes128gcm", request!.Headers["Content-Encoding"]);
        Assert.Equal("86400", request.Headers["TTL"]);
        Assert.EndsWith("added the expense “Pizza” (€1,234.50)", message.Body);
        Assert.Equal($"/trips/{trip.Id}?section=budget", message.Route);

        // VAPID: JWT ES256 per l'origine del servizio push, firmato con la chiave pubblicata in /api/push/config.
        var config = (await editor.GetFromJsonAsync<PushConfigDto>("/api/push/config", ApiJson.Options))!;
        var vapid = request.Headers["Authorization"];
        Assert.EndsWith($", k={config.WebKey}", vapid);
        var jwt = vapid["vapid t=".Length..vapid.IndexOf(',')].Split('.');
        var claims = JsonDocument.Parse(Base64Url.DecodeFromChars(jwt[1])).RootElement;
        Assert.Equal("http://localhost", claims.GetProperty("aud").GetString());
        Assert.Equal(ApiFactory.WebAppUrl, claims.GetProperty("sub").GetString());
        var publicKey = Base64Url.DecodeFromChars(config.WebKey);
        using var verifier = ECDsa.Create(new ECParameters
        {
            Curve = ECCurve.NamedCurves.nistP256,
            Q = new ECPoint { X = publicKey[1..33], Y = publicKey[33..65] },
        });
        Assert.True(verifier.VerifyData(Encoding.ASCII.GetBytes($"{jwt[0]}.{jwt[1]}"), Base64Url.DecodeFromChars(jwt[2]), HashAlgorithmName.SHA256));
    }

    [Fact]
    public async Task GoneDevices_AreRemoved_AndRemovedOnesReceiveNothing()
    {
        var (owner, editor, editorId, trip) = await SharedTripAsync();
        var key = RandomNumberGenerator.GetBytes(32);
        var gonePhone = $"gone-{NewToken()}";
        await RegisterPhoneAsync(editor, gonePhone, key);
        using var goneBrowser = new Browser { Endpoint = $"http://localhost/push/gone-{Guid.NewGuid():N}" };
        await SubscribeAsync(editor, goneBrowser);
        var phone = NewToken();
        await RegisterPhoneAsync(editor, phone, key, "es");

        await Read(await AddStopAsync(owner, trip, "Vesuvio"));
        await factory.Push.WaitAsync(r => r.Uri.AbsoluteUri == goneBrowser.Endpoint);
        await PhoneMessageAsync(phone, key, m => m.Body.EndsWith("ha modificado el itinerario"));
        await factory.Push.WaitAsync(r => ToPhone(r, gonePhone));
        await WaitForTargetsAsync(editorId, 1);

        // Notifiche spente sul telefono, anche dopo l'uscita dall'account: serve la chiave del dispositivo.
        var anonymous = factory.CreateClient();
        Assert.Equal(HttpStatusCode.NotFound, (await anonymous.PostAsJsonAsync("/api/push/remove", new { address = phone, key = Convert.ToBase64String(new byte[32]) })).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await anonymous.PostAsJsonAsync("/api/push/remove", new { address = phone })).StatusCode);
        await WaitForTargetsAsync(editorId, 1);
        Assert.Equal(HttpStatusCode.NoContent, (await anonymous.PostAsJsonAsync("/api/push/remove", new { address = phone, key = Convert.ToBase64String(key) })).StatusCode);
        await WaitForTargetsAsync(editorId, 0);
        // Già tolto: niente da fare.
        Assert.Equal(HttpStatusCode.NoContent, (await anonymous.PostAsJsonAsync("/api/push/remove", new { address = phone })).StatusCode);

        using var browser = new Browser();
        await SubscribeAsync(editor, browser);
        await WaitForTargetsAsync(editorId, 1);
        Assert.Equal(HttpStatusCode.NotFound, (await anonymous.PostAsJsonAsync("/api/push/remove", new { address = browser.Endpoint, key = Base64Url.EncodeToString(new byte[16]) })).StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, (await anonymous.PostAsJsonAsync("/api/push/remove", new { address = browser.Endpoint, key = Base64Url.EncodeToString(browser.Auth) })).StatusCode);
        await WaitForTargetsAsync(editorId, 0);
    }

    private async Task WaitForTargetsAsync(Guid userId, int count)
    {
        for (var i = 0; i < 200; i++)
        {
            if (await InScopeAsync(sp => sp.GetRequiredService<IAppDbContext>().PushTargets.CountAsync(t => t.UserId == userId)) == count)
                return;
            await Task.Delay(50);
        }
        Assert.Fail($"Dispositivi dell'utente diversi da {count}");
    }

    [Fact]
    public async Task Registration_IsValidated_AndMovesWithTheDevice()
    {
        var (client, user) = await factory.CreateUserAsync();
        async Task<HttpStatusCode> Put(object body) => (await client.PutAsJsonAsync("/api/push", body)).StatusCode;
        var key = Convert.ToBase64String(RandomNumberGenerator.GetBytes(32));
        using var browser = new Browser();
        var p256dh = Base64Url.EncodeToString(browser.PublicKey);
        var auth = Base64Url.EncodeToString(browser.Auth);

        Assert.Equal(HttpStatusCode.BadRequest, await Put(new { kind = "Fcm", address = NewToken(), key, language = "de" }));
        Assert.Equal(HttpStatusCode.BadRequest, await Put(new { kind = "Fcm", address = "corto", key, language = "it" }));
        Assert.Equal(HttpStatusCode.BadRequest, await Put(new { kind = "Fcm", address = NewToken(), key = "non-base64!", language = "it" }));
        Assert.Equal(HttpStatusCode.BadRequest, await Put(new { kind = "Fcm", address = NewToken(), key = Convert.ToBase64String(new byte[16]), language = "it" }));
        Assert.Equal(HttpStatusCode.BadRequest, await Put(new { address = NewToken(), key, language = "it" }));
        // Solo i servizi push dei browser: il server non chiama indirizzi qualsiasi.
        Assert.Equal(HttpStatusCode.BadRequest, await Put(new { kind = "Web", address = "https://evil.example/push", key = p256dh, auth, language = "it" }));
        Assert.Equal(HttpStatusCode.BadRequest, await Put(new { kind = "Web", address = "http://fcm.googleapis.com/fcm/send/x", key = p256dh, auth, language = "it" }));
        Assert.Equal(HttpStatusCode.BadRequest, await Put(new { kind = "Web", address = browser.Endpoint, key = Base64Url.EncodeToString(new byte[65]), auth, language = "it" }));
        Assert.Equal(HttpStatusCode.BadRequest, await Put(new { kind = "Web", address = browser.Endpoint, key = p256dh, language = "it" }));
        Assert.Equal(HttpStatusCode.NoContent, await Put(new { kind = "Web", address = "https://fcm.googleapis.com/fcm/send/abc", key = p256dh, auth, language = "it" }));
        Assert.Equal(HttpStatusCode.NoContent, await Put(new { kind = "Web", address = "https://web.push.apple.com/abc", key = p256dh, auth, language = "it" }));

        // Chi conosce solo l'indirizzo del telefono di un altro non se lo prende: serve la chiave del dispositivo.
        var token = NewToken();
        Assert.Equal(HttpStatusCode.NoContent, await Put(new { kind = "Fcm", address = token, key, language = "it" }));
        var (other, otherUser) = await factory.CreateUserAsync();
        var stolen = await other.PutAsJsonAsync("/api/push", new { kind = "Fcm", address = token, key = Convert.ToBase64String(RandomNumberGenerator.GetBytes(32)), language = "en" });
        Assert.Equal(HttpStatusCode.Conflict, stolen.StatusCode);
        var stolenBrowser = await other.PutAsJsonAsync("/api/push", new
        {
            kind = "Web", address = "https://fcm.googleapis.com/fcm/send/abc", key = p256dh, auth = Base64Url.EncodeToString(RandomNumberGenerator.GetBytes(16)), language = "en",
        });
        Assert.Equal(HttpStatusCode.Conflict, stolenBrowser.StatusCode);
        Assert.Equal(user.Id, (await InScopeAsync(sp => sp.GetRequiredService<IAppDbContext>().PushTargets.SingleAsync(t => t.Address == token))).UserId);

        // Lo stesso telefono (stessa chiave) con un altro account: la registrazione passa al nuovo.
        await RegisterPhoneAsync(other, token, Convert.FromBase64String(key), "en");
        var target = await InScopeAsync(sp => sp.GetRequiredService<IAppDbContext>().PushTargets.SingleAsync(t => t.Address == token));
        Assert.Equal((otherUser.Id, "en"), (target.UserId, target.Language));
        Assert.Equal(2, await InScopeAsync(sp => sp.GetRequiredService<IAppDbContext>().PushTargets.CountAsync(t => t.UserId == user.Id)));
        // Stesso browser (stessa iscrizione) con un altro account: anche.
        Assert.Equal(HttpStatusCode.NoContent, (await other.PutAsJsonAsync("/api/push", new
        {
            kind = "Web", address = "https://fcm.googleapis.com/fcm/send/abc", key = p256dh, auth, language = "en",
        })).StatusCode);
    }

    [Fact]
    public async Task OldDevices_AndThoseOfBlockedAccounts_AreCleanedUp()
    {
        var (client, user) = await factory.CreateUserAsync();
        await RegisterPhoneAsync(client, NewToken(), RandomNumberGenerator.GetBytes(32));
        var (blocked, blockedUser) = await factory.CreateUserAsync();
        await RegisterPhoneAsync(blocked, NewToken(), RandomNumberGenerator.GetBytes(32));
        await InScopeAsync(sp => sp.GetRequiredService<IAppDbContext>().Users.Where(u => u.Id == blockedUser.Id)
            .ExecuteUpdateAsync(s => s.SetProperty(u => u.IsActive, false)));

        await InScopeAsync(sp => sp.GetRequiredService<PushService>().CleanupAsync());
        var db = factory.Services.CreateScope().ServiceProvider.GetRequiredService<IAppDbContext>();
        Assert.Equal(1, await db.PushTargets.CountAsync(t => t.UserId == user.Id));
        Assert.Equal(0, await db.PushTargets.CountAsync(t => t.UserId == blockedUser.Id));

        // Un mese senza registrarsi: la sessione di quel telefono non può più rinnovarsi.
        await db.PushTargets.Where(t => t.UserId == user.Id).ExecuteUpdateAsync(s => s.SetProperty(t => t.SeenAt, factory.Clock.GetUtcNow().AddDays(-32)));
        await InScopeAsync(sp => sp.GetRequiredService<PushService>().CleanupAsync());
        Assert.Equal(0, await db.PushTargets.CountAsync(t => t.UserId == user.Id));
    }

    [Fact]
    public async Task UnreachableService_DoesNotLoseTheDevice()
    {
        var (owner, editor, editorId, trip) = await SharedTripAsync();
        var token = NewToken();
        await RegisterPhoneAsync(editor, token, RandomNumberGenerator.GetBytes(32));
        factory.Push.Down = true;
        try
        {
            await Read(await AddStopAsync(owner, trip, "Pompei"));
            await factory.Push.WaitAsync(r => ToPhone(r, token));
        }
        finally
        {
            factory.Push.Down = false;
        }
        await WaitForTargetsAsync(editorId, 1);
    }

    /// <summary>La notifica delle modifiche al programma per l'utente, dopo il primo invio del servizio in background.</summary>
    private async Task<Notification> FirstAttemptAsync(Guid userId)
    {
        for (var i = 0; i < 300; i++)
        {
            var n = await InScopeAsync(sp => sp.GetRequiredService<IAppDbContext>().Notifications.AsNoTracking()
                .FirstOrDefaultAsync(n => n.UserId == userId && n.Kind == NotificationKind.TripChanged && n.PushAttemptAt != null));
            if (n is not null)
                return n;
            await Task.Delay(50);
        }
        throw new TimeoutException("Notifica non ancora tentata.");
    }

    private Task<Notification> NotificationAsync(Guid id) =>
        InScopeAsync(sp => sp.GetRequiredService<IAppDbContext>().Notifications.AsNoTracking().SingleAsync(n => n.Id == id));

    /// <summary>Arriva l'ora del nuovo tentativo (l'orologio non va avanti: scadrebbero le sessioni degli altri test).</summary>
    private Task DueAsync(Guid id) => InScopeAsync(sp => sp.GetRequiredService<IAppDbContext>().Notifications.Where(n => n.Id == id)
        .ExecuteUpdateAsync(s => s.SetProperty(n => n.PushRetryAt, factory.Clock.GetUtcNow())));

    private Task<int> SendPendingAsync(Guid userId) => InScopeAsync(sp => sp.GetRequiredService<PushService>().SendPendingAsync(userId));

    private List<Message> PhoneMessages(string token, byte[] key, Guid notificationId) =>
        [.. factory.Push.Requests.Where(r => ToPhone(r, token)).Select(r => OpenPhoneMessage(r, key)).Where(m => m.Id == notificationId.ToString())];

    [Fact]
    public async Task TemporaryErrors_AreRetried_OnlyForDevicesThatMissedTheNotification()
    {
        var (owner, editor, editorId, trip) = await SharedTripAsync();
        var key = RandomNumberGenerator.GetBytes(32);
        var phone = NewToken();
        var flaky = NewToken();
        await RegisterPhoneAsync(editor, phone, key);
        await RegisterPhoneAsync(editor, flaky, key);
        factory.Push.Failing[flaky] = 0;
        try
        {
            await Read(await AddStopAsync(owner, trip, "Vesuvio"));
            var n = await FirstAttemptAsync(editorId);
            Assert.Null(n.PushedAt);
            Assert.Equal(1, n.PushAttempts);
            Assert.Equal(n.CreatedAt + PushService.RetryDelays[0], n.PushRetryAt);
            Assert.Single(PhoneMessages(phone, key, n.Id));

            // Prima dell'ora del nuovo tentativo non parte niente; poi il servizio sbaglia ancora.
            Assert.Equal(0, await SendPendingAsync(editorId));
            await DueAsync(n.Id);
            Assert.Equal(0, await SendPendingAsync(editorId));
            Assert.Equal(2, (await NotificationAsync(n.Id)).PushAttempts);

            // Tornato il servizio, la riceve solo il dispositivo che non l'aveva avuta.
            factory.Push.Failing.TryRemove(flaky, out _);
            await DueAsync(n.Id);
            Assert.Equal(1, await SendPendingAsync(editorId));
            Assert.Single(PhoneMessages(phone, key, n.Id));
            // Tre richieste al dispositivo instabile: le due fallite e quella arrivata.
            Assert.Equal(3, PhoneMessages(flaky, key, n.Id).Count);
            n = await NotificationAsync(n.Id);
            Assert.Equal(n.CreatedAt, n.PushedAt);
            Assert.Equal(0, await SendPendingAsync(editorId));
        }
        finally
        {
            factory.Push.Failing.TryRemove(flaky, out _);
        }
    }

    [Fact]
    public async Task TemporaryErrors_GiveUpAfterTheLastRetry()
    {
        var (owner, editor, editorId, trip) = await SharedTripAsync();
        var flaky = NewToken();
        await RegisterPhoneAsync(editor, flaky, RandomNumberGenerator.GetBytes(32));
        factory.Push.Failing[flaky] = 0;
        try
        {
            await Read(await AddStopAsync(owner, trip, "Pompei"));
            var n = await FirstAttemptAsync(editorId);
            foreach (var _ in PushService.RetryDelays)
            {
                await DueAsync(n.Id);
                Assert.Equal(0, await SendPendingAsync(editorId));
            }
            n = await NotificationAsync(n.Id);
            Assert.Equal(n.CreatedAt, n.PushedAt);
            Assert.Equal(PushService.RetryDelays.Length + 1, factory.Push.Requests.Count(r => ToPhone(r, flaky)));

            // Il dispositivo resta (l'errore era temporaneo) e non si riprova più.
            await DueAsync(n.Id);
            Assert.Equal(0, await SendPendingAsync(editorId));
            Assert.Equal(PushService.RetryDelays.Length + 1, factory.Push.Requests.Count(r => ToPhone(r, flaky)));
            await WaitForTargetsAsync(editorId, 1);
        }
        finally
        {
            factory.Push.Failing.TryRemove(flaky, out _);
        }
    }

    [Theory]
    [InlineData("it")]
    [InlineData("en")]
    [InlineData("es")]
    public void Texts_ExistForEveryKind(string language)
    {
        var trip = Guid.NewGuid();
        foreach (var kind in Enum.GetValues<NotificationKind>())
        {
            var n = new Notification
            {
                Kind = kind, TripId = trip, TripName = "Roma", ActorName = "Bea", Subject = "2027-05-02", Detail = "14:00",
                Amount = 10m, Currency = "EUR", Role = TripRole.Editor, CreatedAt = new DateTimeOffset(2027, 5, 1, 20, 0, 0, TimeSpan.Zero),
            };
            var body = PushTexts.Body(n, language);
            Assert.False(string.IsNullOrWhiteSpace(body), $"{kind} in {language}");
            Assert.DoesNotContain("{", body);
        }
    }

    [Fact]
    public void Texts_FollowTheApp()
    {
        var trip = Guid.NewGuid();
        Notification N(NotificationKind kind, string? subject = null, string actor = "Bea") => new()
        {
            Kind = kind, TripId = trip, TripName = "Roma", ActorName = actor, Subject = subject, Detail = "14:00", Count = 3,
            Role = TripRole.Viewer, CreatedAt = new DateTimeOffset(2027, 5, 1, 22, 30, 0, TimeSpan.Zero),
        };
        Assert.Equal("Bea ha fatto 3 modifiche al programma", PushTexts.Body(N(NotificationKind.TripChanged), "it"));
        Assert.Equal("Account eliminato ti ha aggiunto al viaggio (Può vedere)", PushTexts.Body(N(NotificationKind.MemberAdded, actor: ""), "it"));
        // Pioggia: la sera prima è "domani" nel fuso del viaggio, anche se in UTC è ancora lo stesso giorno.
        var rome = TimeZoneInfo.FindSystemTimeZoneById("Europe/Rome");
        Assert.Equal("Rain expected today from 14:00: 3 outdoor stops", PushTexts.Body(N(NotificationKind.RainExpected, "2027-05-02"), "en", rome));
        Assert.Equal("Lluvia prevista mañana desde las 14:00: 3 paradas al aire libre", PushTexts.Body(N(NotificationKind.RainExpected, "2027-05-02"), "es"));
        Assert.Contains("mag", PushTexts.Body(N(NotificationKind.RainExpected, "2027-05-09"), "it"));

        Assert.Equal("1.234,50 €", PushTexts.Money(1234.5m, "EUR", "it"));
        Assert.Equal("−12,00 CHF", PushTexts.Money(-12m, "CHF", "es"));
        Assert.Equal("SEK 120.00", PushTexts.Money(120m, "SEK", "en"));
        Assert.Equal("$5.00", PushTexts.Money(5m, "USD", "en"));

        Assert.Equal("/notifications", PushTexts.Route(N(NotificationKind.MemberRemoved)));
        Assert.Equal("/notifications", PushTexts.Route(new Notification { Kind = NotificationKind.TripDeleted, TripName = "Roma", ActorName = "Bea" }));
        Assert.Equal($"/trips/{trip}?section=lists", PushTexts.Route(N(NotificationKind.ChecklistAssigned)));
        Assert.Equal($"/trips/{trip}?section=documents", PushTexts.Route(N(NotificationKind.AttachmentAdded)));
        Assert.Equal($"/trips/{trip}?section=proposals", PushTexts.Route(N(NotificationKind.ProposalClosed)));
        Assert.Equal($"/trips/{trip}?section=plan&date=2027-05-02", PushTexts.Route(N(NotificationKind.RainExpected, "2027-05-02")));
        Assert.Equal($"/trips/{trip}", PushTexts.Route(N(NotificationKind.MemberAdded)));
    }

    [Fact]
    public void FirebaseApp_IsTheOneOfThePackage()
    {
        var json = FakePushService.GoogleServicesJson("io.github.denisferrero.travelplanner");
        Assert.Equal("1:123:android:abc", PushTransport.ParseFirebaseApp(json, "io.github.denisferrero.travelplanner").AppId);
        Assert.Throws<InvalidOperationException>(() => PushTransport.ParseFirebaseApp(json, "un.altro.pacchetto"));
        Assert.Throws<InvalidOperationException>(() => PushTransport.ParseFirebaseApp("{}", "io.github.denisferrero.travelplanner"));
    }
}
