using Microsoft.Extensions.Options;
using TravelPlanner.Application.Abstractions;

namespace TravelPlanner.Infrastructure.Storage;

public class StorageOptions
{
    public const string SectionName = "Storage";

    /// <summary>Cartella dei file allegati (in produzione un volume Docker).</summary>
    public string RootPath { get; set; } = "data/attachments";
}

/// <summary>Allegati su disco: la chiave è un percorso relativo alla cartella radice.</summary>
public class LocalFileStorage(IOptions<StorageOptions> options) : IFileStorage
{
    private string Root => Path.GetFullPath(options.Value.RootPath);

    private string PathOf(string key)
    {
        var path = Path.GetFullPath(Path.Combine(Root, key));
        // Le chiavi le genera il server, ma un percorso fuori dalla radice non deve mai essere toccato.
        if (!path.StartsWith(Root + Path.DirectorySeparatorChar, StringComparison.Ordinal))
            throw new ArgumentException($"Chiave non valida: {key}", nameof(key));
        return path;
    }

    public async Task SaveAsync(string key, Stream content, CancellationToken ct = default)
    {
        var path = PathOf(key);
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        await using var file = new FileStream(path, FileMode.Create, FileAccess.Write, FileShare.None, 81920, useAsync: true);
        await content.CopyToAsync(file, ct);
    }

    public Task<Stream?> OpenReadAsync(string key, CancellationToken ct = default)
    {
        var path = PathOf(key);
        return Task.FromResult<Stream?>(File.Exists(path) ? new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.Read, 81920, useAsync: true) : null);
    }

    public Task DeleteAsync(string key, CancellationToken ct = default)
    {
        var path = PathOf(key);
        if (File.Exists(path))
        {
            File.Delete(path);
            RemoveEmptyFolders(Path.GetDirectoryName(path)!);
        }
        return Task.CompletedTask;
    }

    public Task<bool> MoveAsync(string fromKey, string toKey, CancellationToken ct = default)
    {
        var from = PathOf(fromKey);
        var to = PathOf(toKey);
        if (!File.Exists(from))
            return Task.FromResult(File.Exists(to));
        Directory.CreateDirectory(Path.GetDirectoryName(to)!);
        File.Move(from, to, overwrite: true);
        RemoveEmptyFolders(Path.GetDirectoryName(from)!);
        return Task.FromResult(true);
    }

    /// <summary>Toglie le cartelle rimaste vuote risalendo fino alla radice (esclusa).</summary>
    private void RemoveEmptyFolders(string folder)
    {
        while (folder.StartsWith(Root + Path.DirectorySeparatorChar, StringComparison.Ordinal)
            && Directory.Exists(folder) && !Directory.EnumerateFileSystemEntries(folder).Any())
        {
            Directory.Delete(folder);
            folder = Path.GetDirectoryName(folder)!;
        }
    }

    public Task DeletePrefixAsync(string prefix, CancellationToken ct = default)
    {
        var path = PathOf(prefix.TrimEnd('/'));
        if (Directory.Exists(path))
            Directory.Delete(path, recursive: true);
        return Task.CompletedTask;
    }
}
