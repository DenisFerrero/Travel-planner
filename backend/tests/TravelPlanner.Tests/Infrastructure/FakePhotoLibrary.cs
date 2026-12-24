using System.Collections.Concurrent;
using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;
using TravelPlanner.Application.Photos;

namespace TravelPlanner.Tests.Infrastructure;

/// <summary>
/// Immich in memoria, che fa anche da lettore dei metadati dei file: data e posizione delle foto caricate le decide il
/// test (<see cref="Metadata"/>), per nome del file.
/// </summary>
public class FakePhotoLibrary : IPhotoLibrary, IMediaMetadataReader
{
    public const string ServiceUserId = "u-servizio";

    public sealed class Album
    {
        public required string Name { get; set; }
        public HashSet<string> SharedWith { get; } = [];
        public List<LibraryPhoto> Photos { get; } = [];
    }

    /// <summary>Foto caricata con quello che Travel Planner le ha dato.</summary>
    public sealed class Asset
    {
        public string? Sidecar { get; init; }
        public IReadOnlyDictionary<string, object?>? Metadata { get; init; }
        public string? Description { get; set; }
        public HashSet<string> Tags { get; } = [];
        public int Refreshes { get; set; }

        /// <summary>Modifiche di descrizione o tag: in Immich ognuna riscrive il file XMP e rilegge i metadati.</summary>
        public int Writes { get; set; }
    }

    public ConcurrentDictionary<string, Album> Albums { get; } = new();

    public ConcurrentDictionary<string, Asset> Assets { get; } = new();

    /// <summary>Tutti i tag esistenti (anche quelli senza foto).</summary>
    public HashSet<string> AllTags { get; } = [];

    /// <summary>Metadati "letti" dal file: (ora locale dello scatto, latitudine, longitudine).</summary>
    public ConcurrentDictionary<string, (DateTime? TakenAt, double? Lat, double? Lon)> Metadata { get; } = new();

    /// <summary>Email degli utenti che esistono in Immich.</summary>
    public HashSet<string> Users { get; } = [];

    public bool Fail { get; set; }

    /// <summary>Il prossimo caricamento è un doppione di questa foto (Immich restituisce quella e ignora il file XMP).</summary>
    public string? DuplicateOf { get; set; }

    public Task<string> CreateAlbumAsync(string name, string description, CancellationToken ct = default)
    {
        Check();
        var id = Guid.NewGuid().ToString();
        Albums[id] = new Album { Name = name };
        return Task.FromResult(id);
    }

    public Task RenameAlbumAsync(string albumId, string name, CancellationToken ct = default)
    {
        Check();
        Albums[albumId].Name = name;
        return Task.CompletedTask;
    }

    public Task ShareAlbumAsync(string albumId, IReadOnlyCollection<string> emails, CancellationToken ct = default)
    {
        Check();
        lock (Users)
        {
            Albums[albumId].SharedWith.IntersectWith(emails);
            Albums[albumId].SharedWith.UnionWith(emails.Where(Users.Contains));
        }
        return Task.CompletedTask;
    }

    public Task RemoveFromAlbumAsync(string albumId, IReadOnlyCollection<string> photoIds, CancellationToken ct = default)
    {
        Check();
        lock (Albums[albumId].Photos)
            Albums[albumId].Photos.RemoveAll(p => photoIds.Contains(p.Id));
        return Task.CompletedTask;
    }

    public Task<IReadOnlyList<LibraryPhoto>> ListAsync(string albumId, CancellationToken ct = default)
    {
        Check();
        lock (Albums[albumId].Photos)
            return Task.FromResult<IReadOnlyList<LibraryPhoto>>(
                [.. Albums[albumId].Photos.Select(p => p with { Description = Assets.TryGetValue(p.Id, out var a) ? a.Description : null })]);
    }

    public Task<IReadOnlySet<string>> TaggedAsync(string albumId, string tag, CancellationToken ct = default)
    {
        Check();
        lock (Albums[albumId].Photos)
        lock (AllTags)
            return Task.FromResult<IReadOnlySet<string>>(Albums[albumId].Photos
                .Where(p => Assets.TryGetValue(p.Id, out var a) && a.Tags.Any(t => t == tag || t.StartsWith(tag + "/", StringComparison.Ordinal)))
                .Select(p => p.Id).ToHashSet());
    }

    public async Task<LibraryUpload> UploadAsync(string albumId, Stream content, string fileName, DateTimeOffset modifiedAt, string? sidecarXmp,
        IReadOnlyDictionary<string, object?>? metadata, CancellationToken ct = default)
    {
        Check();
        using var reader = new StreamReader(content, Encoding.UTF8);
        await reader.ReadToEndAsync(ct);
        var (takenAt, lat, lon) = Metadata.TryGetValue(fileName, out var m) ? m : (modifiedAt.DateTime, null, null);
        // Come Immich: la posizione del file XMP vale se il file non ne ha.
        if (lat is null && sidecarXmp is not null && Coordinate(sidecarXmp, "GPSLatitude") is { } sidecarLat)
            (lat, lon) = (sidecarLat, Coordinate(sidecarXmp, "GPSLongitude"));
        if (DuplicateOf is { } duplicate)
        {
            DuplicateOf = null;
            var original = Albums.Values.SelectMany(a => a.Photos).First(p => p.Id == duplicate);
            if (!Albums[albumId].Photos.Any(p => p.Id == duplicate))
                AddToAlbum(albumId, original);
            return new LibraryUpload(duplicate, true);
        }
        var id = Guid.NewGuid().ToString();
        // Come Immich: descrizione e tag dal file XMP.
        var asset = new Asset { Sidecar = sidecarXmp, Metadata = metadata, Description = SidecarDescription(sidecarXmp) };
        var tags = SidecarTags(sidecarXmp);
        lock (AllTags)
        {
            asset.Tags.UnionWith(tags);
            AllTags.UnionWith(tags);
        }
        Assets[id] = asset;
        AddToAlbum(albumId, new LibraryPhoto(id, fileName.EndsWith(".mp4"), takenAt, lat, lon, 4000, 3000, fileName, ServiceUserId));
        return new LibraryUpload(id, false);
    }

    private static string? SidecarDescription(string? xmp) =>
        xmp is null ? null : Regex.Match(xmp, @"<dc:description>\s*<rdf:Alt>\s*<rdf:li[^>]*>([^<]*)</rdf:li>") is { Success: true } m
            ? System.Net.WebUtility.HtmlDecode(m.Groups[1].Value) : null;

    private static List<string> SidecarTags(string? xmp) =>
        xmp is null || Regex.Match(xmp, @"<digiKam:TagsList>(.*?)</digiKam:TagsList>", RegexOptions.Singleline) is not { Success: true } list
            ? []
            : [.. Regex.Matches(list.Groups[1].Value, @"<rdf:li>([^<]*)</rdf:li>").Select(m => System.Net.WebUtility.HtmlDecode(m.Groups[1].Value))];

    /// <summary>Immich perde la posizione della foto (come dopo due letture dei metadati insieme).</summary>
    public void LoseLocation(string photoId)
    {
        foreach (var album in Albums.Values)
            lock (album.Photos)
                for (var i = 0; i < album.Photos.Count; i++)
                    if (album.Photos[i].Id == photoId)
                        album.Photos[i] = album.Photos[i] with { Latitude = null, Longitude = null };
    }

    /// <summary>Foto aggiunta all'album dall'app Immich da un altro utente.</summary>
    public void AddToAlbum(string albumId, LibraryPhoto photo)
    {
        lock (Albums[albumId].Photos)
            Albums[albumId].Photos.Add(photo);
    }

    public Task SetDescriptionAsync(string photoId, string description, CancellationToken ct = default)
    {
        Check();
        Assets[photoId].Description = description;
        Assets[photoId].Writes++;
        return Task.CompletedTask;
    }

    public Task SetLocationAsync(string photoId, double latitude, double longitude, CancellationToken ct = default)
    {
        Check();
        foreach (var album in Albums.Values)
            lock (album.Photos)
                for (var i = 0; i < album.Photos.Count; i++)
                    if (album.Photos[i].Id == photoId)
                        album.Photos[i] = album.Photos[i] with { Latitude = latitude, Longitude = longitude };
        Assets[photoId].Writes++;
        return Task.CompletedTask;
    }

    public Task TagAsync(string photoId, IReadOnlyCollection<string> tags, CancellationToken ct = default)
    {
        Check();
        lock (AllTags)
        {
            AllTags.UnionWith(tags);
            Assets[photoId].Tags.UnionWith(tags);
            Assets[photoId].Writes++;
        }
        return Task.CompletedTask;
    }

    public Task UntagAsync(string photoId, IReadOnlyCollection<string> tags, CancellationToken ct = default)
    {
        Check();
        lock (AllTags)
        {
            var asset = Assets[photoId];
            if (asset.Tags.Overlaps(tags))
                asset.Writes++;
            asset.Tags.ExceptWith(tags);
        }
        return Task.CompletedTask;
    }

    public Task DeleteTagsAsync(IReadOnlyCollection<string> tags, CancellationToken ct = default)
    {
        Check();
        // Come Immich: con il tag spariscono anche quelli sotto, da tutte le foto.
        bool Deleted(string t) => tags.Any(d => t == d || t.StartsWith(d + "/", StringComparison.Ordinal));
        lock (AllTags)
        {
            AllTags.RemoveWhere(Deleted);
            // Come Immich: eliminare un tag riscrive il file XMP delle foto che lo avevano.
            foreach (var asset in Assets.Values)
                if (asset.Tags.RemoveWhere(Deleted) > 0)
                    asset.Writes++;
        }
        return Task.CompletedTask;
    }

    public Task RefreshAsync(IReadOnlyCollection<string> photoIds, CancellationToken ct = default)
    {
        Check();
        foreach (var id in photoIds)
            if (Assets.TryGetValue(id, out var asset))
                asset.Refreshes++;
        return Task.CompletedTask;
    }

    /// <summary>Foto messe nel cestino.</summary>
    public HashSet<string> Trashed { get; } = [];

    public Task DeleteAsync(IReadOnlyCollection<string> photoIds, CancellationToken ct = default)
    {
        Check();
        foreach (var album in Albums.Values)
            lock (album.Photos)
                album.Photos.RemoveAll(p => photoIds.Contains(p.Id));
        lock (Trashed)
            Trashed.UnionWith(photoIds);
        return Task.CompletedTask;
    }

    /// <summary>Id Immich degli utenti: "u-" e l'email.</summary>
    public Task<IReadOnlyDictionary<string, string>> UsersAsync(CancellationToken ct = default)
    {
        Check();
        lock (Users)
            return Task.FromResult<IReadOnlyDictionary<string, string>>(Users.ToDictionary(e => "u-" + e, e => e));
    }

    public Task<PhotoServerStatus> ServerStatusAsync(CancellationToken ct = default)
    {
        Check();
        return Task.FromResult(new PhotoServerStatus("3.4.2", "travel-planner@foto.example", "Travel Planner", false));
    }

    public Task<LibraryFile?> OpenAsync(string photoId, PhotoSize size, CancellationToken ct = default)
    {
        Check();
        var exists = Albums.Values.Any(a => a.Photos.Any(p => p.Id == photoId));
        return Task.FromResult(exists ? new LibraryFile(new MemoryStream(Encoding.UTF8.GetBytes($"{size}:{photoId}")), "image/jpeg") : null);
    }

    public MediaMetadata Read(Stream content, string fileName) =>
        Metadata.TryGetValue(fileName, out var m) ? new MediaMetadata(m.TakenAt, false, m.Lat, m.Lon) : MediaMetadata.None;

    /// <summary>Coordinata XMP ("45,4.152N") in gradi.</summary>
    private static double? Coordinate(string xmp, string tag)
    {
        var match = Regex.Match(xmp, $@"{tag}>(\d+),([\d.]+)([NSEW])<");
        if (!match.Success)
            return null;
        var value = double.Parse(match.Groups[1].Value, CultureInfo.InvariantCulture) + double.Parse(match.Groups[2].Value, CultureInfo.InvariantCulture) / 60;
        return match.Groups[3].Value is "S" or "W" ? -value : value;
    }

    private void Check()
    {
        if (Fail)
            throw new PhotoLibraryUnavailableException("Immich non raggiungibile");
    }
}
