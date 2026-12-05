using System.Net;
using System.Net.Http.Json;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Notifications;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Notifications;
using TravelPlanner.Domain.Trips;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Trips;

/// <summary>
/// Saldi calcolati sul server: devono dare gli stessi rimborsi della scheda Spese. Gli stessi casi sono in
/// app/test/budget_test.dart ("stessi rimborsi del server").
/// </summary>
public class BalanceTests
{
    private static readonly Guid A = Guid.Parse("00000000-0000-0000-0000-00000000000a");
    private static readonly Guid B = Guid.Parse("00000000-0000-0000-0000-00000000000b");
    private static readonly Guid C = Guid.Parse("00000000-0000-0000-0000-00000000000c");
    private static readonly Guid D = Guid.Parse("00000000-0000-0000-0000-00000000000d");

    private static Expense E(decimal amount, Guid paidBy, Guid[] split, ExpenseCategory category = ExpenseCategory.Food,
        SplitMode mode = SplitMode.Equal, decimal[]? weights = null) => new()
    {
        Description = "x", Currency = "EUR", Amount = amount, PaidByUserId = paidBy, SplitBetween = [.. split], Category = category,
        SplitMode = mode, SplitWeights = [.. weights ?? []],
    };

    [Fact]
    public void SharesAmountsAndReimbursements_MatchTheApp()
    {
        var expenses = new[]
        {
            // Il centesimo avanzato va al primo in ordine di id, non al primo dell'elenco.
            E(100m, A, [C, B, A]),
            E(50m, B, [C, D], mode: SplitMode.Shares, weights: [2m, 1m]),
            E(20m, C, [A], ExpenseCategory.Settlement),
            // Importi con tre decimali: 333,5 e 666,5 centesimi di peso diventano 334 e 667, come nell'app.
            E(10m, D, [A, B], mode: SplitMode.Amounts, weights: [3.335m, 6.665m]),
        };

        var balances = Balances.Of(expenses, [D, C, B, A]);
        Assert.Equal(new Dictionary<Guid, long> { [A] = 4332, [B] = 1001, [C] = -4666, [D] = -667 }, balances);
        Assert.Equal([new(C, A, 4332), new(D, B, 667), new(C, B, 334)], Balances.Settle(balances));
    }

    [Fact]
    public void EqualDebts_GoInIdOrder()
    {
        Assert.Equal([new(B, A, 750), new(C, A, 750), new(D, A, 750)], Balances.Settle([E(30m, A, [D, C, B, A])], [D, C, B, A]));
        Assert.Empty(Balances.Settle([E(30m, A, [A])], [A, B]));
    }

    [Fact]
    public void LargeAmounts_DoNotOverflow()
    {
        // 170 miliardi di IDR (una spesa da 10 milioni di euro al cambio) divisi per importi in euro: il prodotto
        // centesimi × pesi supera i 64 bit. Stesso caso in app/test/budget_test.dart.
        var parts = Balances.Split(17_000_000_000_000, [A, B], [6_000_000m, 4_000_000m]);
        Assert.Equal([(A, 10_200_000_000_000L), (B, 6_800_000_000_000L)], parts);
    }

    [Fact]
    public void FormerMembers_StayInTheAccounts_ButOnlyCurrentOnesAreReminded()
    {
        // C e D non partecipano più: restano nei saldi e nei rimborsi, ma i promemoria sono solo tra A e B.
        var expenses = new[] { E(90m, A, [A, B, C]), E(40m, D, [B]) };
        var settlements = Balances.Settle(expenses, [A, B]);
        Assert.Equal([new(B, A, 6000), new(C, D, 3000), new(B, D, 1000)], settlements);
        Assert.Equal([new(B, A, 6000)], Balances.BetweenMembers(settlements, [A, B]));
    }
}

/// <summary>Promemoria dei conti a viaggio finito: qui l'orologio va avanti, quindi un'API tutta per loro.</summary>
public class DebtReminderTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static readonly DateOnly End = new(2027, 6, 3);

    private static async Task<TripDto> Read(HttpResponseMessage response)
    {
        Assert.True(response.IsSuccessStatusCode, $"{response.StatusCode} {await response.Content.ReadAsStringAsync()}");
        return (await response.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
    }

    private async Task<int> CheckAsync()
    {
        using var scope = factory.Services.CreateScope();
        return await scope.ServiceProvider.GetRequiredService<DebtReminderService>().CheckAsync();
    }

    private async Task<List<Notification>> RemindersAsync(Guid tripId)
    {
        using var scope = factory.Services.CreateScope();
        return await scope.ServiceProvider.GetRequiredService<IAppDbContext>().Notifications
            .Where(n => n.TripId == tripId && n.Kind == NotificationKind.DebtReminder)
            .OrderBy(n => n.CreatedAt)
            .ToListAsync();
    }

    private void MoveTo(DateOnly date, int hour)
    {
        var rome = TimeZoneInfo.FindSystemTimeZoneById("Europe/Rome");
        var local = date.ToDateTime(new TimeOnly(hour, 0));
        factory.Clock.SetUtcNow(new DateTimeOffset(local, rome.GetUtcOffset(local)).ToUniversalTime());
    }

    /// <summary>Viaggio a Lisbona finito il 3 giugno: la proprietaria ha pagato una cena di 90 € per tre.</summary>
    internal static async Task<(HttpClient Owner, Guid OwnerId, HttpClient Bea, Guid BeaId, HttpClient Ugo, Guid UgoId, TripDto Trip)> TripWithDebtsAsync(ApiFactory factory)
    {
        var (owner, ownerUser) = await factory.CreateUserAsync();
        var (bea, beaUser) = await factory.CreateUserAsync();
        var (ugo, ugoUser) = await factory.CreateUserAsync();
        var trip = await Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Lisbona", startDate = "2027-06-01", endDate = End.ToString("yyyy-MM-dd") }));
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = beaUser.Email, role = "Editor" }));
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = ugoUser.Email, role = "Viewer" }));
        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses", new
        {
            description = "Cena", category = "Food", amount = 90m, paidByUserId = ownerUser.Id,
        }));
        return (owner, ownerUser.Id, bea, beaUser.Id, ugo, ugoUser.Id, trip);
    }

    [Fact]
    public async Task AfterTheTrip_RemindsWhoOwesAndWhoIsOwed_UntilSettled()
    {
        var (owner, ownerId, bea, beaId, ugo, ugoId, trip) = await TripWithDebtsAsync(factory);
        await Read(await bea.PutAsJsonAsync($"/api/trips/{trip.Id}/debt-reminders", new { days = 3 }));

        // L'ultimo giorno del viaggio e la mattina presto del giorno dopo niente.
        MoveTo(End, 12);
        Assert.Equal(0, await CheckAsync());
        MoveTo(End.AddDays(1), 9);
        Assert.Equal(0, await CheckAsync());

        MoveTo(End.AddDays(1), 10);
        Assert.Equal(3, await CheckAsync());
        var sent = await RemindersAsync(trip.Id);
        var toOwner = sent.Single(n => n.UserId == ownerId);
        Assert.Equal((60m, 2, (string?)null, "EUR"), (toOwner.Amount, toOwner.Count, toOwner.Subject, toOwner.Currency));
        Assert.Equal("Conti ancora aperti: 2 persone ti devono 60,00 €", PushTexts.Body(toOwner, "it"));
        var toBea = sent.Single(n => n.UserId == beaId);
        Assert.Equal((-30m, 1), (toBea.Amount, toBea.Count));
        Assert.Equal("Still to settle: you owe " + toBea.Subject + " €30.00", PushTexts.Body(toBea, "en"));
        Assert.Equal("", toBea.ActorName);
        Assert.Equal($"/trips/{trip.Id}?section=budget", PushTexts.Route(toBea));

        // Lo stesso giorno non si ripete; dopo 3 giorni solo Bea, dopo 7 anche gli altri.
        MoveTo(End.AddDays(1), 18);
        Assert.Equal(0, await CheckAsync());
        MoveTo(End.AddDays(4), 11);
        Assert.Equal(1, await CheckAsync());
        Assert.Equal(beaId, (await RemindersAsync(trip.Id)).Last().UserId);

        // Bea restituisce la sua parte: i conti suoi tornano e restano solo quelli di Ugo.
        await Read(await bea.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses", new
        {
            description = "Rimborso", category = "Settlement", amount = 30m, paidByUserId = beaId, splitBetween = new[] { ownerId },
        }));
        MoveTo(End.AddDays(8), 10);
        Assert.Equal(2, await CheckAsync());
        var last = (await RemindersAsync(trip.Id)).TakeLast(2).ToList();
        Assert.Equal(new[] { ownerId, ugoId }.Order(), last.Select(n => n.UserId).Order());
        Assert.All(last, n => Assert.Equal(1, n.Count));

        // Chi li spegne non li riceve più; a conti chiusi nessuno.
        await Read(await ugo.PutAsJsonAsync($"/api/trips/{trip.Id}/debt-reminders", new { days = 0 }));
        MoveTo(End.AddDays(15), 10);
        Assert.Equal(1, await CheckAsync());
        // Chi può solo vedere non aggiunge spese: il rimborso di Ugo lo segna la proprietaria.
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses", new
        {
            description = "Rimborso", category = "Settlement", amount = 30m, paidByUserId = ugoId, splitBetween = new[] { ownerId },
        }));
        MoveTo(End.AddDays(30), 10);
        Assert.Equal(0, await CheckAsync());
    }
}

/// <summary>Conti con chi è uscito dal viaggio: un'API a parte, perché anche qui l'orologio va avanti.</summary>
public class DebtReminderFormerMemberTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static readonly DateOnly End = new(2027, 6, 3);

    private async Task<int> CheckAsync()
    {
        using var scope = factory.Services.CreateScope();
        return await scope.ServiceProvider.GetRequiredService<DebtReminderService>().CheckAsync();
    }

    private Task<List<Notification>> RemindersAsync(Guid tripId) =>
        InScopeAsync(db => db.Notifications.Where(n => n.TripId == tripId && n.Kind == NotificationKind.DebtReminder).ToListAsync());

    private static async Task<TripDto> Read(HttpResponseMessage response)
    {
        Assert.True(response.IsSuccessStatusCode, $"{response.StatusCode} {await response.Content.ReadAsStringAsync()}");
        return (await response.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
    }

    private void MoveTo(DateOnly date, int hour)
    {
        var rome = TimeZoneInfo.FindSystemTimeZoneById("Europe/Rome");
        var local = date.ToDateTime(new TimeOnly(hour, 0));
        factory.Clock.SetUtcNow(new DateTimeOffset(local, rome.GetUtcOffset(local)).ToUniversalTime());
    }

    [Fact]
    public async Task FormerMember_CanBeSettledWith_AndIsNotReminded()
    {
        var (owner, ownerId, _, beaId, _, ugoId, trip) = await DebtReminderTests.TripWithDebtsAsync(factory);
        // Bea esce dal viaggio con la sua parte della cena ancora da dare.
        Assert.Equal(HttpStatusCode.NoContent, (await owner.DeleteAsync($"/api/trips/{trip.Id}/members/{beaId}")).StatusCode);

        // A viaggio finito il promemoria parla solo di Ugo: il debito di Bea resta nella scheda Spese.
        MoveTo(End.AddDays(1), 10);
        Assert.Equal(2, await CheckAsync());
        var sent = await RemindersAsync(trip.Id);
        Assert.Equal(new[] { ownerId, ugoId }.Order(), sent.Select(n => n.UserId).Order());
        Assert.Equal((30m, 1), (sent.Single(n => n.UserId == ownerId).Amount, sent.Single(n => n.UserId == ownerId).Count));

        // Il rimborso di Bea si può segnare anche se non partecipa più; chi non è mai stato nei conti no.
        var (_, stranger) = await factory.CreateUserAsync();
        var url = $"/api/trips/{trip.Id}/expenses";
        Assert.Equal(HttpStatusCode.BadRequest, (await owner.PostAsJsonAsync(url, new
        {
            description = "Rimborso", category = "Settlement", amount = 30m, paidByUserId = stranger.Id, splitBetween = new[] { ownerId },
        })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await owner.PostAsJsonAsync(url, new
        {
            description = "Pranzo", category = "Food", amount = 30m, paidByUserId = beaId, splitBetween = new[] { ownerId },
        })).StatusCode);
        trip = await Read(await owner.PostAsJsonAsync(url, new
        {
            description = "Rimborso", category = "Settlement", amount = 30m, paidByUserId = beaId, splitBetween = new[] { ownerId },
        }));
        Assert.Equal([new Settlement(ugoId, ownerId, 3000)], Balances.Settle(
            await InScopeAsync(db => db.Expenses.Where(e => e.TripId == trip.Id).ToListAsync()), trip.Members.Select(m => m.UserId)));
    }

    private async Task<T> InScopeAsync<T>(Func<IAppDbContext, Task<T>> action)
    {
        using var scope = factory.Services.CreateScope();
        return await action(scope.ServiceProvider.GetRequiredService<IAppDbContext>());
    }
}

/// <summary>Scelta dei promemoria, con l'orologio fermo.</summary>
public class DebtReminderChoiceTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static async Task<TripDto> Read(HttpResponseMessage response)
    {
        Assert.True(response.IsSuccessStatusCode, $"{response.StatusCode} {await response.Content.ReadAsStringAsync()}");
        return (await response.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
    }

    [Fact]
    public async Task Choice_IsPersonal_AndOnByDefault()
    {
        var (owner, _, _, _, ugo, _, trip) = await DebtReminderTests.TripWithDebtsAsync(factory);
        Assert.Equal(TripMember.DefaultDebtReminderDays, trip.DebtReminderDays);

        // Anche chi può solo vedere sceglie per sé; gli altri non vedono la sua scelta e il viaggio non cambia versione.
        var changed = await Read(await ugo.PutAsJsonAsync($"/api/trips/{trip.Id}/debt-reminders", new { days = 0 }));
        Assert.Equal(0, changed.DebtReminderDays);
        Assert.Equal(trip.Version, changed.Version);
        var forOwner = (await owner.GetFromJsonAsync<TripDto>($"/api/trips/{trip.Id}", ApiJson.Options))!;
        Assert.Equal(TripMember.DefaultDebtReminderDays, forOwner.DebtReminderDays);

        var invalid = await ugo.PutAsJsonAsync($"/api/trips/{trip.Id}/debt-reminders", new { days = 5 });
        Assert.Equal(HttpStatusCode.BadRequest, invalid.StatusCode);
        var (stranger, _) = await factory.CreateUserAsync();
        Assert.Equal(HttpStatusCode.NotFound, (await stranger.PutAsJsonAsync($"/api/trips/{trip.Id}/debt-reminders", new { days = 3 })).StatusCode);
    }
}
