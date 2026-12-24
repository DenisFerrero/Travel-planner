using System.Globalization;
using System.IO.Compression;
using System.Net;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Xml;
using System.Xml.Linq;
using TravelPlanner.Application.Common;
using TravelPlanner.Domain.Places;

namespace TravelPlanner.Application.Places;

/// <summary>Luogo letto da un file, non ancora salvato. Senza coordinate se il file non le ha.</summary>
public record ImportedPlace(
    string Name,
    double? Latitude,
    double? Longitude,
    string? Address = null,
    string? Notes = null,
    string? Group = null,
    PlaceCategory Category = PlaceCategory.Other);

/// <summary>Contenuto di un file di luoghi: formato riconosciuto, nome dell'elenco (se il file lo dice) e luoghi.</summary>
public record ImportedFile(string Format, string? ListName, List<ImportedPlace> Places, int Skipped);

/// <summary>File non leggibile: il messaggio (in italiano) va all'utente.</summary>
public class PlaceImportException(string message) : Exception(message);

/// <summary>
/// Legge i luoghi esportati da altre app: Google Takeout ("Luoghi salvati" in GeoJSON, "Elenchi salvati" in CSV),
/// KML/KMZ (Google My Maps, Organic Maps) e GPX (waypoint, es. i preferiti di OsmAnd). Solo lettura del contenuto:
/// le ricerche per i luoghi senza posizione e i duplicati li gestisce <see cref="PlaceImportService"/>.
/// </summary>
public static partial class PlaceFileReader
{
    public const long MaxFileBytes = 10 * 1024 * 1024;

    /// <summary>Limite del KML dentro un KMZ, per non decomprimere file enormi.</summary>
    private const long MaxKmlBytes = 30 * 1024 * 1024;

    public const int MaxPlaces = 2000;

    /// <summary>
    /// Elementi e livelli di un KML o GPX: molto oltre un'esportazione vera, ma abbastanza pochi perché un file piccolo
    /// (compresso o molto annidato) non occupi il server per tutti. Si contano prima di costruire l'albero in memoria.
    /// </summary>
    public const int MaxElements = 200_000;

    private const int MaxDepth = 40;

    /// <summary>Righe di un CSV (vuote escluse) e colonne che si tengono.</summary>
    private const int MaxRows = 20_000;

    private const int MaxColumns = 50;

    /// <summary>Le note salvate hanno al massimo 4000 caratteri: di una descrizione HTML basta l'inizio.</summary>
    private const int MaxHtml = 20_000;

    public static ImportedFile Read(byte[] content, string fileName) => Read(new MemoryStream(content, writable: false), fileName);

    /// <summary>
    /// Legge dallo stream (deve poter tornare all'inizio, come quello di un file caricato), senza copiarlo prima in
    /// memoria: un KMZ si apre direttamente come archivio.
    /// </summary>
    public static ImportedFile Read(Stream content, string fileName, CancellationToken ct = default)
    {
        var origin = content.Position;
        var head = new byte[2];
        var read = content.ReadAtLeast(head, 2, throwOnEndOfStream: false);
        content.Position = origin;
        if (read == 0)
            throw new PlaceImportException("Il file non contiene luoghi.");
        var extension = Path.GetExtension(fileName).ToLowerInvariant();

        ImportedFile file;
        try
        {
            if (read == 2 && head[0] == (byte)'P' && head[1] == (byte)'K')
                file = ReadKmz(content, ct);
            else
            {
                var text = Decode(content);
                var start = text.TrimStart();
                file = start switch
                {
                    _ when start.StartsWith('{') || start.StartsWith('[') => ReadGoogleJson(text, ct),
                    _ when start.StartsWith('<') => ReadXml(text, "kml", ct),
                    _ when extension == ".csv" || LooksLikeGoogleCsv(start) => ReadGoogleCsv(text),
                    _ => throw new PlaceImportException(UnknownFormat),
                };
            }
        }
        // InvalidOperationException: un JSON valido con valori di un altro tipo (o testi non decodificabili).
        catch (Exception e) when (e is JsonException or XmlException or InvalidDataException or FormatException or InvalidOperationException)
        {
            throw new PlaceImportException("Il file è danneggiato o non è nel formato atteso.");
        }

        if (file.Places.Count == 0)
            throw new PlaceImportException("Il file non contiene luoghi.");
        return file;
    }

    /// <summary>Elenco dei luoghi che si ferma appena sono troppi, invece di leggere tutto il file.</summary>
    private static void Add(List<ImportedPlace> places, ImportedPlace place)
    {
        if (places.Count >= MaxPlaces)
            throw new PlaceImportException($"Il file contiene troppi luoghi (massimo {MaxPlaces}).");
        places.Add(place);
    }

    private const string UnknownFormat = "Formato non riconosciuto: usa un file di Google Takeout (JSON o CSV), KML, KMZ o GPX.";

    private static string Decode(Stream content)
    {
        using var reader = new StreamReader(content, new UTF8Encoding(false), detectEncodingFromByteOrderMarks: false, leaveOpen: true);
        var text = reader.ReadToEnd();
        return text.Length > 0 && text[0] == '﻿' ? text[1..] : text;
    }

    // ---------------------------------------------------------------- Google Takeout, "Luoghi salvati" (GeoJSON)

    /// <summary>
    /// Due versioni: la vecchia con properties.Title e properties.Location."Geo Coordinates", la nuova con
    /// properties.location (name, address) e geometry.coordinates [lon, lat]. Le coordinate 0,0 vogliono dire
    /// "mancanti": a volte sono nell'indirizzo di Google Maps.
    /// </summary>
    private static ImportedFile ReadGoogleJson(string text, CancellationToken ct)
    {
        using var json = JsonDocument.Parse(text, new JsonDocumentOptions { AllowTrailingCommas = true });
        var root = json.RootElement;
        if (root.ValueKind != JsonValueKind.Object || !root.TryGetProperty("features", out var features) || features.ValueKind != JsonValueKind.Array)
            throw new PlaceImportException(UnknownFormat);

        var places = new List<ImportedPlace>();
        var skipped = 0;
        foreach (var feature in features.EnumerateArray())
        {
            ct.ThrowIfCancellationRequested();
            if (feature.ValueKind != JsonValueKind.Object)
            {
                skipped++;
                continue;
            }
            var properties = feature.TryGetProperty("properties", out var p) && p.ValueKind == JsonValueKind.Object ? p : default;
            var location = Property(properties, "location") ?? Property(properties, "Location");
            var name = String(location, "name") ?? String(location, "Business Name") ?? String(properties, "Title") ?? String(properties, "name");
            var address = String(location, "address") ?? String(location, "Address");
            var url = String(properties, "google_maps_url") ?? String(properties, "Google Maps URL");
            name ??= address;
            if (name is null)
            {
                skipped++;
                continue;
            }

            (double, double)? coordinates = null;
            if (feature.TryGetProperty("geometry", out var geometry) && Property(geometry, "coordinates") is { ValueKind: JsonValueKind.Array } point
                && point.GetArrayLength() >= 2 && point[0].ValueKind == JsonValueKind.Number && point[1].ValueKind == JsonValueKind.Number
                && point[0].TryGetDouble(out var lon) && point[1].TryGetDouble(out var lat))
                coordinates = Valid(lat, lon);
            if (coordinates is null && Property(location, "Geo Coordinates") is { } geo
                && Number(geo, "Latitude") is { } oldLat && Number(geo, "Longitude") is { } oldLon)
                coordinates = Valid(oldLat, oldLon);
            coordinates ??= CoordinatesFromUrl(url);

            var notes = String(properties, "Comment") ?? String(properties, "comment");
            Add(places, new ImportedPlace(name, coordinates?.Item1, coordinates?.Item2, address == name ? null : address, notes));
        }
        return new ImportedFile("google-json", null, places, skipped);
    }

    private static JsonElement? Property(JsonElement element, string name) =>
        element.ValueKind == JsonValueKind.Object && element.TryGetProperty(name, out var value) && value.ValueKind != JsonValueKind.Null ? value : null;

    private static JsonElement? Property(JsonElement? element, string name) => element is { } e ? Property(e, name) : null;

    private static string? String(JsonElement? element, string name) =>
        Property(element, name) is { ValueKind: JsonValueKind.String } value ? Clean(value.GetString()) : null;

    private static string? String(JsonElement element, string name) => String((JsonElement?)element, name);

    private static double? Number(JsonElement element, string name) => Property(element, name) switch
    {
        { ValueKind: JsonValueKind.Number } n => n.GetDouble(),
        { ValueKind: JsonValueKind.String } s when double.TryParse(s.GetString(), NumberStyles.Float, CultureInfo.InvariantCulture, out var d) => d,
        _ => null,
    };

    // ---------------------------------------------------------------- Google Takeout, "Elenchi salvati" (CSV)

    private static bool LooksLikeGoogleCsv(string text) =>
        text.StartsWith("Title,", StringComparison.OrdinalIgnoreCase) || text.StartsWith("Titolo,", StringComparison.OrdinalIgnoreCase);

    /// <summary>
    /// Colonne Title, Note, URL e, nelle versioni recenti, Tags e Comment (anche con i nomi tradotti). Le coordinate
    /// ci sono solo quando l'indirizzo di Google Maps le contiene; altrimenti si cercherà il nome.
    /// </summary>
    private static ImportedFile ReadGoogleCsv(string text)
    {
        var rows = Csv(text);
        if (rows.Count == 0)
            throw new PlaceImportException("Il file non contiene luoghi.");
        var header = rows[0].Select(h => h.Trim().ToLowerInvariant()).ToList();
        int Column(params string[] names) => header.FindIndex(h => names.Contains(h));
        var title = Column("title", "titolo", "título", "titre");
        var note = Column("note", "nota", "notes");
        var url = Column("url");
        var comment = Column("comment", "commento", "comentario");
        if (title < 0)
            throw new PlaceImportException(UnknownFormat);

        string? Cell(List<string> row, int index) => index >= 0 && index < row.Count ? Clean(row[index]) : null;
        var places = new List<ImportedPlace>();
        var skipped = 0;
        foreach (var row in rows.Skip(1))
        {
            if (row.All(string.IsNullOrWhiteSpace))
                continue;
            if (Cell(row, title) is not { } name)
            {
                skipped++;
                continue;
            }
            var coordinates = CoordinatesFromUrl(Cell(row, url));
            var notes = string.Join("\n", new[] { Cell(row, note), Cell(row, comment) }.OfType<string>());
            Add(places, new ImportedPlace(name, coordinates?.Item1, coordinates?.Item2, Notes: notes.Length == 0 ? null : notes));
        }
        return new ImportedFile("google-csv", null, places, skipped);
    }

    /// <summary>CSV secondo RFC 4180: virgolette, virgolette raddoppiate e a capo dentro i campi.</summary>
    private static List<List<string>> Csv(string text)
    {
        var rows = new List<List<string>>();
        var row = new List<string>();
        var field = new StringBuilder();
        var quoted = false;
        void EndField()
        {
            if (row.Count < MaxColumns)
                row.Add(field.ToString());
            field.Clear();
        }
        void EndRow()
        {
            EndField();
            if (row.All(string.IsNullOrWhiteSpace))
            {
                row.Clear();
                return;
            }
            if (rows.Count >= MaxRows)
                throw new PlaceImportException($"Il file contiene troppi luoghi (massimo {MaxPlaces}).");
            rows.Add(row);
            row = [];
        }
        for (var i = 0; i < text.Length; i++)
        {
            var c = text[i];
            if (quoted)
            {
                if (c == '"' && i + 1 < text.Length && text[i + 1] == '"')
                {
                    field.Append('"');
                    i++;
                }
                else if (c == '"')
                    quoted = false;
                else
                    field.Append(c);
                continue;
            }
            switch (c)
            {
                case '"':
                    quoted = true;
                    break;
                case ',':
                    EndField();
                    break;
                case '\r':
                    break;
                case '\n':
                    EndRow();
                    break;
                default:
                    field.Append(c);
                    break;
            }
        }
        if (field.Length > 0 || row.Count > 0)
            EndRow();
        return rows;
    }

    /// <summary>
    /// Coordinate da un indirizzo di Google Maps: "!3dLAT!4dLON" (il luogo), "?q=LAT,LON", "/search/LAT,LON" o
    /// "/@LAT,LON" (il centro della mappa, quindi solo se manca il resto).
    /// </summary>
    public static (double Latitude, double Longitude)? CoordinatesFromUrl(string? url)
    {
        if (string.IsNullOrWhiteSpace(url) || url.Length > 8000)
            return null;
        var decoded = WebUtility.UrlDecode(url);
        foreach (var pattern in new[] { PlaceData(), QueryCoordinates(), SearchCoordinates(), MapCenter() })
        {
            var match = pattern.Match(decoded);
            if (match.Success
                && double.TryParse(match.Groups["lat"].Value, NumberStyles.Float, CultureInfo.InvariantCulture, out var lat)
                && double.TryParse(match.Groups["lon"].Value, NumberStyles.Float, CultureInfo.InvariantCulture, out var lon)
                && Valid(lat, lon) is { } valid)
                return valid;
        }
        return null;
    }

    [GeneratedRegex(@"!3d(?<lat>-?\d+(?:\.\d+)?)!4d(?<lon>-?\d+(?:\.\d+)?)")]
    private static partial Regex PlaceData();

    [GeneratedRegex(@"[?&](?:q|query|ll|destination)=(?<lat>-?\d+(?:\.\d+)?)\s*,\s*\+?(?<lon>-?\d+(?:\.\d+)?)")]
    private static partial Regex QueryCoordinates();

    [GeneratedRegex(@"/search/(?<lat>-?\d+(?:\.\d+)?)\s*,\s*\+?(?<lon>-?\d+(?:\.\d+)?)")]
    private static partial Regex SearchCoordinates();

    [GeneratedRegex(@"/@(?<lat>-?\d+\.\d+),(?<lon>-?\d+\.\d+)")]
    private static partial Regex MapCenter();

    // ---------------------------------------------------------------- KML, KMZ e GPX

    private static ImportedFile ReadKmz(Stream content, CancellationToken ct)
    {
        using var zip = new ZipArchive(content, ZipArchiveMode.Read, leaveOpen: true);
        // Il KML principale è "doc.kml" o il primo .kml dell'archivio.
        var entry = zip.Entries.FirstOrDefault(e => e.FullName.Equals("doc.kml", StringComparison.OrdinalIgnoreCase))
            ?? zip.Entries.FirstOrDefault(e => e.FullName.EndsWith(".kml", StringComparison.OrdinalIgnoreCase))
            ?? throw new PlaceImportException("Il file KMZ non contiene un file KML.");
        if (entry.Length > MaxKmlBytes)
            throw new PlaceImportException("Il file è troppo grande (massimo 10 MB).");
        using var stream = entry.Open();
        // La dimensione scritta nell'archivio può non essere quella vera: si conta quello che si legge.
        using var reader = new StreamReader(stream, Encoding.UTF8);
        var text = new StringBuilder();
        var buffer = new char[81920];
        int read;
        while ((read = reader.Read(buffer, 0, buffer.Length)) > 0)
        {
            ct.ThrowIfCancellationRequested();
            if (text.Length + read > MaxKmlBytes)
                throw new PlaceImportException("Il file è troppo grande (massimo 10 MB).");
            text.Append(buffer, 0, read);
        }
        return ReadXml(text.ToString(), "kmz", ct);
    }

    /// <summary>XML senza DTD né entità esterne.</summary>
    private static ImportedFile ReadXml(string text, string kmlFormat, CancellationToken ct)
    {
        var settings = new XmlReaderSettings { DtdProcessing = DtdProcessing.Prohibit, XmlResolver = null };
        using (var counter = XmlReader.Create(new StringReader(text), settings))
        {
            var elements = 0;
            while (counter.Read())
            {
                if (counter.NodeType != XmlNodeType.Element)
                    continue;
                elements += 1 + counter.AttributeCount;
                if (elements > MaxElements || counter.Depth > MaxDepth)
                    throw new PlaceImportException("Il file è troppo complesso: esporta solo i luoghi, senza tracce, o dividilo in più file.");
                if (elements % 1024 == 0)
                    ct.ThrowIfCancellationRequested();
            }
        }
        using var reader = XmlReader.Create(new StringReader(text), settings);
        var root = XDocument.Load(reader).Root ?? throw new PlaceImportException(UnknownFormat);
        return root.Name.LocalName switch
        {
            "kml" => ReadKml(root, kmlFormat, ct),
            "gpx" => ReadGpx(root, ct),
            _ => throw new PlaceImportException(UnknownFormat),
        };
    }

    private static XElement? Child(XElement? element, string name) => element?.Elements().FirstOrDefault(e => e.Name.LocalName == name);

    private static string? Value(XElement? element, string name) => Clean(Child(element, name)?.Value);

    /// <summary>Placemark con un punto: nome, descrizione (anche HTML), indirizzo; la cartella fa da gruppo.</summary>
    private static ImportedFile ReadKml(XElement root, string format, CancellationToken ct)
    {
        var document = Child(root, "Document");
        var listName = Value(document, "name");
        var places = new List<ImportedPlace>();
        var skipped = 0;
        // Il nome si cerca una volta per cartella, non a ogni luogo che contiene.
        var folders = new Dictionary<XElement, string?>();
        foreach (var placemark in root.Descendants().Where(e => e.Name.LocalName == "Placemark"))
        {
            ct.ThrowIfCancellationRequested();
            var name = Value(placemark, "name");
            var address = Value(placemark, "address");
            var point = placemark.Descendants().FirstOrDefault(e => e.Name.LocalName == "Point");
            if (name is null && address is null)
            {
                skipped++;
                continue;
            }
            // Linee e aree non sono luoghi.
            if (point is null && placemark.Descendants().Any(e => e.Name.LocalName is "LineString" or "Polygon" or "LinearRing" or "Track"))
            {
                skipped++;
                continue;
            }

            (double, double)? coordinates = null;
            if (Value(point, "coordinates") is { } text)
            {
                var parts = text.Split([',', ' ', '\n', '\t'], StringSplitOptions.RemoveEmptyEntries);
                if (parts.Length >= 2
                    && double.TryParse(parts[0], NumberStyles.Float, CultureInfo.InvariantCulture, out var lon)
                    && double.TryParse(parts[1], NumberStyles.Float, CultureInfo.InvariantCulture, out var lat))
                    coordinates = Valid(lat, lon);
            }
            var folder = placemark.Ancestors().FirstOrDefault(e => e.Name.LocalName == "Folder");
            string? group = null;
            if (folder is not null && !folders.TryGetValue(folder, out group))
                folders[folder] = group = Value(folder, "name");
            Add(places, new ImportedPlace(name ?? address!, coordinates?.Item1, coordinates?.Item2, name is null ? null : address,
                PlainText(Value(placemark, "description")), group, CategoryFrom(group)));
        }
        return new ImportedFile(format, listName, places, skipped);
    }

    /// <summary>Waypoint: nome, descrizione e commento; il tipo (la categoria dei preferiti di OsmAnd) fa da gruppo.</summary>
    private static ImportedFile ReadGpx(XElement root, CancellationToken ct)
    {
        var listName = Value(Child(root, "metadata"), "name");
        var places = new List<ImportedPlace>();
        var skipped = 0;
        foreach (var waypoint in root.Elements().Where(e => e.Name.LocalName == "wpt"))
        {
            ct.ThrowIfCancellationRequested();
            var name = Value(waypoint, "name");
            if (name is null
                || !double.TryParse(waypoint.Attribute("lat")?.Value, NumberStyles.Float, CultureInfo.InvariantCulture, out var lat)
                || !double.TryParse(waypoint.Attribute("lon")?.Value, NumberStyles.Float, CultureInfo.InvariantCulture, out var lon))
            {
                skipped++;
                continue;
            }
            var coordinates = Valid(lat, lon);
            var type = Value(waypoint, "type");
            var address = Clean(waypoint.Descendants().FirstOrDefault(e => e.Name.LocalName == "address")?.Value);
            var notes = string.Join("\n", new[] { PlainText(Value(waypoint, "desc")), PlainText(Value(waypoint, "cmt")) }.OfType<string>().Distinct());
            Add(places, new ImportedPlace(name, coordinates?.Item1, coordinates?.Item2, address, notes.Length == 0 ? null : notes, type, CategoryFrom(type)));
        }
        return new ImportedFile("gpx", listName, places, skipped);
    }

    // ---------------------------------------------------------------- utilità

    private static (double, double)? Valid(double lat, double lon) =>
        lat is >= -90 and <= 90 && lon is >= -180 and <= 180 && !(lat == 0 && lon == 0) ? (lat, lon) : null;

    private static string? Clean(string? value) => Text.Clean(value);

    /// <summary>Descrizioni di Google My Maps e Organic Maps: a volte HTML, qui solo testo.</summary>
    private static string? PlainText(string? html)
    {
        if (html is null)
            return null;
        var text = LineBreak.Replace(Text.Truncate(html, MaxHtml), "\n");
        text = Tag.Replace(text, "");
        text = WebUtility.HtmlDecode(text);
        return Clean(string.Join("\n", text.Split('\n').Select(l => l.Trim())));
    }

    // NonBacktracking: tempo proporzionale al testo qualunque cosa ci sia scritta (con "<br" e molti spazi le altre
    // espressioni impiegano il quadrato).
    private static readonly Regex LineBreak = new(@"<\s*(?:br|/p|/div|/li)\s*/?\s*>", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant | RegexOptions.NonBacktracking);

    private static readonly Regex Tag = new("<[^>]+>", RegexOptions.NonBacktracking);

    private static readonly (PlaceCategory Category, string[] Words)[] CategoryWords =
    [
        (PlaceCategory.Restaurant, ["restaurant", "restaurants", "ristorante", "ristoranti", "trattoria", "osteria", "pizzeria", "restaurante", "restaurantes", "food", "cibo", "mangiare", "comida"]),
        (PlaceCategory.Cafe, ["cafe", "café", "cafes", "cafés", "caffè", "caffe", "coffee", "cafetería", "colazione", "breakfast"]),
        (PlaceCategory.Bar, ["bar", "bars", "bares", "pub", "pubs", "drinks", "aperitivo"]),
        (PlaceCategory.Museum, ["museum", "museums", "museo", "musei", "museos", "gallery", "galleria"]),
        (PlaceCategory.Accommodation, ["hotel", "hotels", "albergo", "alberghi", "hostel", "ostello", "alojamiento", "accommodation", "lodging", "b&b"]),
        (PlaceCategory.Park, ["park", "parks", "parco", "parchi", "parque", "parques", "garden", "giardino", "giardini", "jardín"]),
        (PlaceCategory.Viewpoint, ["viewpoint", "viewpoints", "belvedere", "panorama", "mirador", "miradores"]),
        (PlaceCategory.Shop, ["shop", "shops", "shopping", "negozio", "negozi", "tienda", "tiendas", "market", "mercato", "mercado"]),
        (PlaceCategory.Transport, ["station", "stazione", "estación", "airport", "aeroporto", "aeropuerto", "transport", "trasporti", "transporte", "parking", "parcheggio"]),
        (PlaceCategory.Sight, ["sight", "sights", "monument", "monumento", "monumenti", "church", "chiesa", "chiese", "iglesia", "attraction", "attrazioni", "da vedere"]),
    ];

    /// <summary>Categoria dal nome della cartella o dal tipo del waypoint (es. "Ristoranti" → ristorante).</summary>
    public static PlaceCategory CategoryFrom(string? group)
    {
        if (string.IsNullOrWhiteSpace(group))
            return PlaceCategory.Other;
        var words = Words().Matches(group.ToLowerInvariant()).Select(m => m.Value).ToList();
        foreach (var (category, candidates) in CategoryWords)
            if (candidates.Any(c => c.Contains(' ') || c.Contains('&') ? group.Contains(c, StringComparison.OrdinalIgnoreCase) : words.Contains(c)))
                return category;
        return PlaceCategory.Other;
    }

    [GeneratedRegex(@"[\p{L}\p{N}]+")]
    private static partial Regex Words();
}
