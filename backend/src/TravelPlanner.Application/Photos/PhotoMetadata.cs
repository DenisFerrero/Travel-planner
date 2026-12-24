using System.Globalization;
using System.Xml.Linq;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Trips;

namespace TravelPlanner.Application.Photos;

/// <summary>Data e posizione dello scatto lette dal file. <see cref="HasOffset"/>: il file indica il fuso dell'ora.</summary>
public record MediaMetadata(DateTime? LocalTakenAt, bool HasOffset, double? Latitude, double? Longitude)
{
    public static readonly MediaMetadata None = new(null, false, null, null);

    public bool HasLocation => Latitude is not null && Longitude is not null;
}

/// <summary>Lettura dei metadati di foto e video (EXIF, QuickTime) prima del caricamento.</summary>
public interface IMediaMetadataReader
{
    /// <summary>Metadati del file; il flusso torna all'inizio. Un file illeggibile dà <see cref="MediaMetadata.None"/>.</summary>
    MediaMetadata Read(Stream content, string fileName);
}

/// <summary>Posizione presa dalla tappa per una foto senza GPS, con il fuso del luogo per l'ora dello scatto.</summary>
public record DerivedLocation(double Latitude, double Longitude, DateTime LocalTakenAt, TimeSpan Offset);

/// <summary>Dati di una foto nel viaggio, da cui nascono descrizione, tag e file XMP.</summary>
public record PhotoContext(
    Guid TripId,
    int TripNumber,
    string TripName,
    Guid? DayId,
    DateOnly? Date,
    Guid? StopId,
    string? StopName,
    Guid? UploadedByUserId,
    string? UploadedByName,
    DerivedLocation? Derived,
    string Language);

/// <summary>Titolo, descrizione e tag che Travel Planner dà a una foto (nel file XMP e in Immich).</summary>
public record PhotoDetails(string Title, string Description, IReadOnlyList<string> Tags);

/// <summary>
/// Metadati supplementari delle foto. In Immich i tag sono gerarchici con "/": tutte le foto stanno sotto
/// <c>Travel Planner/&lt;cartella del viaggio&gt;/&lt;data&gt;/&lt;tappa&gt;</c> e <c>Caricato da/&lt;nome&gt;</c>, nella lingua
/// di chi ha creato il viaggio (così un viaggio ha un solo albero di tag). La data è "aaaa-mm-gg": non dipende dalla
/// lingua né dall'ordine delle giornate.
/// </summary>
public static class PhotoMetadata
{
    public const string RootTag = "Travel Planner";

    /// <summary>Namespace XMP proprio, con gli id del viaggio, della tappa e di chi ha caricato la foto.</summary>
    public static readonly XNamespace TravelPlanner = "urn:travel-planner:photo:1";

    private static readonly XNamespace X = "adobe:ns:meta/";
    private static readonly XNamespace Rdf = "http://www.w3.org/1999/02/22-rdf-syntax-ns#";
    private static readonly XNamespace Dc = "http://purl.org/dc/elements/1.1/";
    private static readonly XNamespace Exif = "http://ns.adobe.com/exif/1.0/";
    private static readonly XNamespace DigiKam = "http://www.digikam.org/ns/1.0/";

    private sealed record Texts(string UploadedBy, string DerivedLocation);

    private static readonly Dictionary<string, Texts> Languages = new()
    {
        ["it"] = new("Caricato da", "Posizione della tappa: la foto non aveva il GPS."),
        ["en"] = new("Uploaded by", "Location of the stop: the photo had no GPS."),
        ["es"] = new("Subido por", "Ubicación de la parada: la foto no tenía GPS."),
    };

    private static Texts For(string language) => Languages.GetValueOrDefault(language) ?? Languages["it"];

    /// <summary>Tag del viaggio (radice di tutti i suoi tag): si elimina quando il viaggio cambia nome.</summary>
    public static string TripTag(string folder) => $"{RootTag}/{folder}";

    /// <summary>Tag "Caricato da/&lt;nome&gt;" della persona in tutte le lingue (per eliminarli con il suo account).</summary>
    public static IReadOnlyList<string> UploaderTags(string name) =>
        TripFolders.TagSegment(name) is { Length: > 0 } person
            ? [.. Languages.Values.Select(t => $"{TripFolders.TagSegment(t.UploadedBy)}/{person}")]
            : [];

    public static PhotoDetails Details(PhotoContext photo)
    {
        var texts = For(photo.Language);
        var culture = CultureInfo.GetCultureInfo(photo.Language);
        var place = TripTag(TripFolders.FolderName(photo.TripNumber, photo.TripName));
        if (photo.Date is { } date)
        {
            place += "/" + date.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);
            if (photo.StopName is { } stop && TripFolders.TagSegment(stop) is { Length: > 0 } segment)
                place += "/" + segment;
        }
        List<string> tags = [place];
        if (photo.UploadedByName is { } name && TripFolders.TagSegment(name) is { Length: > 0 } person)
            tags.Add($"{TripFolders.TagSegment(texts.UploadedBy)}/{person}");

        var description = string.Join(" · ", new[]
        {
            photo.TripName,
            photo.Date?.ToString("d MMMM yyyy", culture),
            photo.StopName,
        }.Where(p => !string.IsNullOrWhiteSpace(p)));
        if (photo.Derived is not null)
            description += "\n" + texts.DerivedLocation;
        return new PhotoDetails(photo.StopName ?? photo.TripName, description, tags);
    }

    /// <summary>
    /// File XMP inviato con la foto: Immich lo legge (titolo, descrizione, tag, posizione ricavata) e lo tiene accanto
    /// al file; quando i tag cambiano li riscrive lui (digiKam:TagsList, quello che legge per primo). Data di scatto e
    /// GPS del file non si toccano: per una foto senza GPS la posizione della tappa va qui, con la stessa ora dello
    /// scatto e il fuso del luogo (senza fuso Immich prenderebbe l'ora per UTC e la sposterebbe).
    /// </summary>
    public static string Xmp(PhotoContext photo, PhotoDetails details)
    {
        var description = new XElement(Rdf + "Description",
            new XAttribute(Rdf + "about", ""),
            new XAttribute(XNamespace.Xmlns + "dc", Dc),
            new XAttribute(XNamespace.Xmlns + "exif", Exif),
            new XAttribute(XNamespace.Xmlns + "digiKam", DigiKam),
            new XAttribute(XNamespace.Xmlns + "travelplanner", TravelPlanner),
            new XElement(Dc + "title", Alt(details.Title)),
            new XElement(Dc + "description", Alt(details.Description)),
            new XElement(DigiKam + "TagsList", new XElement(Rdf + "Seq", details.Tags.Select(t => new XElement(Rdf + "li", Text.Printable(t))))),
            new XElement(TravelPlanner + "TripId", photo.TripId),
            new XElement(TravelPlanner + "TripNumber", photo.TripNumber),
            photo.DayId is { } day ? new XElement(TravelPlanner + "DayId", day) : null,
            photo.StopId is { } stop ? new XElement(TravelPlanner + "StopId", stop) : null,
            photo.UploadedByUserId is { } user ? new XElement(TravelPlanner + "UploadedBy", user) : null,
            photo.UploadedByName is { } name ? new XElement(TravelPlanner + "UploadedByName", Text.Printable(name)) : null,
            new XElement(TravelPlanner + "LocationDerived", photo.Derived is not null ? "True" : "False"));
        if (photo.Derived is { } derived)
        {
            description.Add(
                new XElement(Exif + "GPSLatitude", Coordinate(derived.Latitude, 'N', 'S')),
                new XElement(Exif + "GPSLongitude", Coordinate(derived.Longitude, 'E', 'W')),
                new XElement(Exif + "DateTimeOriginal", new DateTimeOffset(derived.LocalTakenAt, derived.Offset).ToString("yyyy-MM-dd'T'HH:mm:sszzz", CultureInfo.InvariantCulture)));
        }
        var document = new XDocument(
            new XProcessingInstruction("xpacket", "begin=\"﻿\" id=\"W5M0MpCehiHzreSzNTczkc9d\""),
            new XElement(X + "xmpmeta", new XAttribute(XNamespace.Xmlns + "x", X),
                new XElement(Rdf + "RDF", new XAttribute(XNamespace.Xmlns + "rdf", Rdf), description)),
            new XProcessingInstruction("xpacket", "end=\"w\""));
        return document.ToString();
    }

    /// <summary>Metadati di Immich (chiave "travel-planner"): gli stessi id, leggibili dall'API di Immich.</summary>
    public static Dictionary<string, object?> ImmichMetadata(PhotoContext photo) => new()
    {
        ["tripId"] = photo.TripId,
        ["tripNumber"] = photo.TripNumber,
        ["dayId"] = photo.DayId,
        ["stopId"] = photo.StopId,
        ["uploadedBy"] = photo.UploadedByUserId,
        ["locationDerived"] = photo.Derived is not null,
    };

    private static XElement Alt(string text) =>
        new(Rdf + "Alt", new XElement(Rdf + "li", new XAttribute(XNamespace.Xml + "lang", "x-default"), Text.Printable(text)));

    /// <summary>Formato XMP delle coordinate: gradi, minuti con decimali e emisfero ("45,4.152N").</summary>
    public static string Coordinate(double value, char positive, char negative)
    {
        var abs = Math.Abs(value);
        var degrees = Math.Floor(abs);
        var minutes = (abs - degrees) * 60;
        return string.Create(CultureInfo.InvariantCulture, $"{degrees:0},{minutes:0.######}{(value < 0 ? negative : positive)}");
    }
}
