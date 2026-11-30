using System.Collections.Concurrent;
using System.Text;
using TravelPlanner.Application.Photos;

namespace TravelPlanner.Tests.Infrastructure;

/// <summary>Immich in memoria. Data e posizione delle foto caricate le decide il test (<see cref="Metadata"/>), per nome del file.</summary>
public class FakePhotoLibrary : IPhotoLibrary
{
    public sealed class Album
    {
        public required string Name { get; init; }
        public HashSet<string> SharedWith { get; } = [];
        public List<LibraryPhoto> Photos { get; } = [];
    }

    public ConcurrentDictionary<string, Album> Albums { get; } = new();

    /// <summary>Metadati "letti" dal file: (ora locale dello scatto, latitudine, longitudine).</summary>
    public ConcurrentDictionary<string, (DateTime? TakenAt, double? Lat, double? Lon)> Metadata { get; } = new();

    /// <summary>Email degli utenti che esistono in Immich.</summary>
    public HashSet<string> Users { get; } = [];

    public bool Fail { get; set; }

    public Task<string> CreateAlbumAsync(string name, string description, CancellationToken ct = default)
    {
        Check();
        var id = Guid.NewGuid().ToString();
        Albums[id] = new Album { Name = name };
        return Task.FromResult(id);
    }

    public Task ShareAlbumAsync(string albumId, IReadOnlyCollection<string> emails, CancellationToken ct = default)
    {
        Check();
        lock (Users)
            Albums[albumId].SharedWith.UnionWith(emails.Where(Users.Contains));
        return Task.CompletedTask;
    }

    public Task<IReadOnlyList<LibraryPhoto>> ListAsync(string albumId, CancellationToken ct = default)
    {
        Check();
        return Task.FromResult<IReadOnlyList<LibraryPhoto>>([.. Albums[albumId].Photos]);
    }

    public async Task<string> UploadAsync(string albumId, Stream content, string fileName, DateTimeOffset modifiedAt, CancellationToken ct = default)
    {
        Check();
        using var reader = new StreamReader(content, Encoding.UTF8);
        await reader.ReadToEndAsync(ct);
        var (takenAt, lat, lon) = Metadata.TryGetValue(fileName, out var m) ? m : (modifiedAt.DateTime, null, null);
        var id = Guid.NewGuid().ToString();
        lock (Albums[albumId].Photos)
            Albums[albumId].Photos.Add(new LibraryPhoto(id, fileName.EndsWith(".mp4"), takenAt, lat, lon, 4000, 3000, fileName));
        return id;
    }

    public Task<LibraryFile?> OpenAsync(string photoId, PhotoSize size, CancellationToken ct = default)
    {
        Check();
        var exists = Albums.Values.Any(a => a.Photos.Any(p => p.Id == photoId));
        return Task.FromResult(exists ? new LibraryFile(new MemoryStream(Encoding.UTF8.GetBytes($"{size}:{photoId}")), "image/jpeg") : null);
    }

    private void Check()
    {
        if (Fail)
            throw new PhotoLibraryUnavailableException("Immich non raggiungibile");
    }
}
