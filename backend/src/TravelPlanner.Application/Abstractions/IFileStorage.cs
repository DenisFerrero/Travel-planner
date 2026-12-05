namespace TravelPlanner.Application.Abstractions;

/// <summary>Spazio del disco (o volume) che contiene l'archivio, in byte.</summary>
public record StorageSpace(long FreeBytes, long TotalBytes);

/// <summary>Archivio dei file allegati (cartella locale/volume Docker; in futuro anche S3/MinIO).</summary>
public interface IFileStorage
{
    Task SaveAsync(string key, Stream content, CancellationToken ct = default);

    /// <summary>Contenuto del file, oppure null se non esiste.</summary>
    Task<Stream?> OpenReadAsync(string key, CancellationToken ct = default);

    Task<bool> ExistsAsync(string key, CancellationToken ct = default);

    /// <summary>
    /// Chiavi dei file con il nome che corrisponde a <paramref name="fileNamePattern"/> (caratteri jolly * e ?), in
    /// qualunque cartella; escluse quelle che iniziano con un punto (es. ".restore" del ripristino).
    /// </summary>
    Task<IReadOnlyList<string>> FindAsync(string fileNamePattern, CancellationToken ct = default);

    Task DeleteAsync(string key, CancellationToken ct = default);

    /// <summary>
    /// Sposta il file. Si può ripetere: se il file è già nella nuova posizione (spostamento interrotto prima di salvare
    /// la nuova chiave) restituisce comunque true; false se non c'è né nella vecchia né nella nuova.
    /// </summary>
    Task<bool> MoveAsync(string fromKey, string toKey, CancellationToken ct = default);

    /// <summary>Elimina tutti i file con chiave che inizia con <paramref name="prefix"/> (es. tutti quelli di un viaggio).</summary>
    Task DeletePrefixAsync(string prefix, CancellationToken ct = default);

    /// <summary>Spazio libero e totale dove stanno i file; null se non si riesce a leggerlo.</summary>
    StorageSpace? Space();
}
