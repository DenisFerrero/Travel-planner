using System.Collections.Concurrent;
using System.Globalization;
using System.Threading.Channels;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Photos;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Trips;

/// <summary>
/// Viaggi da riallineare dopo una modifica (nome, tappe, collegamenti dei file): li elabora il servizio in background
/// dell'API, un viaggio alla volta e una volta sola anche se cambia più volte nel frattempo.
/// </summary>
public class TripFolderQueue
{
    /// <summary>Attesa prima di ricontrollare le foto: Immich applica descrizione, tag e spostamenti in background.</summary>
    public static readonly TimeSpan CheckDelay = TimeSpan.FromMinutes(1);

    /// <summary>Ricontrolli di fila al massimo (una modifica per foto a ogni giro); poi c'è il giro completo.</summary>
    public const int MaxChecks = 5;

    private readonly Channel<(Guid TripId, int Check)> channel = Channel.CreateUnbounded<(Guid, int)>();
    private readonly ConcurrentDictionary<Guid, byte> pending = new();

    /// <summary>Viaggi in attesa di essere allineati (pagina Stato del sistema).</summary>
    public int Pending => pending.Count;

    public void Enqueue(Guid tripId) => Add(tripId, 0);

    /// <summary>Ricontrollo numero <paramref name="check"/> dopo <see cref="CheckDelay"/>, se non si è già all'ultimo.</summary>
    public void CheckLater(Guid tripId, int check = 1)
    {
        if (check <= MaxChecks)
            _ = Task.Delay(CheckDelay).ContinueWith(_ => Add(tripId, check), TaskScheduler.Default);
    }

    /// <summary>Viaggio e numero del ricontrollo (0 dopo una modifica).</summary>
    public async ValueTask<(Guid TripId, int Check)> DequeueAsync(CancellationToken ct)
    {
        var item = await channel.Reader.ReadAsync(ct);
        pending.TryRemove(item.TripId, out _);
        return item;
    }

    private void Add(Guid tripId, int check)
    {
        if (pending.TryAdd(tripId, 0))
            channel.Writer.TryWrite((tripId, check));
    }
}

/// <summary>
/// Tiene in ordine la cartella di un viaggio (<see cref="TripFolders"/>): sposta i file quando il viaggio cambia nome
/// o un file passa da documento a scontrino (e viceversa), poi allinea l'album delle foto (<see cref="PhotoService.SyncAsync"/>). Si può ripetere: ogni
/// file prima si sposta, poi si salva la nuova chiave; se il salvataggio non arriva, il giro dopo trova il file già
/// al suo posto e salva soltanto.
/// </summary>
public class TripFolderService(IAppDbContext db, IFileStorage storage, PhotoService photos, TripFolderQueue queue, BackgroundJobMonitor monitor,
    ILogger<TripFolderService> logger)
{
    /// <summary>Errore dell'album delle foto nell'ultimo <see cref="SyncAsync"/> (Immich non raggiungibile), per il giro completo.</summary>
    private PhotoLibraryUnavailableException? _photoError;

    /// <param name="check">Numero del ricontrollo chiesto da un giro precedente (0 dopo una modifica).</param>
    public async Task SyncAsync(Guid tripId, int check = 0, CancellationToken ct = default)
    {
        _photoError = null;
        var trip = await db.Trips.AsNoTracking().Where(t => t.Id == tripId).Select(t => new { t.Number, t.Name }).FirstOrDefaultAsync(ct);
        if (trip is null)
            return;
        var folder = TripFolders.FolderName(trip.Number, trip.Name);
        var attachments = await db.Attachments.AsNoTracking().Where(a => a.TripId == tripId).ToListAsync(ct);
        foreach (var attachment in attachments)
        {
            var key = TripFolders.AttachmentKey(folder, attachment);
            if (key == attachment.StorageKey ? await storage.ExistsAsync(key, ct) : await storage.MoveAsync(attachment.StorageKey, key, ct))
            {
                if (key != attachment.StorageKey)
                    await SaveKeyAsync(attachment, key, ct);
                continue;
            }

            // Il file non è dove dice il database: succede ripristinando database e allegati di momenti diversi (un
            // viaggio rinominato in mezzo, docs/backup.md#ripristino-coerente). Si cerca per id nelle cartelle del viaggio.
            var found = await FindAsync(tripId, trip.Number, attachment, ct);
            if (found is null || !await storage.MoveAsync(found, key, ct))
            {
                logger.LogWarning("File {Key} del viaggio {TripId} mancante: non si sposta", attachment.StorageKey, tripId);
                continue;
            }
            logger.LogInformation("File {Key} del viaggio {TripId} ritrovato in {Found}", attachment.StorageKey, tripId, found);
            if (key != attachment.StorageKey)
                await SaveKeyAsync(attachment, key, ct);
        }

        try
        {
            if (await photos.SyncAsync(tripId, ct))
                queue.CheckLater(tripId, check + 1);
        }
        catch (PhotoLibraryUnavailableException e)
        {
            logger.LogWarning(e, "Album delle foto del viaggio {TripId} non allineato: si riprova più tardi", tripId);
            _photoError = e;
        }
    }

    /// <summary>Solo se nel frattempo nessuno l'ha cambiata (es. un altro giro dello stesso viaggio).</summary>
    private Task SaveKeyAsync(Attachment attachment, string key, CancellationToken ct) =>
        db.Attachments.Where(a => a.Id == attachment.Id && a.StorageKey == attachment.StorageKey)
            .ExecuteUpdateAsync(s => s.SetProperty(a => a.StorageKey, key), ct);

    /// <summary>
    /// Il file dell'allegato in un'altra cartella dello stesso viaggio ("12 - nome vecchio/...", o "trips/..." di prima
    /// della M37), riconosciuto dal pezzo dell'id nel nome; null se non c'è o se ce n'è più di uno.
    /// </summary>
    private async Task<string?> FindAsync(Guid tripId, int tripNumber, Attachment attachment, CancellationToken ct)
    {
        var id = attachment.Id.ToString("N")[^8..];
        var extension = Path.GetExtension(attachment.FileName).ToLowerInvariant();
        var candidates = (await storage.FindAsync($"*({id}){extension}", ct))
            .Concat(await storage.FindAsync(id + extension, ct))
            .Concat(await storage.FindAsync(attachment.Id.ToString(), ct))
            .Where(key => BelongsToTrip(key, tripId, tripNumber))
            .Distinct()
            .ToList();
        return candidates.Count == 1 ? candidates[0] : null;
    }

    private static bool BelongsToTrip(string key, Guid tripId, int tripNumber)
    {
        var top = key.Split('/')[0];
        return top == tripNumber.ToString(CultureInfo.InvariantCulture)
            || top.StartsWith($"{tripNumber} - ", StringComparison.Ordinal)
            || key.StartsWith($"trips/{tripId}/", StringComparison.Ordinal);
    }

    /// <summary>Tutti i viaggi (all'avvio e periodicamente, per i giri non riusciti); restituisce quanti ne ha visti.</summary>
    public async Task<int> SyncAllAsync(CancellationToken ct = default)
    {
        var ids = await db.Trips.AsNoTracking().OrderBy(t => t.Number).Select(t => t.Id).ToListAsync(ct);
        var failures = 0;
        string? lastError = null;
        foreach (var id in ids)
        {
            try
            {
                await SyncAsync(id, ct: ct);
                if (_photoError is { } photoError)
                {
                    failures++;
                    lastError = photoError.InnerException?.Message ?? photoError.Message;
                }
            }
            catch (Exception e) when (e is not OperationCanceledException)
            {
                logger.LogWarning(e, "Cartella del viaggio {TripId} non allineata", id);
                failures++;
                lastError = e.Message;
            }
        }
        monitor.Report(BackgroundJob.TripFolders, failures, lastError, ids.Count);
        return ids.Count;
    }
}
