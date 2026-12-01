using System.Collections.Concurrent;
using System.Threading.Channels;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Photos;

namespace TravelPlanner.Application.Trips;

/// <summary>
/// Viaggi da riallineare dopo una modifica (nome, tappe, collegamenti dei file): li elabora il servizio in background
/// dell'API, un viaggio alla volta e una volta sola anche se cambia più volte nel frattempo.
/// </summary>
public class TripFolderQueue
{
    /// <summary>Attesa prima di ricontrollare le foto: Immich applica descrizione, tag e spostamenti in background.</summary>
    public static readonly TimeSpan CheckDelay = TimeSpan.FromMinutes(1);

    private readonly Channel<(Guid TripId, bool Check)> channel = Channel.CreateUnbounded<(Guid, bool)>();
    private readonly ConcurrentDictionary<Guid, byte> pending = new();

    public void Enqueue(Guid tripId) => Add(tripId, false);

    /// <summary>Ricontrollo dopo <see cref="CheckDelay"/>; non ne chiede un altro (poi c'è il giro completo).</summary>
    public void CheckLater(Guid tripId) =>
        _ = Task.Delay(CheckDelay).ContinueWith(_ => Add(tripId, true), TaskScheduler.Default);

    public async ValueTask<(Guid TripId, bool Check)> DequeueAsync(CancellationToken ct)
    {
        var item = await channel.Reader.ReadAsync(ct);
        pending.TryRemove(item.TripId, out _);
        return item;
    }

    private void Add(Guid tripId, bool check)
    {
        if (pending.TryAdd(tripId, 0))
            channel.Writer.TryWrite((tripId, check));
    }
}

/// <summary>
/// Tiene in ordine la cartella di un viaggio (<see cref="TripFolders"/>): sposta i file quando il viaggio cambia nome
/// o un file passa da documento a scontrino (e viceversa), compresi quelli salvati prima della M37 in
/// "trips/&lt;id&gt;/", poi allinea l'album delle foto (<see cref="PhotoService.SyncAsync"/>). Si può ripetere: ogni
/// file prima si sposta, poi si salva la nuova chiave; se il salvataggio non arriva, il giro dopo trova il file già
/// al suo posto e salva soltanto.
/// </summary>
public class TripFolderService(IAppDbContext db, IFileStorage storage, PhotoService photos, TripFolderQueue queue, ILogger<TripFolderService> logger)
{
    /// <param name="check">Ricontrollo chiesto da un giro precedente: non ne chiede un altro.</param>
    public async Task SyncAsync(Guid tripId, bool check = false, CancellationToken ct = default)
    {
        var trip = await db.Trips.AsNoTracking().Where(t => t.Id == tripId).Select(t => new { t.Number, t.Name }).FirstOrDefaultAsync(ct);
        if (trip is null)
            return;
        var folder = TripFolders.FolderName(trip.Number, trip.Name);
        var attachments = await db.Attachments.AsNoTracking().Where(a => a.TripId == tripId).ToListAsync(ct);
        foreach (var attachment in attachments)
        {
            var key = TripFolders.AttachmentKey(folder, attachment);
            if (key == attachment.StorageKey)
                continue;
            if (!await storage.MoveAsync(attachment.StorageKey, key, ct))
            {
                logger.LogWarning("File {Key} del viaggio {TripId} mancante: non si sposta", attachment.StorageKey, tripId);
                continue;
            }
            // Solo se nel frattempo nessuno l'ha cambiata (es. un altro giro dello stesso viaggio).
            await db.Attachments.Where(a => a.Id == attachment.Id && a.StorageKey == attachment.StorageKey)
                .ExecuteUpdateAsync(s => s.SetProperty(a => a.StorageKey, key), ct);
        }

        try
        {
            if (await photos.SyncAsync(tripId, ct) && !check)
                queue.CheckLater(tripId);
        }
        catch (PhotoLibraryUnavailableException e)
        {
            logger.LogWarning(e, "Album delle foto del viaggio {TripId} non allineato: si riprova più tardi", tripId);
        }
    }

    /// <summary>Tutti i viaggi (all'avvio e periodicamente, per i giri non riusciti); restituisce quanti ne ha visti.</summary>
    public async Task<int> SyncAllAsync(CancellationToken ct = default)
    {
        var ids = await db.Trips.AsNoTracking().OrderBy(t => t.Number).Select(t => t.Id).ToListAsync(ct);
        foreach (var id in ids)
        {
            try
            {
                await SyncAsync(id, ct: ct);
            }
            catch (Exception e) when (e is not OperationCanceledException)
            {
                logger.LogWarning(e, "Cartella del viaggio {TripId} non allineata", id);
            }
        }
        return ids.Count;
    }
}
