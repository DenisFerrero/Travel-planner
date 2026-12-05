using System.Collections.Concurrent;
using System.Net;
using System.Net.Http.Json;
using Microsoft.AspNetCore.Http.Connections;
using Microsoft.AspNetCore.SignalR;
using Microsoft.AspNetCore.SignalR.Client;
using Microsoft.Extensions.DependencyInjection;
using TravelPlanner.Api.Realtime;
using TravelPlanner.Application.Realtime;
using TravelPlanner.Application.Trips;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Trips;

public class RealtimeTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    /// <summary>Client dell'hub con gli eventi ricevuti, in ordine.</summary>
    private sealed class Listener : IAsyncDisposable
    {
        public required HubConnection Connection { get; init; }

        public ConcurrentQueue<TripChangedEvent> Changes { get; } = new();

        public ConcurrentQueue<PresenceDto> Presences { get; } = new();

        public ConcurrentQueue<string> Notices { get; } = new();

        public async Task<T> WaitAsync<T>(Func<T?> probe, string what) where T : class
        {
            for (var i = 0; i < 100; i++)
            {
                if (probe() is { } value)
                    return value;
                await Task.Delay(50);
            }
            throw new TimeoutException($"Nessun evento: {what}");
        }

        public ValueTask DisposeAsync() => Connection.DisposeAsync();
    }

    private async Task<Listener> ConnectAsync(HttpClient client)
    {
        var token = client.DefaultRequestHeaders.Authorization!.Parameter!;
        var connection = new HubConnectionBuilder()
            .WithUrl(new Uri(factory.Server.BaseAddress, "/hubs/trips"), options =>
            {
                options.HttpMessageHandlerFactory = _ => factory.Server.CreateHandler();
                options.Transports = HttpTransportType.LongPolling;
                options.AccessTokenProvider = () => Task.FromResult<string?>(token);
            })
            .AddJsonProtocol(o => o.PayloadSerializerOptions.Converters.Add(new System.Text.Json.Serialization.JsonStringEnumConverter()))
            .Build();
        var listener = new Listener { Connection = connection };
        connection.On<TripChangedEvent>(nameof(ITripClient.TripChanged), e => listener.Changes.Enqueue(e));
        connection.On<PresenceDto>(nameof(ITripClient.Presence), p => listener.Presences.Enqueue(p));
        connection.On<Guid>(nameof(ITripClient.TripDeleted), _ => listener.Notices.Enqueue("deleted"));
        connection.On<Guid>(nameof(ITripClient.AccessRevoked), _ => listener.Notices.Enqueue("revoked"));
        await connection.StartAsync();
        return listener;
    }

    private static async Task<TripDto> CreateSharedTripAsync(HttpClient owner, string memberEmail, string role = "Editor")
    {
        var created = await owner.PostAsJsonAsync("/api/trips", new { name = "Insieme", startDate = "2027-05-01", endDate = "2027-05-02" });
        var trip = (await created.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
        var shared = await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = memberEmail, role });
        return (await shared.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
    }

    [Fact]
    public async Task ChangesReachTheOtherParticipants_WithPresence()
    {
        var (owner, ownerUser) = await factory.CreateUserAsync();
        var (editor, editorUser) = await factory.CreateUserAsync();
        var trip = await CreateSharedTripAsync(owner, editorUser.Email);
        var day = trip.Days[0];

        await using var editorHub = await ConnectAsync(editor);
        var joined = await editorHub.Connection.InvokeAsync<PresenceDto>("JoinTrip", trip.Id, day.Id);
        Assert.Equal([editorUser.Id], joined.Viewers.Select(v => v.UserId));

        await using var ownerHub = await ConnectAsync(owner);
        await ownerHub.Connection.InvokeAsync<PresenceDto>("JoinTrip", trip.Id, (Guid?)null);
        var both = await editorHub.WaitAsync(() => editorHub.Presences.LastOrDefault(p => p.Viewers.Count == 2), "presenza di entrambi");
        Assert.Equal(day.Id, both.Viewers.Single(v => v.UserId == editorUser.Id).DayId);

        await ownerHub.Connection.InvokeAsync("ViewDay", trip.Id, trip.Days[1].Id);
        await editorHub.WaitAsync(() => editorHub.Presences.LastOrDefault(p => p.Viewers.Any(v => v.UserId == ownerUser.Id && v.DayId == trip.Days[1].Id)), "giornata del proprietario");

        var response = await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{day.Id}/stops", new { name = "Mole", latitude = 45.069, longitude = 7.693 });
        var updated = (await response.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;

        var change = await editorHub.WaitAsync(() => editorHub.Changes.LastOrDefault(), "modifica");
        Assert.Equal((trip.Id, updated.Version, ownerUser.Id), (change.TripId, change.Version, change.UserId));
        Assert.Contains("day", change.Entities);

        // Chi esce non compare più.
        await ownerHub.Connection.StopAsync();
        await editorHub.WaitAsync(() => editorHub.Presences.LastOrDefault() is { Viewers.Count: 1 } p ? p : null, "uscita del proprietario");
    }

    [Fact]
    public async Task OnlyParticipantsCanJoin_AndRemovedMembersAreNotified()
    {
        var (owner, _) = await factory.CreateUserAsync();
        var (viewer, viewerUser) = await factory.CreateUserAsync();
        var (stranger, _) = await factory.CreateUserAsync();
        var trip = await CreateSharedTripAsync(owner, viewerUser.Email, "Viewer");

        await using var strangerHub = await ConnectAsync(stranger);
        await Assert.ThrowsAsync<HubException>(() => strangerHub.Connection.InvokeAsync<PresenceDto>("JoinTrip", trip.Id, (Guid?)null));

        await using var viewerHub = await ConnectAsync(viewer);
        await viewerHub.Connection.InvokeAsync<PresenceDto>("JoinTrip", trip.Id, (Guid?)null);
        Assert.Equal(HttpStatusCode.NoContent, (await owner.DeleteAsync($"/api/trips/{trip.Id}/members/{viewerUser.Id}")).StatusCode);
        await viewerHub.WaitAsync(() => viewerHub.Notices.Contains("revoked") ? "ok" : null, "accesso revocato");

        // Tolto dal gruppo: le modifiche successive non gli arrivano più.
        var before = viewerHub.Changes.Count;
        await owner.PatchAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}", new { title = "Dopo", startTime = "09:00" });
        await Task.Delay(300);
        Assert.Equal(before, viewerHub.Changes.Count);
    }

    [Fact]
    public async Task BlockedAccount_IsDisconnectedAtOnce()
    {
        // Con una scheda aperta un utente bloccato continuava a ricevere presenze e modifiche fino alla riconnessione.
        var admin = factory.CreateAuthenticatedClient(
            (await factory.LoginAsync(factory.CreateClient(), await factory.RegisterUserAsync(role: Domain.Users.UserRole.Admin))).AccessToken);
        var (owner, _) = await factory.CreateUserAsync();
        var (editor, editorUser) = await factory.CreateUserAsync();
        var trip = await CreateSharedTripAsync(owner, editorUser.Email);
        await using var editorHub = await ConnectAsync(editor);
        var closed = new TaskCompletionSource();
        editorHub.Connection.Closed += _ =>
        {
            closed.TrySetResult();
            return Task.CompletedTask;
        };
        await editorHub.Connection.InvokeAsync<PresenceDto>("JoinTrip", trip.Id, (Guid?)null);

        (await admin.PatchAsJsonAsync($"/api/admin/users/{editorUser.Id}", new { isActive = false })).EnsureSuccessStatusCode();

        await closed.Task.WaitAsync(TimeSpan.FromSeconds(10));
        Assert.Equal(HubConnectionState.Disconnected, editorHub.Connection.State);
        // E non si ricollega: l'access token è rifiutato.
        await Assert.ThrowsAnyAsync<Exception>(() => editorHub.Connection.StartAsync());
    }

    [Fact]
    public async Task DeletingTheTrip_NotifiesWhoIsLooking()
    {
        var (owner, _) = await factory.CreateUserAsync();
        var (editor, editorUser) = await factory.CreateUserAsync();
        var trip = await CreateSharedTripAsync(owner, editorUser.Email);
        await using var editorHub = await ConnectAsync(editor);
        await editorHub.Connection.InvokeAsync<PresenceDto>("JoinTrip", trip.Id, (Guid?)null);

        await owner.DeleteAsync($"/api/trips/{trip.Id}");

        await editorHub.WaitAsync(() => editorHub.Notices.Contains("deleted") ? "ok" : null, "viaggio eliminato");
    }

    [Fact]
    public async Task ConcurrentEdits_OfTheSameStop_AreRejected()
    {
        var (owner, ownerUser) = await factory.CreateUserAsync();
        var (editor, editorUser) = await factory.CreateUserAsync();
        var trip = await CreateSharedTripAsync(owner, editorUser.Email);
        var added = await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/stops", new { name = "Mole", latitude = 45.069, longitude = 7.693 });
        trip = (await added.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
        var stop = trip.Days[0].Stops[0];
        var url = $"/api/trips/{trip.Id}/stops/{stop.Id}";
        var seen = trip.Version;

        // Entrambi aprono la tappa alla stessa versione; il proprietario salva per primo.
        Assert.Equal(HttpStatusCode.OK, (await owner.PutAsJsonAsync(url, new { name = "Mole Antonelliana", durationMinutes = 90, baseVersion = seen })).StatusCode);
        var late = await editor.PutAsJsonAsync(url, new { name = "Museo del Cinema", durationMinutes = 120, baseVersion = seen });

        Assert.Equal(HttpStatusCode.Conflict, late.StatusCode);
        Assert.Contains(ownerUser.DisplayName, await late.Content.ReadAsStringAsync());
        // Le modifiche ad altro (o le proprie successive) non sono conflitti.
        var current = (await owner.GetFromJsonAsync<TripDto>($"/api/trips/{trip.Id}", ApiJson.Options))!;
        Assert.Equal(HttpStatusCode.OK, (await editor.PutAsJsonAsync(url, new { name = "Museo del Cinema", durationMinutes = 120, baseVersion = current.Version })).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await editor.PatchAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}", new { title = "Torino", startTime = "09:00", baseVersion = seen })).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await editor.PutAsJsonAsync(url, new { name = "Museo", durationMinutes = 60, baseVersion = current.Version })).StatusCode);
    }

    [Fact]
    public void Presence_ShowsEachUserOnce_WithTheLatestDay()
    {
        var tracker = new PresenceTracker();
        var trip = Guid.NewGuid();
        var user = Guid.NewGuid();
        var (day1, day2) = (Guid.NewGuid(), Guid.NewGuid());
        tracker.Set("tab-1", trip, user, "Giulia", day1);
        tracker.Set("tab-2", trip, user, "Giulia", day2);

        Assert.Equal(day2, Assert.Single(tracker.Of(trip).Viewers).DayId);
        tracker.Update("tab-1", trip, day1);
        Assert.Equal(day1, Assert.Single(tracker.Of(trip).Viewers).DayId);
        Assert.Equal([trip], tracker.RemoveConnection("tab-1"));
        Assert.Equal(day2, Assert.Single(tracker.Of(trip).Viewers).DayId);
    }
}
