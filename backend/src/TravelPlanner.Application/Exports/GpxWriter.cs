using System.Globalization;
using System.Text;
using System.Xml;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Routing;
using TravelPlanner.Application.Trips;

namespace TravelPlanner.Application.Exports;

/// <summary>
/// Tracce GPX 1.1: un punto per tappa e pernottamento, una traccia per giornata con un segmento per tratta.
/// Si apre in app di navigazione ed escursionismo (OsmAnd, Organic Maps, Komoot...).
/// </summary>
public static class GpxWriter
{
    private const string Ns = "http://www.topografix.com/GPX/1/1";

    public static byte[] Write(TripDto trip, ExportTexts texts, DateTimeOffset now)
    {
        using var stream = new MemoryStream();
        using (var xml = XmlWriter.Create(stream, new XmlWriterSettings { Indent = true, Encoding = new UTF8Encoding(false) }))
        {
            xml.WriteStartDocument();
            xml.WriteStartElement("gpx", Ns);
            xml.WriteAttributeString("version", "1.1");
            xml.WriteAttributeString("creator", "Travel Planner");

            xml.WriteStartElement("metadata", Ns);
            xml.WriteElementString("name", Ns, Text.Printable(trip.Name));
            if (!string.IsNullOrWhiteSpace(trip.Description))
                xml.WriteElementString("desc", Ns, Text.Printable(trip.Description));
            xml.WriteElementString("time", Ns, Time(now));
            xml.WriteEndElement();

            foreach (var day in trip.Days)
                foreach (var stop in day.Stops)
                    Waypoint(xml, stop.Latitude, stop.Longitude, stop.Name, Time(IcsWriter.Local(day.Date, stop.ArrivalMinute, IcsWriter.StopZone(trip, day, stop))),
                        stop.Notes, $"{texts.ShortDate(day.Date)} {ExportTexts.Clock(stop.ArrivalMinute)}");
            foreach (var lodging in trip.Lodgings)
                Waypoint(xml, lodging.Latitude, lodging.Longitude, lodging.Name, null, lodging.Notes, texts.Stay);

            var number = 0;
            foreach (var day in trip.Days)
            {
                number++;
                // Una giornata senza tappe ha al più la tratta tra partenza e arrivo, spesso lo stesso alloggio.
                if (day.Stops.Count == 0)
                    continue;
                var legs = day.Stops.Select(s => s.Leg).Append(day.End?.Leg).OfType<LegDto>().Select(Path).Where(p => p.Count > 1).ToList();
                if (legs.Count == 0)
                    continue;
                xml.WriteStartElement("trk", Ns);
                xml.WriteElementString("name", Ns, Text.Printable($"{texts.Day} {number} · {texts.ShortDate(day.Date)}" + (string.IsNullOrWhiteSpace(day.Title) ? "" : $" · {day.Title}")));
                foreach (var path in legs)
                {
                    xml.WriteStartElement("trkseg", Ns);
                    foreach (var point in path)
                    {
                        xml.WriteStartElement("trkpt", Ns);
                        WriteCoordinates(xml, point[0], point[1]);
                        xml.WriteEndElement();
                    }
                    xml.WriteEndElement();
                }
                xml.WriteEndElement();
            }

            xml.WriteEndElement();
            xml.WriteEndDocument();
        }
        return stream.ToArray();
    }

    /// <summary>Punti [lat, lon] della tratta; per i mezzi pubblici, se manca il percorso intero, quelli dei singoli tratti.</summary>
    private static List<double[]> Path(LegDto leg) =>
        leg.Path.Length > 1 ? [.. leg.Path] : [.. (leg.Steps ?? []).SelectMany(s => s.Path)];

    private static void Waypoint(XmlWriter xml, double lat, double lon, string name, string? time, string? notes, string? comment)
    {
        xml.WriteStartElement("wpt", Ns);
        WriteCoordinates(xml, lat, lon);
        if (time is not null)
            xml.WriteElementString("time", Ns, time);
        xml.WriteElementString("name", Ns, Text.Printable(name));
        if (comment is not null)
            xml.WriteElementString("cmt", Ns, Text.Printable(comment));
        if (!string.IsNullOrWhiteSpace(notes))
            xml.WriteElementString("desc", Ns, Text.Printable(notes.Trim()));
        xml.WriteEndElement();
    }

    private static void WriteCoordinates(XmlWriter xml, double lat, double lon)
    {
        xml.WriteAttributeString("lat", lat.ToString("0.######", CultureInfo.InvariantCulture));
        xml.WriteAttributeString("lon", lon.ToString("0.######", CultureInfo.InvariantCulture));
    }

    private static string Time(DateTimeOffset time) => time.UtcDateTime.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", CultureInfo.InvariantCulture);
}
