using System.IO.Compression;
using System.Text;
using TravelPlanner.Application.Places;
using TravelPlanner.Domain.Places;

namespace TravelPlanner.Tests.Places;

/// <summary>Lettura dei file di luoghi. I contenuti sono inventati, con la forma dei file veri.</summary>
public class PlaceFileReaderTests
{
    private static ImportedFile Read(string content, string fileName) => PlaceFileReader.Read(Encoding.UTF8.GetBytes(content), fileName);

    [Fact]
    public void GoogleSavedPlaces_NewFormat()
    {
        const string json = """
            {
              "type": "FeatureCollection",
              "features": [
                {
                  "geometry": { "coordinates": [12.4922, 41.8902], "type": "Point" },
                  "properties": {
                    "date": "2026-05-01T10:00:00Z",
                    "google_maps_url": "http://maps.google.com/?cid=123",
                    "location": { "address": "Piazza del Colosseo, 00184 Roma RM, Italia", "country_code": "IT", "name": "Colosseo" }
                  },
                  "type": "Feature"
                },
                {
                  "geometry": { "coordinates": [0, 0], "type": "Point" },
                  "properties": { "google_maps_url": "http://maps.google.com/?q=45.0690,7.6933", "location": { "name": "Mole Antonelliana" }, "Comment": "Salire in ascensore" },
                  "type": "Feature"
                },
                {
                  "geometry": { "coordinates": [0, 0], "type": "Point" },
                  "properties": { "google_maps_url": "http://maps.google.com/?cid=456", "location": { "address": "Via Roma 1, Torino" } },
                  "type": "Feature"
                },
                { "geometry": { "coordinates": [1, 2], "type": "Point" }, "properties": {}, "type": "Feature" }
              ]
            }
            """;
        var file = Read(json, "Saved Places.json");

        Assert.Equal("google-json", file.Format);
        Assert.Equal(1, file.Skipped);
        Assert.Equal(3, file.Places.Count);
        Assert.Equal(new ImportedPlace("Colosseo", 41.8902, 12.4922, "Piazza del Colosseo, 00184 Roma RM, Italia"), file.Places[0]);
        Assert.Equal(new ImportedPlace("Mole Antonelliana", 45.0690, 7.6933, Notes: "Salire in ascensore"), file.Places[1]);
        // Senza nome e senza coordinate: il nome è l'indirizzo, la posizione si cercherà.
        Assert.Equal(new ImportedPlace("Via Roma 1, Torino", null, null), file.Places[2]);
    }

    [Fact]
    public void GoogleSavedPlaces_OldFormat()
    {
        const string json = """
            {"type":"FeatureCollection","features":[{"type":"Feature","geometry":{"type":"Point","coordinates":[0,0]},
              "properties":{"Google Maps URL":"http://maps.google.com/?cid=1","Title":"Trattoria Inventata",
                "Location":{"Address":"Via Finta 3, Roma","Business Name":"Trattoria Inventata","Geo Coordinates":{"Latitude":"41.8885","Longitude":"12.4768"}}}}]}
            """;
        var place = Assert.Single(Read(json, "Luoghi salvati.json").Places);
        Assert.Equal(new ImportedPlace("Trattoria Inventata", 41.8885, 12.4768, "Via Finta 3, Roma"), place);
    }

    [Fact]
    public void GoogleSavedList_Csv()
    {
        // Come gli "Elenchi salvati": intestazione, riga vuota, note tra virgolette anche su più righe.
        const string csv = "Title,Note,URL,Tags,Comment\r\n" +
                           "\r\n" +
                           "Museo Egizio,\"Prenotare, \"\"sempre\"\"\nanche il sabato\",https://www.google.com/maps/place/Museo+Egizio/data=!4m2!3m1!1s0x0:0x1!3d45.0684!4d7.6844,,Bello\r\n" +
                           "Piazza Inventata,,\"https://www.google.com/maps/search/45.0703,+7.6869\",,\r\n" +
                           "Caffè Finto,,\"https://www.google.com/maps/place/Caff%C3%A8+Finto/@45.07,7.68,17z\",,\r\n" +
                           "Bar Senza Posizione,,https://www.google.com/maps/place/Bar/data=!4m2!3m1!1s0x0:0x2,,\r\n" +
                           ",solo una nota,,,\r\n";
        var file = Read(csv, "Torino.csv");

        Assert.Equal("google-csv", file.Format);
        Assert.Null(file.ListName);
        Assert.Equal(1, file.Skipped);
        Assert.Equal(["Museo Egizio", "Piazza Inventata", "Caffè Finto", "Bar Senza Posizione"], file.Places.Select(p => p.Name));
        Assert.Equal((45.0684, 7.6844), (file.Places[0].Latitude, file.Places[0].Longitude));
        Assert.Equal("Prenotare, \"sempre\"\nanche il sabato\nBello", file.Places[0].Notes);
        Assert.Equal((45.0703, 7.6869), (file.Places[1].Latitude, file.Places[1].Longitude));
        Assert.Equal((45.07, 7.68), (file.Places[2].Latitude, file.Places[2].Longitude));
        Assert.Null(file.Places[3].Latitude);
    }

    [Theory]
    [InlineData("https://www.google.com/maps/place/X/@45.1,7.1,15z/data=!3m1!4b1!4m6!3m5!1s0x0:0x1!8m2!3d45.0684!4d7.6844", 45.0684, 7.6844)]
    [InlineData("https://maps.google.com/?q=41.89,12.49", 41.89, 12.49)]
    [InlineData("https://www.google.com/maps/search/?api=1&query=41.89%2C12.49", 41.89, 12.49)]
    [InlineData("https://www.google.com/maps/search/-33.86,+151.21", -33.86, 151.21)]
    public void CoordinatesFromUrl(string url, double lat, double lon) =>
        Assert.Equal((lat, lon), PlaceFileReader.CoordinatesFromUrl(url));

    [Theory]
    [InlineData("https://maps.google.com/?cid=123")]
    [InlineData("https://maps.google.com/?q=0,0")]
    [InlineData("https://maps.google.com/?q=95,12")]
    [InlineData(null)]
    public void CoordinatesFromUrl_Missing(string? url) => Assert.Null(PlaceFileReader.CoordinatesFromUrl(url));

    private const string Kml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <kml xmlns="http://www.opengis.net/kml/2.2">
          <Document>
            <name>Lisbona con gli amici</name>
            <Folder>
              <name>Ristoranti</name>
              <Placemark>
                <name>Tasca Inventata</name>
                <description><![CDATA[Baccalà<br>prenotare <b>prima</b> &amp; presto]]></description>
                <Point><coordinates>-9.1427,38.7110,0</coordinates></Point>
              </Placemark>
            </Folder>
            <Folder>
              <name>Da vedere</name>
              <Placemark><name>Torre di Belém</name><Point><coordinates>-9.2160,38.6916</coordinates></Point></Placemark>
              <Placemark><name>Percorso lungo il fiume</name><LineString><coordinates>-9.2,38.69 -9.1,38.70</coordinates></LineString></Placemark>
            </Folder>
            <Placemark><name>Mercato senza punto</name><address>Avenida 24 de Julho, Lisboa</address></Placemark>
          </Document>
        </kml>
        """;

    [Fact]
    public void Kml_FoldersAreGroups()
    {
        var file = Read(Kml, "lisbona.kml");

        Assert.Equal("kml", file.Format);
        Assert.Equal("Lisbona con gli amici", file.ListName);
        Assert.Equal(1, file.Skipped);
        Assert.Equal(new ImportedPlace("Tasca Inventata", 38.7110, -9.1427, null, "Baccalà\nprenotare prima & presto", "Ristoranti", PlaceCategory.Restaurant), file.Places[0]);
        Assert.Equal(new ImportedPlace("Torre di Belém", 38.6916, -9.2160, Group: "Da vedere", Category: PlaceCategory.Sight), file.Places[1]);
        Assert.Equal(new ImportedPlace("Mercato senza punto", null, null, "Avenida 24 de Julho, Lisboa"), file.Places[2]);
    }

    [Fact]
    public void Kmz_ReadsTheKmlInside()
    {
        using var buffer = new MemoryStream();
        using (var zip = new ZipArchive(buffer, ZipArchiveMode.Create, leaveOpen: true))
        {
            using var writer = new StreamWriter(zip.CreateEntry("doc.kml").Open(), Encoding.UTF8);
            writer.Write(Kml);
        }
        var file = PlaceFileReader.Read(buffer.ToArray(), "lisbona.kmz");
        Assert.Equal("kmz", file.Format);
        Assert.Equal(3, file.Places.Count);
    }

    [Fact]
    public void Gpx_WaypointsWithTypeAsGroup()
    {
        const string gpx = """
            <?xml version="1.0" encoding="UTF-8"?>
            <gpx version="1.1" creator="OsmAnd" xmlns="http://www.topografix.com/GPX/1/1" xmlns:osmand="https://osmand.net">
              <metadata><name>Preferiti</name></metadata>
              <wpt lat="45.0690" lon="7.6933">
                <name>Mole Antonelliana</name>
                <desc>Museo del cinema</desc>
                <type>Musei</type>
                <extensions><osmand:address>Via Montebello 20, Torino</osmand:address></extensions>
              </wpt>
              <wpt lat="45.0703" lon="7.6869"><name>Piazza Castello</name><cmt>Ritrovo</cmt></wpt>
              <wpt lat="45.1" lon="7.6"></wpt>
              <trk><name>Giro</name></trk>
            </gpx>
            """;
        var file = Read(gpx, "favorites.gpx");

        Assert.Equal("gpx", file.Format);
        Assert.Equal("Preferiti", file.ListName);
        Assert.Equal(1, file.Skipped);
        Assert.Equal(new ImportedPlace("Mole Antonelliana", 45.0690, 7.6933, "Via Montebello 20, Torino", "Museo del cinema", "Musei", PlaceCategory.Museum), file.Places[0]);
        Assert.Equal(new ImportedPlace("Piazza Castello", 45.0703, 7.6869, Notes: "Ritrovo"), file.Places[1]);
    }

    [Theory]
    [InlineData("ciao a tutti", "note.txt", "Formato non riconosciuto")]
    [InlineData("", "vuoto.json", "non contiene luoghi")]
    [InlineData("{\"type\":\"FeatureCollection\",\"features\":[]}", "vuoto.json", "non contiene luoghi")]
    [InlineData("{\"rotto\": ", "rotto.json", "danneggiato")]
    [InlineData("<html><body>no</body></html>", "pagina.kml", "Formato non riconosciuto")]
    public void UnreadableFiles(string content, string fileName, string message) =>
        Assert.Contains(message, Assert.Throws<PlaceImportException>(() => Read(content, fileName)).Message);

    [Fact]
    public void Xml_WithDtd_IsRejected()
    {
        const string xml = """<?xml version="1.0"?><!DOCTYPE kml [<!ENTITY x SYSTEM "file:///etc/passwd">]><kml><Placemark><name>&x;</name></Placemark></kml>""";
        Assert.Contains("danneggiato", Assert.Throws<PlaceImportException>(() => Read(xml, "x.kml")).Message);
    }

    [Theory]
    [InlineData("""{"features":[1]}""", "non contiene luoghi")]
    [InlineData("""{"features":[{"properties":{"name":"\ud800"}}]}""", "danneggiato")]
    public void GeoJson_WithWrongTypes_IsAReadableError(string json, string message) =>
        Assert.Contains(message, Assert.Throws<PlaceImportException>(() => Read(json, "a.json")).Message);

    [Fact]
    public void GeoJson_WithTextCoordinates_KeepsThePlaceWithoutPosition()
    {
        var file = Read("""{"features":[{"properties":{"name":"a"},"geometry":{"coordinates":["7.6","45.0"]}}, 3]}""", "a.json");
        Assert.Equal(new ImportedPlace("a", null, null), Assert.Single(file.Places));
        Assert.Equal(1, file.Skipped);
    }

    [Fact]
    public void Xml_TooDeepOrTooBig_IsRejectedBeforeBuildingIt()
    {
        var deep = "<kml>" + string.Concat(Enumerable.Repeat("<Folder>", 3000)) + string.Concat(Enumerable.Repeat("</Folder>", 3000)) + "</kml>";
        Assert.Contains("troppo complesso", Assert.Throws<PlaceImportException>(() => Read(deep, "a.kml")).Message);
        var many = "<gpx>" + string.Concat(Enumerable.Repeat("<a/>", PlaceFileReader.MaxElements + 1)) + "</gpx>";
        Assert.Contains("troppo complesso", Assert.Throws<PlaceImportException>(() => Read(many, "a.gpx")).Message);
    }

    [Fact]
    public void Kmz_BiggerThanItSays_StopsAtTheLimit()
    {
        using var buffer = new MemoryStream();
        using (var zip = new ZipArchive(buffer, ZipArchiveMode.Create, leaveOpen: true))
        using (var writer = new StreamWriter(zip.CreateEntry("doc.kml").Open()))
        {
            writer.Write("<kml>");
            for (var i = 0; i < 31; i++)
                writer.Write(new string(' ', 1024 * 1024));
            writer.Write("</kml>");
        }
        Assert.Contains("troppo grande", Assert.Throws<PlaceImportException>(() => PlaceFileReader.Read(buffer.ToArray(), "a.kmz")).Message);
    }

    [Fact]
    public void HostileDescription_IsReadInLinearTime()
    {
        // "<br" e poi solo spazi: con un'espressione regolare che torna indietro il tempo cresce con il quadrato.
        var description = string.Concat(Enumerable.Repeat("&lt;br" + new string(' ', 200), 5000));
        var clock = System.Diagnostics.Stopwatch.StartNew();
        var file = Read($"<kml><Placemark><name>A</name><description>{description}</description></Placemark></kml>", "a.kml");
        Assert.Single(file.Places);
        Assert.True(clock.Elapsed < TimeSpan.FromSeconds(3), $"{clock.Elapsed}");
    }

    [Fact]
    public void AbandonedRead_Stops()
    {
        using var gone = new CancellationTokenSource();
        gone.Cancel();
        using var content = new MemoryStream(Encoding.UTF8.GetBytes("<kml><Placemark><name>A</name></Placemark></kml>"));
        Assert.Throws<OperationCanceledException>(() => { PlaceFileReader.Read(content, "a.kml", gone.Token); });
    }

    [Theory]
    [InlineData("ab😀", 3, "ab")]
    [InlineData("ab😀", 4, "ab😀")]
    [InlineData("abc", 2, "ab")]
    public void Truncate_NeverSplitsAnEmoji(string text, int max, string expected) =>
        Assert.Equal(expected, TravelPlanner.Application.Common.Text.Truncate(text, max));

    [Fact]
    public void TooManyPlaces()
    {
        var csv = "Title,Note,URL\n" + string.Concat(Enumerable.Range(0, PlaceFileReader.MaxPlaces + 1).Select(i => $"Luogo {i},,\n"));
        Assert.Contains("troppi luoghi", Assert.Throws<PlaceImportException>(() => Read(csv, "tanti.csv")).Message);
    }

    [Theory]
    [InlineData("Ristoranti", PlaceCategory.Restaurant)]
    [InlineData("Cafés", PlaceCategory.Cafe)]
    [InlineData("Bar e locali", PlaceCategory.Bar)]
    [InlineData("Hotel", PlaceCategory.Accommodation)]
    [InlineData("Miradores", PlaceCategory.Viewpoint)]
    [InlineData("Barcellona", PlaceCategory.Other)]
    [InlineData(null, PlaceCategory.Other)]
    public void CategoryFromGroup(string? group, PlaceCategory expected) => Assert.Equal(expected, PlaceFileReader.CategoryFrom(group));
}
