using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Trips;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Trips;

/// <summary>Cartella dei file di un viaggio: "12 - Roma/Receipt" per gli scontrini, "12 - Roma/Documents" per il resto.</summary>
public class TripFolderTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static async Task<TripDto> Read(HttpResponseMessage response)
    {
        Assert.True(response.IsSuccessStatusCode, await response.Content.ReadAsStringAsync());
        return (await response.Content.ReadFromJsonAsync<TripDto>(ApiJson.Options))!;
    }

    private static MultipartFormDataContent Upload(string fileName, string text, Guid? expenseId = null)
    {
        var form = new MultipartFormDataContent();
        var file = new ByteArrayContent(Encoding.UTF8.GetBytes(text));
        file.Headers.ContentType = new MediaTypeHeaderValue("application/octet-stream");
        form.Add(file, "file", fileName);
        if (expenseId is { } id)
            form.Add(new StringContent(id.ToString()), "expenseId");
        return form;
    }

    private async Task<string> KeyAsync(Guid attachmentId)
    {
        using var scope = factory.Services.CreateScope();
        return await scope.ServiceProvider.GetRequiredService<IAppDbContext>().Attachments.Where(a => a.Id == attachmentId).Select(a => a.StorageKey).SingleAsync();
    }

    private async Task<int> NumberAsync(Guid tripId)
    {
        using var scope = factory.Services.CreateScope();
        return await scope.ServiceProvider.GetRequiredService<IAppDbContext>().Trips.Where(t => t.Id == tripId).Select(t => t.Number).SingleAsync();
    }

    private async Task SyncAsync(Guid tripId)
    {
        using var scope = factory.Services.CreateScope();
        await scope.ServiceProvider.GetRequiredService<TripFolderService>().SyncAsync(tripId);
    }

    private string PathOf(string key) => Path.Combine(factory.StorageRoot, key);

    [Theory]
    [InlineData(12, "Roma in primavera", "12 - Roma in primavera")]
    [InlineData(3, "Parigi: 3/4 giorni?", "3 - Parigi 3 4 giorni")]
    [InlineData(7, "  Lisbona...  ", "7 - Lisbona")]
    [InlineData(8, "<>|*", "8")]
    [InlineData(9, "Tōkyō 東京", "9 - Tōkyō 東京")]
    [InlineData(10, "All'Elba & Capraia", "10 - All’Elba + Capraia")]
    public void FolderName_IsSafeOnEverySystem(int number, string name, string expected) =>
        Assert.Equal(expected, TripFolders.FolderName(number, name));

    [Fact]
    public void FolderName_IsShortened()
    {
        var folder = TripFolders.FolderName(1, new string('a', 200));
        Assert.Equal(4 + TripFolders.MaxNameLength, folder.Length);
    }

    [Fact]
    public void AttachmentKey_KeepsTheNameAndAPieceOfTheId()
    {
        var id = Guid.Parse("0193ab12-0000-7000-8000-00000000c0de");
        Assert.Equal("1 - Roma/Receipt/scontrino bar (0193ab1200007000800000000000c0de).jpg", TripFolders.AttachmentKey("1 - Roma", id, "scontrino: bar.JPG", isReceipt: true));
        Assert.Equal("1 - Roma/Documents/0193ab1200007000800000000000c0de.pdf", TripFolders.AttachmentKey("1 - Roma", id, "???.pdf", isReceipt: false));
    }

    [Fact]
    public async Task Files_StayInTheTripFolder_AndFollowRenamesAndLinks()
    {
        var (owner, me) = await factory.CreateUserAsync();
        var trip = await Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Roma: primavera?", startDate = "2027-04-10", endDate = "2027-04-12" }));
        var number = await NumberAsync(trip.Id);
        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses", new { description = "Cena", category = "Food", amount = 42m, paidByUserId = me.Id }));
        var expense = trip.Expenses.Single().Id;

        trip = await Read(await owner.PostAsync($"/api/trips/{trip.Id}/attachments", Upload("scontrino.jpg", "scontrino", expense)));
        trip = await Read(await owner.PostAsync($"/api/trips/{trip.Id}/attachments", Upload("biglietto.pdf", "biglietto")));
        var receipt = trip.Attachments.Single(a => a.FileName == "scontrino.jpg").Id;
        var ticket = trip.Attachments.Single(a => a.FileName == "biglietto.pdf").Id;

        var folder = $"{number} - Roma primavera";
        Assert.StartsWith($"{folder}/Receipt/scontrino (", await KeyAsync(receipt));
        Assert.StartsWith($"{folder}/Documents/biglietto (", await KeyAsync(ticket));
        Assert.True(File.Exists(PathOf(await KeyAsync(receipt))));

        // Nuovo nome: la cartella segue, i file restano apribili.
        await Read(await owner.PutAsJsonAsync($"/api/trips/{trip.Id}", new { name = "Roma d'estate", startDate = "2027-04-10", endDate = "2027-04-12" }));
        await SyncAsync(trip.Id);
        var renamed = $"{number} - Roma d’estate";
        Assert.StartsWith($"{renamed}/Receipt/scontrino (", await KeyAsync(receipt));
        Assert.True(File.Exists(PathOf(await KeyAsync(receipt))));
        Assert.False(Directory.Exists(PathOf(folder)));
        Assert.Equal("scontrino", await owner.GetStringAsync($"/api/trips/{trip.Id}/attachments/{receipt}/content"));

        // Lo scontrino non è più di una spesa: diventa un documento.
        await Read(await owner.PutAsJsonAsync($"/api/trips/{trip.Id}/attachments/{receipt}", new { expenseId = (Guid?)null }));
        await SyncAsync(trip.Id);
        Assert.StartsWith($"{renamed}/Documents/scontrino (", await KeyAsync(receipt));
        Assert.False(Directory.Exists(PathOf($"{renamed}/Receipt")));

        // Ripetere non cambia nulla.
        var before = await KeyAsync(ticket);
        await SyncAsync(trip.Id);
        Assert.Equal(before, await KeyAsync(ticket));

        Assert.Equal(HttpStatusCode.NoContent, (await owner.DeleteAsync($"/api/trips/{trip.Id}")).StatusCode);
        Assert.False(Directory.Exists(PathOf(renamed)));
    }

    [Fact]
    public async Task OldFiles_AreMoved_AndAnInterruptedMoveIsCompleted()
    {
        var (owner, _) = await factory.CreateUserAsync();
        var trip = await Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Napoli", startDate = "2027-05-01", endDate = "2027-05-02" }));
        trip = await Read(await owner.PostAsync($"/api/trips/{trip.Id}/attachments", Upload("vecchio.pdf", "vecchio")));
        trip = await Read(await owner.PostAsync($"/api/trips/{trip.Id}/attachments", Upload("interrotto.pdf", "interrotto")));
        var old = trip.Attachments.Single(a => a.FileName == "vecchio.pdf").Id;
        var interrupted = trip.Attachments.Single(a => a.FileName == "interrotto.pdf").Id;
        var expected = await KeyAsync(old);

        // Prima della M37 i file stavano in trips/<viaggio>/<allegato>.
        var legacy = $"trips/{trip.Id}/{old}";
        Directory.CreateDirectory(Path.GetDirectoryName(PathOf(legacy))!);
        File.Move(PathOf(expected), PathOf(legacy));
        // Spostamento fatto ma chiave non salvata: il file è già nella cartella giusta.
        var stale = $"trips/{trip.Id}/{interrupted}";
        using (var scope = factory.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<IAppDbContext>();
            await db.Attachments.Where(a => a.Id == old).ExecuteUpdateAsync(s => s.SetProperty(a => a.StorageKey, legacy));
            await db.Attachments.Where(a => a.Id == interrupted).ExecuteUpdateAsync(s => s.SetProperty(a => a.StorageKey, stale));
        }

        await SyncAsync(trip.Id);

        Assert.Equal(expected, await KeyAsync(old));
        Assert.StartsWith($"{await NumberAsync(trip.Id)} - Napoli/Documents/interrotto (", await KeyAsync(interrupted));
        Assert.Equal("vecchio", await owner.GetStringAsync($"/api/trips/{trip.Id}/attachments/{old}/content"));
        Assert.Equal("interrotto", await owner.GetStringAsync($"/api/trips/{trip.Id}/attachments/{interrupted}/content"));
        Assert.False(Directory.Exists(PathOf($"trips/{trip.Id}")));
    }

    [Fact]
    public async Task FilesInAnotherFolderOfTheTrip_AreFoundAfterARestoreFromDifferentMoments()
    {
        var (owner, _) = await factory.CreateUserAsync();
        var trip = await Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Torino", startDate = "2027-05-01", endDate = "2027-05-02" }));
        trip = await Read(await owner.PostAsync($"/api/trips/{trip.Id}/attachments", Upload("biglietto.pdf", "biglietto")));
        trip = await Read(await owner.PostAsync($"/api/trips/{trip.Id}/attachments", Upload("mappa.pdf", "mappa")));
        var ticket = trip.Attachments.Single(a => a.FileName == "biglietto.pdf").Id;
        var map = trip.Attachments.Single(a => a.FileName == "mappa.pdf").Id;
        var number = await NumberAsync(trip.Id);
        var ticketKey = await KeyAsync(ticket);
        var mapKey = await KeyAsync(map);
        Assert.StartsWith($"{number} - Torino/", ticketKey);

        // Database e allegati ripristinati da momenti diversi, con il viaggio rinominato in mezzo: il database dice
        // "Torino", i file stanno nella cartella di un altro nome (successivo se gli allegati sono più nuovi, precedente
        // se sono più vecchi). La chiave salvata coincide con quella attesa, quindi senza ricerca nessuno li sposterebbe.
        var newer = $"{number} - Torino d’inverno/Documents/{Path.GetFileName(ticketKey)}";
        Directory.CreateDirectory(Path.GetDirectoryName(PathOf(newer))!);
        File.Move(PathOf(ticketKey), PathOf(newer));
        var older = $"{number} - Torino in treno/Documents/{Path.GetFileName(mapKey)}";
        Directory.CreateDirectory(Path.GetDirectoryName(PathOf(older))!);
        File.Move(PathOf(mapKey), PathOf(older));
        // Un file con lo stesso pezzo di id in un altro viaggio non conta.
        var other = $"{number + 1000} - Altro/Documents/{Path.GetFileName(mapKey)}";
        Directory.CreateDirectory(Path.GetDirectoryName(PathOf(other))!);
        await File.WriteAllTextAsync(PathOf(other), "altro");
        Assert.Equal(HttpStatusCode.NotFound, (await owner.GetAsync($"/api/trips/{trip.Id}/attachments/{ticket}/content")).StatusCode);

        await SyncAsync(trip.Id);

        Assert.Equal(ticketKey, await KeyAsync(ticket));
        Assert.Equal(mapKey, await KeyAsync(map));
        Assert.Equal("biglietto", await owner.GetStringAsync($"/api/trips/{trip.Id}/attachments/{ticket}/content"));
        Assert.Equal("mappa", await owner.GetStringAsync($"/api/trips/{trip.Id}/attachments/{map}/content"));
        Assert.False(Directory.Exists(PathOf($"{number} - Torino d’inverno")));
        Assert.False(Directory.Exists(PathOf($"{number} - Torino in treno")));
        Assert.Equal("altro", await File.ReadAllTextAsync(PathOf(other)));
        Directory.Delete(PathOf($"{number + 1000} - Altro"), recursive: true);
    }

    [Fact]
    public async Task NewTrips_GetTheNextNumber()
    {
        var (owner, _) = await factory.CreateUserAsync();
        var first = await Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Uno", startDate = "2027-05-01", endDate = "2027-05-01" }));
        var second = await Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Due", startDate = "2027-05-01", endDate = "2027-05-01" }));
        Assert.True(await NumberAsync(second.Id) > await NumberAsync(first.Id));
    }
}
