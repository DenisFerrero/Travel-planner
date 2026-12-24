using System.Globalization;
using MetadataExtractor;
using MetadataExtractor.Formats.Exif;
using MetadataExtractor.Formats.QuickTime;
using Microsoft.Extensions.Logging;
using TravelPlanner.Application.Photos;

namespace TravelPlanner.Infrastructure.Photos;

/// <summary>
/// Data e posizione dello scatto con MetadataExtractor: EXIF per le foto (JPEG, HEIC, PNG, WebP, DNG...), intestazioni
/// QuickTime per i video (MP4, MOV), dove l'ora è in UTC e va portata all'ora del luogo con il fuso del GPS.
/// </summary>
public class MediaMetadataReader(ILogger<MediaMetadataReader> logger) : IMediaMetadataReader
{
    public MediaMetadata Read(Stream content, string fileName)
    {
        var start = content.Position;
        try
        {
            var directories = ImageMetadataReader.ReadMetadata(content);
            var gps = directories.OfType<GpsDirectory>().FirstOrDefault()?.GetGeoLocation();
            double? latitude = gps is { IsZero: false } ? gps.Value.Latitude : null;
            double? longitude = gps is { IsZero: false } ? gps.Value.Longitude : null;

            var exif = directories.OfType<ExifSubIfdDirectory>().FirstOrDefault();
            if (exif is not null && exif.TryGetDateTime(ExifDirectoryBase.TagDateTimeOriginal, out var original))
            {
                var offset = exif.GetDescription(ExifDirectoryBase.TagTimeZoneOriginal);
                return new MediaMetadata(DateTime.SpecifyKind(original, DateTimeKind.Unspecified), !string.IsNullOrWhiteSpace(offset), latitude, longitude);
            }

            // Video: ora di creazione in UTC; senza la posizione non si sa il fuso e la data si lascia a Immich.
            var movie = directories.OfType<QuickTimeMovieHeaderDirectory>().FirstOrDefault();
            if (latitude is null)
                latitude = QuickTimeLocation(directories, out longitude);
            if (movie is not null && movie.TryGetDateTime(QuickTimeMovieHeaderDirectory.TagCreated, out var created)
                && created.Year > 1970 && latitude is not null && longitude is not null)
            {
                var zone = TimeZoneInfo.FindSystemTimeZoneById(GeoTimeZone.TimeZoneLookup.GetTimeZone(latitude.Value, longitude.Value).Result);
                var local = TimeZoneInfo.ConvertTimeFromUtc(DateTime.SpecifyKind(created, DateTimeKind.Utc), zone);
                return new MediaMetadata(DateTime.SpecifyKind(local, DateTimeKind.Unspecified), true, latitude, longitude);
            }
            return new MediaMetadata(null, false, latitude, longitude);
        }
        catch (Exception e) when (e is not OutOfMemoryException)
        {
            // Il lettore non promette quali errori lancia su un file rovinato (IndexOutOfRange, Overflow, formati...): la
            // foto si carica lo stesso, senza data né posizione.
            logger.LogInformation("Metadati non leggibili da {FileName}: {Error}", fileName, e.Message);
            return MediaMetadata.None;
        }
        finally
        {
            content.Position = start;
        }
    }

    /// <summary>Posizione nei metadati QuickTime ("©xyz", es. "+45.0692+007.6930/").</summary>
    private static double? QuickTimeLocation(IReadOnlyList<MetadataExtractor.Directory> directories, out double? longitude)
    {
        longitude = null;
        var text = directories.OfType<QuickTimeMetadataHeaderDirectory>()
            .Select(d => d.GetDescription(QuickTimeMetadataHeaderDirectory.TagGpsLocation))
            .FirstOrDefault(t => !string.IsNullOrEmpty(t));
        if (text is null)
            return null;
        var match = System.Text.RegularExpressions.Regex.Match(text, @"^([+-]\d+(?:\.\d+)?)([+-]\d+(?:\.\d+)?)");
        if (!match.Success)
            return null;
        longitude = double.Parse(match.Groups[2].Value, CultureInfo.InvariantCulture);
        return double.Parse(match.Groups[1].Value, CultureInfo.InvariantCulture);
    }
}
