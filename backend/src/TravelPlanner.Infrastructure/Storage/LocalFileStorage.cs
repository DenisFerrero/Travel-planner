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

    public StorageSpace? Space() => DiskSpace.Of(Root);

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

    public Task<bool> ExistsAsync(string key, CancellationToken ct = default) => Task.FromResult(File.Exists(PathOf(key)));

    public Task<IReadOnlyList<string>> FindAsync(string fileNamePattern, CancellationToken ct = default)
    {
        var root = Root;
        if (!Directory.Exists(root))
            return Task.FromResult<IReadOnlyList<string>>([]);
        var options = new EnumerationOptions { RecurseSubdirectories = true, IgnoreInaccessible = true, MatchCasing = MatchCasing.CaseSensitive };
        var keys = Directory.EnumerateFiles(root, fileNamePattern, options)
            .Select(path => Path.GetRelativePath(root, path).Replace(Path.DirectorySeparatorChar, '/'))
            .Where(key => !key.Split('/').Any(part => part.StartsWith('.')))
            .ToList();
        return Task.FromResult<IReadOnlyList<string>>(keys);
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

/// <summary>Spazio del disco che contiene una cartella (anche un volume Docker montato).</summary>
public static class DiskSpace
{
    public static StorageSpace? Of(string path)
    {
        try
        {
            // La cartella può non esistere ancora (nessun file caricato): conta il disco della prima che esiste.
            var existing = Path.GetFullPath(path);
            while (!Directory.Exists(existing) && Path.GetDirectoryName(existing) is { } parent)
                existing = parent;
            // Su Windows DriveInfo vuole la radice ("C:\"); su Linux legge il file system di qualunque cartella.
            var drive = new DriveInfo(OperatingSystem.IsWindows() ? Path.GetPathRoot(existing)! : existing);
            return new StorageSpace(drive.AvailableFreeSpace, drive.TotalSize);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or ArgumentException)
        {
            return null;
        }
    }
}
