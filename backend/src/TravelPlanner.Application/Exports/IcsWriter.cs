using System.Globalization;
using System.Text;
using TravelPlanner.Application.Trips;

namespace TravelPlanner.Application.Exports;

/// <summary>
/// Calendario iCalendar (RFC 5545): un evento per tappa, dall'arrivo alla partenza, un evento di più giorni per
/// pernottamento e uno per spostamento. Gli orari sono in UTC, così ogni calendario li mostra giusti senza definire il
/// fuso del viaggio; per gli spostamenti valgono i fusi dei luoghi di partenza e di arrivo.
/// </summary>
public static class IcsWriter
{
    public static byte[] Write(TripDto trip, ExportTexts texts, DateTimeOffset now)
    {
        var zone = TripZone(trip.TimeZone);
        var lines = new List<string>
        {
            "BEGIN:VCALENDAR",
            "VERSION:2.0",
            "PRODID:-//Travel Planner//Export//" + texts.Language.ToUpperInvariant(),
            "CALSCALE:GREGORIAN",
            "METHOD:PUBLISH",
            "X-WR-CALNAME:" + Escape(trip.Name),
            "X-WR-TIMEZONE:" + trip.TimeZone,
        };
        var stamp = Utc(now);

        foreach (var day in trip.Days)
        {
            foreach (var stop in day.Stops)
            {
                lines.Add("BEGIN:VEVENT");
                lines.Add($"UID:{stop.Id:N}@travel-planner");
                lines.Add("DTSTAMP:" + stamp);
                lines.Add("DTSTART:" + Utc(Local(day.Date, stop.ArrivalMinute, zone)));
                // Un evento senza durata non si vede in molti calendari: almeno un quarto d'ora.
                lines.Add("DTEND:" + Utc(Local(day.Date, Math.Max(stop.DepartureMinute, stop.ArrivalMinute + 15), zone)));
                lines.Add("SUMMARY:" + Escape(stop.Name));
                lines.Add("LOCATION:" + Escape(stop.Address ?? stop.Name));
                lines.Add(FormattableString.Invariant($"GEO:{stop.Latitude:0.######};{stop.Longitude:0.######}"));
                if (Description(stop, texts) is { Length: > 0 } description)
                    lines.Add("DESCRIPTION:" + Escape(description));
                lines.Add("END:VEVENT");
            }
        }

        foreach (var lodging in trip.Lodgings)
        {
            lines.Add("BEGIN:VEVENT");
            lines.Add($"UID:{lodging.Id:N}@travel-planner");
            lines.Add("DTSTAMP:" + stamp);
            lines.Add("DTSTART;VALUE=DATE:" + lodging.CheckIn.ToString("yyyyMMdd", CultureInfo.InvariantCulture));
            lines.Add("DTEND;VALUE=DATE:" + lodging.CheckOut.ToString("yyyyMMdd", CultureInfo.InvariantCulture));
            lines.Add("SUMMARY:" + Escape($"{texts.Stay}: {lodging.Name}"));
            lines.Add("LOCATION:" + Escape(lodging.Address ?? lodging.Name));
            lines.Add(FormattableString.Invariant($"GEO:{lodging.Latitude:0.######};{lodging.Longitude:0.######}"));
            lines.Add("TRANSP:TRANSPARENT");
            if (!string.IsNullOrWhiteSpace(lodging.Notes))
                lines.Add("DESCRIPTION:" + Escape(lodging.Notes));
            lines.Add("END:VEVENT");
        }

        foreach (var transfer in trip.Transfers)
        {
            lines.Add("BEGIN:VEVENT");
            lines.Add($"UID:{transfer.Id:N}@travel-planner");
            lines.Add("DTSTAMP:" + stamp);
            lines.Add("DTSTART:" + Utc(transfer.DepartureAt));
            lines.Add("DTEND:" + Utc(transfer.ArrivalAt));
            lines.Add("SUMMARY:" + Escape(texts.Route(transfer)));
            lines.Add("LOCATION:" + Escape(transfer.From.Address ?? transfer.From.Name));
            lines.Add(FormattableString.Invariant($"GEO:{transfer.From.Latitude:0.######};{transfer.From.Longitude:0.######}"));
            if (Description(transfer, texts) is { Length: > 0 } description)
                lines.Add("DESCRIPTION:" + Escape(description));
            lines.Add("END:VEVENT");
        }

        lines.Add("END:VCALENDAR");
        var builder = new StringBuilder();
        foreach (var line in lines)
            Fold(builder, line);
        return Encoding.UTF8.GetBytes(builder.ToString());
    }

    private static string Description(StopDto stop, ExportTexts texts)
    {
        var parts = new List<string>();
        if (stop.Leg is { } leg)
            parts.Add(texts.Leg(leg));
        if (!string.IsNullOrWhiteSpace(stop.Notes))
            parts.Add(stop.Notes.Trim());
        return string.Join("\n", parts);
    }

    private static string Description(TransferDto transfer, ExportTexts texts)
    {
        var parts = new List<string> { texts.Schedule(transfer) };
        if (transfer.Carrier is { } carrier)
            parts.Add(carrier);
        if (transfer.BookingCode is { } code)
            parts.Add($"{texts.Booking}: {code}");
        if (transfer.Seats is { } seats)
            parts.Add($"{texts.Seats}: {seats}");
        if (!string.IsNullOrWhiteSpace(transfer.Notes))
            parts.Add(transfer.Notes.Trim());
        return string.Join("\n", parts);
    }

    internal static TimeZoneInfo TripZone(string id) =>
        TimeZoneInfo.TryFindSystemTimeZoneById(id, out var zone) ? zone : TimeZoneInfo.Utc;

    /// <summary>Minuti dalla mezzanotte della giornata, nell'ora locale del viaggio, convertiti in UTC.</summary>
    internal static DateTimeOffset Local(DateOnly date, int minute, TimeZoneInfo zone)
    {
        var local = date.ToDateTime(TimeOnly.MinValue, DateTimeKind.Unspecified).AddMinutes(minute);
        // Ora che non esiste per il passaggio all'ora legale: si usa quella subito dopo.
        if (zone.IsInvalidTime(local))
            local = local.AddHours(1);
        return new DateTimeOffset(local, zone.GetUtcOffset(local));
    }

    private static string Utc(DateTimeOffset time) => time.UtcDateTime.ToString("yyyyMMdd'T'HHmmss'Z'", CultureInfo.InvariantCulture);

    private static string Escape(string text) => text
        .Replace("\\", "\\\\")
        .Replace(";", "\\;")
        .Replace(",", "\\,")
        .Replace("\r\n", "\n")
        .Replace("\n", "\\n");

    /// <summary>Righe di al massimo 75 byte: le successive iniziano con uno spazio, senza spezzare i caratteri UTF-8.</summary>
    private static void Fold(StringBuilder builder, string line)
    {
        var bytes = 0;
        var limit = 75;
        foreach (var rune in line.EnumerateRunes())
        {
            var size = rune.Utf8SequenceLength;
            if (bytes + size > limit)
            {
                builder.Append("\r\n ");
                bytes = 0;
                limit = 74;
            }
            builder.Append(rune.ToString());
            bytes += size;
        }
        builder.Append("\r\n");
    }
}
