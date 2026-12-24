using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Trips;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Trips;

public class BudgetTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static async Task<TripDto> Read(HttpResponseMessage response)
    {
        Assert.True(response.IsSuccessStatusCode, await response.Content.ReadAsStringAsync());
        return (await response.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
    }

    /// <summary>Viaggio di due giorni con un'altra partecipante (Editor) e una tappa.</summary>
    private async Task<(HttpClient Owner, HttpClient Editor, Guid EditorId, TripDto Trip)> SharedTripAsync(string role = "Editor")
    {
        var (owner, _) = await factory.CreateUserAsync();
        var (editor, editorUser) = await factory.CreateUserAsync();
        var trip = await Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Lisbona", startDate = "2027-06-02", endDate = "2027-06-03" }));
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = editorUser.Email, role }));
        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/stops", new { name = "Torre di Belém", latitude = 38.6916, longitude = -9.2160 }));
        return (owner, editor, editorUser.Id, trip);
    }

    private static Guid OwnerId(TripDto trip) => trip.Members.Single(m => m.Role == TripRole.Owner).UserId;

    [Fact]
    public async Task Expense_DefaultsToEveryone_AndConvertsOtherCurrencies()
    {
        var (owner, _, editorId, trip) = await SharedTripAsync();
        var ownerId = OwnerId(trip);

        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses", new
        {
            description = "Cena al Bairro Alto", category = "Food", amount = 84.50m, paidByUserId = ownerId, dayId = trip.Days[0].Id,
        }));
        var dinner = Assert.Single(trip.Expenses);
        Assert.Equal(("EUR", 1m, 84.50m), (dinner.Currency, dinner.ExchangeRate, dinner.AmountInTripCurrency));
        Assert.Equal(new[] { ownerId, editorId }.Order(), dinner.SplitBetween.Select(p => p.UserId).Order());
        Assert.True(dinner.PaidBy.IsMember);

        // In un'altra valuta serve il cambio; l'importo convertito si arrotonda al centesimo.
        var noRate = await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses", new { description = "Souvenir", category = "Shopping", amount = 10m, currency = "gbp", paidByUserId = ownerId });
        Assert.Equal(HttpStatusCode.BadRequest, noRate.StatusCode);
        Assert.Contains("exchangeRate", await noRate.Content.ReadAsStringAsync());
        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses", new
        {
            description = "Souvenir", category = "Shopping", amount = 10.99m, currency = "gbp", exchangeRate = 1.1765m, paidByUserId = editorId, splitBetween = new[] { editorId },
        }));
        var souvenir = trip.Expenses.Single(e => e.Description == "Souvenir");
        Assert.Equal(("GBP", 12.93m), (souvenir.Currency, souvenir.AmountInTripCurrency));
        Assert.Equal(editorId, Assert.Single(souvenir.SplitBetween).UserId);
    }

    [Fact]
    public async Task Expense_SplitBySharesOrAmounts()
    {
        var (owner, _, editorId, trip) = await SharedTripAsync();
        var ownerId = OwnerId(trip);
        var url = $"/api/trips/{trip.Id}/expenses";

        // Quote: la coppia conta doppio.
        trip = await Read(await owner.PostAsJsonAsync(url, new
        {
            description = "Hotel", category = "Lodging", amount = 300m, paidByUserId = ownerId,
            splitBetween = new[] { ownerId, editorId }, splitMode = "Shares", splitWeights = new[] { 2m, 1m },
        }));
        var hotel = Assert.Single(trip.Expenses);
        Assert.Equal(SplitMode.Shares, hotel.SplitMode);
        Assert.Equal([ownerId, editorId], hotel.SplitBetween.Select(p => p.UserId));
        Assert.Equal([2m, 1m], hotel.SplitWeights);

        // Importi nella valuta della spesa, che devono fare il totale.
        var wrongSum = await owner.PostAsJsonAsync(url, new
        {
            description = "Cena", category = "Food", amount = 90m, paidByUserId = ownerId,
            splitBetween = new[] { ownerId, editorId }, splitMode = "Amounts", splitWeights = new[] { 55m, 30m },
        });
        Assert.Equal(HttpStatusCode.BadRequest, wrongSum.StatusCode);
        Assert.Contains("devono sommare il totale", await wrongSum.Content.ReadAsStringAsync());
        trip = await Read(await owner.PostAsJsonAsync(url, new
        {
            description = "Cena", category = "Food", amount = 90m, paidByUserId = ownerId,
            splitBetween = new[] { ownerId, editorId }, splitMode = "Amounts", splitWeights = new[] { 55.50m, 34.50m },
        }));
        Assert.Equal(new[] { 55.50m, 34.50m }, trip.Expenses.Single(e => e.Description == "Cena").SplitWeights);

        // Quote mancanti, zero, persone ripetute o un rimborso diviso: tutti rifiutati.
        foreach (var bad in new object[]
        {
            new { description = "X", category = "Food", amount = 10m, paidByUserId = ownerId, splitBetween = new[] { ownerId, editorId }, splitMode = "Shares", splitWeights = new[] { 1m } },
            new { description = "X", category = "Food", amount = 10m, paidByUserId = ownerId, splitBetween = new[] { ownerId, editorId }, splitMode = "Shares", splitWeights = new[] { 1m, 0m } },
            new { description = "X", category = "Food", amount = 10m, paidByUserId = ownerId, splitBetween = new[] { ownerId, ownerId }, splitMode = "Shares", splitWeights = new[] { 1m, 1m } },
            new { description = "X", category = "Settlement", amount = 10m, paidByUserId = ownerId, splitBetween = new[] { editorId }, splitMode = "Amounts", splitWeights = new[] { 10m } },
        })
            Assert.Equal(HttpStatusCode.BadRequest, (await owner.PostAsJsonAsync(url, bad)).StatusCode);

        // Tornando alle parti uguali le quote si cancellano; le spese di prima restano in parti uguali.
        trip = await Read(await owner.PutAsJsonAsync($"{url}/{hotel.Id}", new
        {
            description = "Hotel", category = "Lodging", amount = 300m, paidByUserId = ownerId, splitBetween = new[] { ownerId, editorId },
        }));
        hotel = trip.Expenses.Single(e => e.Id == hotel.Id);
        Assert.Equal((SplitMode.Equal, 0), (hotel.SplitMode, hotel.SplitWeights.Count));
    }

    [Fact]
    public async Task Settlement_GoesFromOnePersonToAnother_AndNotifiesThem()
    {
        var (owner, editor, editorId, trip) = await SharedTripAsync();
        var ownerId = OwnerId(trip);
        var url = $"/api/trips/{trip.Id}/expenses";

        var toSelf = await editor.PostAsJsonAsync(url, new { description = "Rimborso", category = "Settlement", amount = 42m, paidByUserId = editorId, splitBetween = new[] { editorId } });
        Assert.Equal(HttpStatusCode.BadRequest, toSelf.StatusCode);
        var toAll = await editor.PostAsJsonAsync(url, new { description = "Rimborso", category = "Settlement", amount = 42m, paidByUserId = editorId });
        Assert.Equal(HttpStatusCode.BadRequest, toAll.StatusCode);

        trip = await Read(await editor.PostAsJsonAsync(url, new { description = "Rimborso", category = "Settlement", amount = 42m, paidByUserId = editorId, splitBetween = new[] { ownerId } }));
        var settlement = Assert.Single(trip.Expenses);
        Assert.Equal((ExpenseCategory.Settlement, editorId, ownerId), (settlement.Category, settlement.PaidBy.UserId, settlement.SplitBetween.Single().UserId));

        var page = await owner.GetFromJsonAsync<TravelPlanner.Application.Notifications.NotificationsPageDto>("/api/notifications", ApiJson.Options);
        Assert.Equal(TravelPlanner.Domain.Notifications.NotificationKind.SettlementAdded, page!.Items[0].Kind);
    }

    [Fact]
    public async Task Expense_Validation_AndPermissions()
    {
        var (owner, viewer, viewerId, trip) = await SharedTripAsync("Viewer");
        var ownerId = OwnerId(trip);
        var other = await Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Altro", startDate = "2027-07-01", endDate = "2027-07-01" }));
        other = await Read(await owner.PostAsJsonAsync($"/api/trips/{other.Id}/days/{other.Days[0].Id}/stops", new { name = "Altrove", latitude = 45, longitude = 7 }));
        var (stranger, strangerUser) = await factory.CreateUserAsync();

        var invalid = await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses", new
        {
            description = "", category = "Food", amount = 12.345m, paidByUserId = strangerUser.Id, splitBetween = new[] { strangerUser.Id }, stopId = other.Days[0].Stops[0].Id,
        });
        Assert.Equal(HttpStatusCode.BadRequest, invalid.StatusCode);
        var body = await invalid.Content.ReadAsStringAsync();
        foreach (var field in new[] { "description", "amount", "paidByUserId", "splitBetween", "stopId" })
            Assert.Contains(field, body);

        var valid = new { description = "Taxi", category = "Transport", amount = 18m, paidByUserId = ownerId };
        Assert.Equal(HttpStatusCode.Forbidden, (await viewer.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses", valid)).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await stranger.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses", valid)).StatusCode);
        Assert.Equal(viewerId, trip.Members.Single(m => m.Role == TripRole.Viewer).UserId);
    }

    [Fact]
    public async Task Expense_FromOfflineQueue_IsNotDuplicated_UpdateDetectsConflicts_AndFormerMembersStay()
    {
        var (owner, editor, editorId, trip) = await SharedTripAsync();
        var ownerId = OwnerId(trip);
        var id = Guid.NewGuid();
        var input = new { id, description = "Tram 28", category = "Transport", amount = 6m, paidByUserId = editorId };

        trip = await Read(await editor.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses", input));
        trip = await Read(await editor.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses", input));
        Assert.Equal(id, Assert.Single(trip.Expenses).Id);
        var seen = trip.Version;

        var url = $"/api/trips/{trip.Id}/expenses/{id}";
        await Read(await owner.PutAsJsonAsync(url, new { description = "Tram 28 (due corse)", category = "Transport", amount = 12m, paidByUserId = editorId, baseVersion = seen }));
        var late = await editor.PutAsJsonAsync(url, new { description = "Tram", category = "Transport", amount = 3m, paidByUserId = editorId, baseVersion = seen });
        Assert.Equal(HttpStatusCode.Conflict, late.StatusCode);

        // Chi esce dal viaggio resta nelle spese già registrate, segnalato come ex partecipante.
        Assert.Equal(HttpStatusCode.NoContent, (await owner.DeleteAsync($"/api/trips/{trip.Id}/members/{editorId}")).StatusCode);
        trip = (await owner.GetFromJsonAsync<TripDto>($"/api/trips/{trip.Id}", ApiJson.Options))!;
        var expense = Assert.Single(trip.Expenses);
        Assert.False(expense.PaidBy.IsMember);
        Assert.NotEqual("Ex partecipante", expense.PaidBy.DisplayName);
        // Si può ancora modificare senza cambiare chi ha pagato; un nuovo ex partecipante invece no.
        await Read(await owner.PutAsJsonAsync(url, new { description = "Tram 28", category = "Transport", amount = 12m, paidByUserId = editorId, splitBetween = new[] { editorId, ownerId } }));

        trip = await Read(await owner.DeleteAsync(url));
        Assert.Empty(trip.Expenses);
    }

    [Fact]
    public async Task ExpenseOfAStop_FollowsIt_WhenMovedOrSwapped_AndStillSaves()
    {
        var (owner, _, _, trip) = await SharedTripAsync();
        var ownerId = OwnerId(trip);
        var stop = trip.Days[0].Stops[0];
        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses", new
        {
            description = "Biglietto", category = "Tickets", amount = 10m, paidByUserId = ownerId, dayId = trip.Days[0].Id, stopId = stop.Id,
        }));
        var expense = Assert.Single(trip.Expenses);
        trip = await Read(await owner.PostAsync($"/api/trips/{trip.Id}/attachments", Upload("biglietto.pdf", Pdf, stop.Id)));
        var proposalTrip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/proposals", new { question = "Dove?", dayId = trip.Days[0].Id, options = new[] { new { text = "Qui" }, new { text = "Là" } } }));
        var proposal = Assert.Single(proposalTrip.Proposals);
        using (var scope = factory.Services.CreateScope())
            await scope.ServiceProvider.GetRequiredService<IAppDbContext>().Proposals.Where(p => p.Id == proposal.Id)
                .ExecuteUpdateAsync(s => s.SetProperty(p => p.StopId, stop.Id));

        // La tappa passa al secondo giorno: spesa, documento e proposta la seguono.
        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/stops/{stop.Id}/move", new { dayId = trip.Days[1].Id }));
        Assert.Equal(trip.Days[1].Id, Assert.Single(trip.Expenses).DayId);
        Assert.Equal(trip.Days[1].Id, Assert.Single(trip.Attachments).DayId);
        Assert.Equal(trip.Days[1].Id, Assert.Single(trip.Proposals).DayId);

        // Un modulo aperto prima (o la coda offline) rimanda la giornata di prima: si salva con quella della tappa.
        var url = $"/api/trips/{trip.Id}/expenses/{expense.Id}";
        trip = await Read(await owner.PutAsJsonAsync(url, new
        {
            description = "Biglietto", category = "Tickets", amount = 12m, paidByUserId = ownerId, dayId = trip.Days[0].Id, stopId = stop.Id,
        }));
        Assert.Equal((12m, trip.Days[1].Id), (trip.Expenses.Single().Amount, trip.Expenses.Single().DayId));

        // Scambiate le giornate, la tappa torna al primo giorno e la spesa con lei.
        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[1].Id}/swap", new { otherDayId = trip.Days[0].Id }));
        Assert.Equal(stop.Id, Assert.Single(trip.Days[0].Stops).Id);
        Assert.Equal(trip.Days[0].Id, trip.Expenses.Single().DayId);
        Assert.Equal(trip.Days[0].Id, Assert.Single(trip.Attachments).DayId);
        await Read(await owner.PutAsJsonAsync(url, new
        {
            description = "Biglietto", category = "Tickets", amount = 12m, paidByUserId = ownerId, dayId = trip.Days[1].Id, stopId = stop.Id,
        }));
    }

    private static MultipartFormDataContent Upload(string fileName, byte[] content, Guid? stopId = null)
    {
        var form = new MultipartFormDataContent();
        var file = new ByteArrayContent(content);
        file.Headers.ContentType = new MediaTypeHeaderValue("application/octet-stream");
        form.Add(file, "file", fileName);
        if (stopId is { } id)
            form.Add(new StringContent(id.ToString()), "stopId");
        return form;
    }

    private static readonly byte[] Pdf = Encoding.ASCII.GetBytes("%PDF-1.4\n% biglietto di prova\n");

    private async Task<string> StorageKeyAsync(Guid attachmentId)
    {
        using var scope = factory.Services.CreateScope();
        return await scope.ServiceProvider.GetRequiredService<IAppDbContext>().Attachments.Where(a => a.Id == attachmentId).Select(a => a.StorageKey).SingleAsync();
    }

    private async Task<string> FolderAsync(Guid tripId)
    {
        using var scope = factory.Services.CreateScope();
        var trip = await scope.ServiceProvider.GetRequiredService<IAppDbContext>().Trips.SingleAsync(t => t.Id == tripId);
        return TripFolders.FolderName(trip);
    }

    [Fact]
    public async Task Attachment_UploadDownloadAndDelete()
    {
        var (owner, viewer, _, trip) = await SharedTripAsync("Viewer");
        var stopId = trip.Days[0].Stops[0].Id;

        trip = await Read(await owner.PostAsync($"/api/trips/{trip.Id}/attachments", Upload("../../Biglietto Belém.PDF", Pdf, stopId)));
        var ticket = Assert.Single(trip.Attachments);
        Assert.Equal(("Biglietto Belém.PDF", "application/pdf", (long)Pdf.Length, stopId), (ticket.FileName, ticket.ContentType, ticket.Size, ticket.StopId));

        // Chi può solo vedere lo scarica ma non ne carica.
        var download = await viewer.GetAsync($"/api/trips/{trip.Id}/attachments/{ticket.Id}/content?download=true");
        Assert.Equal(HttpStatusCode.OK, download.StatusCode);
        Assert.Equal(Pdf, await download.Content.ReadAsByteArrayAsync());
        Assert.Equal("attachment", download.Content.Headers.ContentDisposition!.DispositionType);
        Assert.Equal(HttpStatusCode.Forbidden, (await viewer.PostAsync($"/api/trips/{trip.Id}/attachments", Upload("altro.pdf", Pdf))).StatusCode);

        // Nella cartella del viaggio ("<numero> - <nome>/Documents"), con il nome del file.
        var key = await StorageKeyAsync(ticket.Id);
        Assert.Matches($@"^{System.Text.RegularExpressions.Regex.Escape(await FolderAsync(trip.Id))}/Documents/Biglietto Belém \([0-9a-f]{{32}}\)\.pdf$", key);
        var file = Path.Combine(factory.StorageRoot, key);
        Assert.True(File.Exists(file));
        trip = await Read(await owner.DeleteAsync($"/api/trips/{trip.Id}/attachments/{ticket.Id}"));
        Assert.Empty(trip.Attachments);
        Assert.False(File.Exists(file));
    }

    [Fact]
    public async Task OfflineEdit_OlderThanTheCleanedChangeLog_IsAConflict()
    {
        var (owner, editor, editorId, trip) = await SharedTripAsync();
        var id = Guid.NewGuid();
        trip = await Read(await editor.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses", new { id, description = "Tram", category = "Transport", amount = 6m, paidByUserId = editorId }));
        var seen = trip.Version;
        var url = $"/api/trips/{trip.Id}/expenses/{id}";
        trip = await Read(await owner.PutAsJsonAsync(url, new { description = "Tram 28", category = "Transport", amount = 12m, paidByUserId = editorId, baseVersion = seen }));

        // Più di un anno dopo il registro è stato ripulito: la modifica di chi era rimasto offline non si può più
        // confrontare con quella degli altri.
        using (var scope = factory.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<IAppDbContext>();
            var old = factory.Clock.GetUtcNow().AddDays(-400);
            await db.TripChanges.Where(c => c.TripId == trip.Id).ExecuteUpdateAsync(s => s.SetProperty(c => c.CreatedAt, old));
            await scope.ServiceProvider.GetRequiredService<DataRetentionService>().CleanAsync();
        }
        var late = await editor.PutAsJsonAsync(url, new { description = "Bus", category = "Transport", amount = 3m, paidByUserId = editorId, baseVersion = seen });
        Assert.Equal(HttpStatusCode.Conflict, late.StatusCode);
        Assert.Contains("troppo vecchi", await late.Content.ReadAsStringAsync());

        // Sui dati aggiornati si salva.
        await Read(await editor.PutAsJsonAsync(url, new { description = "Bus", category = "Transport", amount = 3m, paidByUserId = editorId, baseVersion = trip.Version }));
    }

    [Fact]
    public async Task Attachment_WithIdFromTheApp_IsNotDuplicatedWhenSentAgain()
    {
        var (owner, editor, _, trip) = await SharedTripAsync();
        var id = Guid.NewGuid();
        MultipartFormDataContent Form()
        {
            var form = Upload("scontrino.jpg", [0xFF, 0xD8, 0xFF]);
            form.Add(new StringContent(id.ToString()), "attachmentId");
            return form;
        }

        trip = await Read(await owner.PostAsync($"/api/trips/{trip.Id}/attachments", Form()));
        Assert.Equal(id, Assert.Single(trip.Attachments).Id);
        var file = Path.Combine(factory.StorageRoot, await StorageKeyAsync(id));

        // La coda offline lo rimanda (risposta persa): stesso allegato, file al suo posto.
        trip = await Read(await owner.PostAsync($"/api/trips/{trip.Id}/attachments", Form()));
        Assert.Equal(id, Assert.Single(trip.Attachments).Id);
        Assert.True(File.Exists(file));

        // Lo stesso identificativo in un altro viaggio è un conflitto.
        var other = await Read(await editor.PostAsJsonAsync("/api/trips", new { name = "Porto", startDate = "2027-06-02", endDate = "2027-06-03" }));
        Assert.Equal(HttpStatusCode.Conflict, (await editor.PostAsync($"/api/trips/{other.Id}/attachments", Form())).StatusCode);
        Assert.True(File.Exists(file));
    }

    [Fact]
    public async Task Expense_KeepsSmallExchangeRates_WithTheirPrecision()
    {
        var (owner, _, _, trip) = await SharedTripAsync();
        // 1 IDR = 0,000058399446 EUR (cambio BCE): con 8 decimali diventerebbe 0,00005840.
        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses", new
        {
            description = "Hotel a Bali", category = "Lodging", amount = 9_000_000m, currency = "IDR", exchangeRate = 0.0000583994463732m,
            paidByUserId = OwnerId(trip),
        }));
        var reloaded = await Read(await owner.GetAsync($"/api/trips/{trip.Id}"));
        var hotel = Assert.Single(reloaded.Expenses);
        Assert.Equal(0.000058399446m, hotel.ExchangeRate);
        Assert.Equal(525.60m, hotel.AmountInTripCurrency);
    }

    [Fact]
    public async Task TripCurrency_CannotChange_OnceThereAreExpensesOrABudget()
    {
        var (owner, _, _, trip) = await SharedTripAsync();
        object Input(string currency) => new { name = trip.Name, startDate = "2027-06-02", endDate = "2027-06-03", currency };

        // Senza spese né budget si può ancora scegliere.
        trip = await Read(await owner.PutAsJsonAsync($"/api/trips/{trip.Id}", Input("chf")));
        Assert.Equal("CHF", trip.Currency);

        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses", new
        {
            description = "Pranzo", category = "Food", amount = 30m, paidByUserId = OwnerId(trip),
        }));
        var changed = await owner.PutAsJsonAsync($"/api/trips/{trip.Id}", Input("EUR"));
        Assert.Equal(HttpStatusCode.BadRequest, changed.StatusCode);
        Assert.Contains("currency", await changed.Content.ReadAsStringAsync());
        // La stessa valuta (anche scritta in minuscolo) non è un cambio.
        trip = await Read(await owner.PutAsJsonAsync($"/api/trips/{trip.Id}", Input("chf")));
        Assert.Equal("CHF", trip.Currency);
    }

    [Fact]
    public async Task Attachment_RejectsWrongTypesAndBigFiles_AndBadLinks()
    {
        var (owner, _, _, trip) = await SharedTripAsync();

        var exe = await owner.PostAsync($"/api/trips/{trip.Id}/attachments", Upload("virus.exe", Pdf));
        Assert.Equal(HttpStatusCode.BadRequest, exe.StatusCode);
        Assert.Contains("Formato non ammesso", await exe.Content.ReadAsStringAsync());

        var big = await owner.PostAsync($"/api/trips/{trip.Id}/attachments", Upload("enorme.pdf", new byte[ApiFactory.MaxAttachmentBytes + 1]));
        Assert.Equal(HttpStatusCode.BadRequest, big.StatusCode);

        var wrongStop = await owner.PostAsync($"/api/trips/{trip.Id}/attachments", Upload("ok.pdf", Pdf, Guid.NewGuid()));
        Assert.Equal(HttpStatusCode.BadRequest, wrongStop.StatusCode);
        // Il file rifiutato non resta sul disco.
        var folder = Path.Combine(factory.StorageRoot, await FolderAsync(trip.Id));
        Assert.True(!Directory.Exists(folder) || Directory.GetFiles(folder, "*", SearchOption.AllDirectories).Length == 0);
    }

    [Fact]
    public async Task SignedLink_OpensWithoutToken_UntilItExpires()
    {
        var (owner, _, _, trip) = await SharedTripAsync();
        trip = await Read(await owner.PostAsync($"/api/trips/{trip.Id}/attachments", Upload("mappa.png", [0x89, 0x50, 0x4E, 0x47])));
        var attachment = trip.Attachments[0];

        var link = (await (await owner.PostAsync($"/api/trips/{trip.Id}/attachments/{attachment.Id}/link", null)).Content.ReadFromJsonAsync<AttachmentLinkDto>(ApiJson.Options))!;
        var anonymous = factory.CreateClient();
        var opened = await anonymous.GetAsync(link.Url);
        Assert.Equal(HttpStatusCode.OK, opened.StatusCode);
        Assert.Equal("image/png", opened.Content.Headers.ContentType!.MediaType);
        Assert.Equal("inline", opened.Content.Headers.ContentDisposition!.DispositionType);

        Assert.Equal(HttpStatusCode.Forbidden, (await anonymous.GetAsync(link.Url.Replace("signature=", "signature=x"))).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await anonymous.GetAsync($"/api/trips/{trip.Id}/attachments/{attachment.Id}/content")).StatusCode);

        // Link firmato correttamente ma scaduto (l'orologio dell'API è condiviso: non lo si sposta).
        var past = factory.Clock.GetUtcNow().AddMinutes(-1).ToUnixTimeSeconds();
        var signature = factory.Services.GetRequiredService<ISecretHasher>().Hash($"attachment:{attachment.Id:N}:{past}");
        var expired = $"/api/attachments/{attachment.Id}/content?expires={past}&signature={Uri.EscapeDataString(signature)}";
        Assert.Equal(HttpStatusCode.Forbidden, (await anonymous.GetAsync(expired)).StatusCode);
    }

    [Fact]
    public async Task DeletingTheTrip_RemovesItsFiles()
    {
        var (owner, _, _, trip) = await SharedTripAsync();
        await Read(await owner.PostAsync($"/api/trips/{trip.Id}/attachments", Upload("a.pdf", Pdf)));
        var folder = Path.Combine(factory.StorageRoot, await FolderAsync(trip.Id));
        Assert.True(Directory.Exists(folder));

        Assert.Equal(HttpStatusCode.NoContent, (await owner.DeleteAsync($"/api/trips/{trip.Id}")).StatusCode);
        Assert.False(Directory.Exists(folder));
    }

    [Theory]
    [InlineData("C:\\Users\\giulia\\biglietto.pdf", "biglietto.pdf")]
    [InlineData("../../etc/passwd.txt", "passwd.txt")]
    [InlineData("  \"prenotazione\"\u0001.pdf ", "prenotazione.pdf")]
    [InlineData("", "documento")]
    public void FileNames_AreCleaned(string input, string expected) => Assert.Equal(expected, AttachmentService.CleanFileName(input));
}
