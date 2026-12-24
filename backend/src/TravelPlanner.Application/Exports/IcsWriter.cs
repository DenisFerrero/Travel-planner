using System.Globalization;
using System.Text;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Exports;

/// <summary>
/// Calendario iCalendar (RFC 5545): un evento per tappa, dall'arrivo alla partenza, un evento di più giorni per
/// pernottamento e uno per spostamento, porta a porta (da quando uscire a quando si è liberi a destinazione, con le
/// tratte nella descrizione). Gli orari sono in UTC, così ogni calendario li mostra giusti senza definire i fusi:
/// quelli delle tappe sono nell'ora del luogo in cui si è (il fuso della giornata o della tappa, lo stesso con cui
/// l'app li mostra e programma i promemoria), quelli degli spostamenti nei fusi dei luoghi di partenza e di arrivo.
/// </summary>
public static class IcsWriter
{
    public static byte[] Write(TripDto trip, ExportTexts texts, DateTimeOffset now)
    {
        var lines = Header(trip.Name, texts);
        lines.Add("X-WR-TIMEZONE:" + trip.TimeZone);
        AddEvents(lines, trip, texts, Utc(now), feedTrip: null);
        return Finish(lines);
    }

    /// <summary>
    /// Calendario in abbonamento con tutti i viaggi di una persona. I calendari lo riscaricano da soli: gli eventi
    /// hanno gli stessi UID dell'esportazione e come DTSTAMP l'ultima modifica del viaggio, così il file cambia solo
    /// quando cambia il programma. Nella descrizione c'è il nome del viaggio.
    /// </summary>
    /// <param name="person">Di chi è il calendario: gli spostamenti seguono il suo percorso (es. da casa sua).</param>
    public static byte[] WriteFeed(string name, IEnumerable<(TripDto Trip, DateTimeOffset UpdatedAt)> trips, ExportTexts texts, TimeSpan refresh,
        Guid? person = null)
    {
        var lines = Header(name, texts);
        var duration = "PT" + (int)refresh.TotalMinutes + "M";
        lines.Add("REFRESH-INTERVAL;VALUE=DURATION:" + duration);
        lines.Add("X-PUBLISHED-TTL:" + duration);
        foreach (var (trip, updatedAt) in trips)
            AddEvents(lines, trip, texts, Utc(updatedAt), feedTrip: trip.Name, person);
        return Finish(lines);
    }

    private static List<string> Header(string name, ExportTexts texts) =>
    [
        "BEGIN:VCALENDAR",
        "VERSION:2.0",
        "PRODID:-//Travel Planner//Export//" + texts.Language.ToUpperInvariant(),
        "CALSCALE:GREGORIAN",
        "METHOD:PUBLISH",
        "X-WR-CALNAME:" + Escape(name),
    ];

    private static byte[] Finish(List<string> lines)
    {
        lines.Add("END:VCALENDAR");
        var builder = new StringBuilder();
        foreach (var line in lines)
            Fold(builder, line);
        return Encoding.UTF8.GetBytes(builder.ToString());
    }

    /// <param name="feedTrip">Nome del viaggio da scrivere nella descrizione (solo nel calendario con più viaggi).</param>
    private static void AddEvents(List<string> lines, TripDto trip, ExportTexts texts, string stamp, string? feedTrip, Guid? person = null)
    {
        string WithTrip(string description) =>
            feedTrip is null ? description : string.Join("\\n", new[] { Escape($"{texts.Trip}: {feedTrip}"), description }.Where(p => p.Length > 0));

        foreach (var day in trip.Days)
        {
            foreach (var stop in day.Stops)
            {
                // Dopo un volo Roma–Lisbona la tappa delle 10:00 è alle 10:00 di Lisbona, non di Roma.
                var zone = StopZone(trip, day, stop);
                lines.Add("BEGIN:VEVENT");
                lines.Add($"UID:{stop.Id:N}@travel-planner");
                lines.Add("DTSTAMP:" + stamp);
                lines.Add("DTSTART:" + Utc(Local(day.Date, stop.ArrivalMinute, zone)));
                // Un evento senza durata non si vede in molti calendari: almeno un quarto d'ora.
                lines.Add("DTEND:" + Utc(Local(day.Date, Math.Max(stop.DepartureMinute, stop.ArrivalMinute + 15), zone)));
                lines.Add("SUMMARY:" + Escape(stop.Name));
                lines.Add("LOCATION:" + Escape(stop.Address ?? stop.Name));
                lines.Add(FormattableString.Invariant($"GEO:{stop.Latitude:0.######};{stop.Longitude:0.######}"));
                if (WithTrip(Escape(Description(stop, texts))) is { Length: > 0 } description)
                    lines.Add("DESCRIPTION:" + description);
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
            if (WithTrip(Escape(lodging.Notes?.Trim() ?? "")) is { Length: > 0 } description)
                lines.Add("DESCRIPTION:" + description);
            lines.Add("END:VEVENT");
        }

        var members = trip.Members.ToDictionary(m => m.UserId, m => m.DisplayName);
        foreach (var journey in trip.Journeys)
        {
            if (journey.LeaveBy is null || journey.Origin is not { } origin)
                continue;
            // Gli spostamenti di cui questa persona non fa nessuna tratta non sono suoi.
            if (person is { } traveller && journey.Legs.All(l => l.PassengerIds.Count > 0 && !l.PassengerIds.Contains(traveller)))
                continue;
            var own = journey.People.FirstOrDefault(p => p.UserId == person) ?? journey.People.FirstOrDefault(p => p.UserId is null);
            var legs = own is null
                ? journey.Legs
                : journey.Legs.Where(l => l.PassengerIds.Count == 0 || person is { } id && l.PassengerIds.Contains(id)).ToList();
            var first = own is null ? origin : legs.FirstOrDefault()?.From ?? origin;
            lines.Add("BEGIN:VEVENT");
            lines.Add($"UID:{journey.Id:N}@travel-planner");
            lines.Add("DTSTAMP:" + stamp);
            lines.Add("DTSTART:" + Utc((own?.LeaveBy ?? journey.LeaveBy).At));
            lines.Add("DTEND:" + Utc((own?.Ready ?? journey.Ready!).At));
            lines.Add("SUMMARY:" + Escape(texts.Route(journey)));
            lines.Add("LOCATION:" + Escape(first.HomeUserId is null ? first.Address ?? first.Name : texts.Home));
            if (first is { HomeUserId: null, Latitude: { } lat, Longitude: { } lon })
                lines.Add(FormattableString.Invariant($"GEO:{lat:0.######};{lon:0.######}"));
            if (WithTrip(Escape(Description(journey, legs, members, texts))) is { Length: > 0 } description)
                lines.Add("DESCRIPTION:" + description);
            lines.Add("END:VEVENT");
        }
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

    /// <summary>Una riga per tratta: "13:40 → 15:05 Volo IB 1234 · Barcellona → Madrid · Prenotazione: X7K2PQ".</summary>
    private static string Description(JourneyDto journey, IReadOnlyList<JourneyLegDto> legs, IReadOnlyDictionary<Guid, string> members, ExportTexts texts)
    {
        var parts = new List<string>();
        if (journey.MeetingAt is { } meeting)
            parts.Add(texts.Meeting(meeting.Time) + (journey.MeetingNote is { } note ? $" · {note}" : ""));
        foreach (var leg in legs)
        {
            var line = new List<string> { $"{texts.Schedule(leg)} {texts.Route(leg)}".Trim() };
            line.AddRange(texts.Details(leg, members).Where(d => !d.StartsWith(texts.Passengers, StringComparison.Ordinal)));
            parts.Add(string.Join(" · ", line));
        }
        if (!string.IsNullOrWhiteSpace(journey.Notes))
            parts.Add(journey.Notes.Trim());
        return string.Join("\n", parts);
    }

    internal static TimeZoneInfo TripZone(string id) =>
        TimeZoneInfo.TryFindSystemTimeZoneById(id, out var zone) ? zone : TimeZoneInfo.Utc;

    /// <summary>Fuso della giornata (del luogo in cui si è), quello del viaggio se manca.</summary>
    internal static TimeZoneInfo DayZone(TripDto trip, TripDayDto day) =>
        day.TimeZone is { } id && TimeZoneInfo.TryFindSystemTimeZoneById(id, out var zone) ? zone : TripZone(trip.TimeZone);

    /// <summary>Fuso di una tappa: il suo, dopo uno spostamento verso un altro fuso, altrimenti quello della giornata.</summary>
    internal static TimeZoneInfo StopZone(TripDto trip, TripDayDto day, StopDto stop) =>
        stop.TimeZone is { } id && TimeZoneInfo.TryFindSystemTimeZoneById(id, out var zone) ? zone : DayZone(trip, day);

    /// <summary>
    /// Minuti dalla mezzanotte della giornata, nell'ora locale di <paramref name="zone"/>, convertiti in UTC. Sono
    /// minuti dell'orologio: nei giorni del cambio dell'ora le 10:00 restano le 10:00.
    /// </summary>
    internal static DateTimeOffset Local(DateOnly date, int minute, TimeZoneInfo zone)
    {
        var local = date.ToDateTime(TimeOnly.MinValue, DateTimeKind.Unspecified).AddMinutes(minute);
        // Ora che non esiste per il passaggio all'ora legale: si usa quella subito dopo.
        if (zone.IsInvalidTime(local))
            local = local.AddHours(1);
        return new DateTimeOffset(local, zone.GetUtcOffset(local));
    }

    private static string Utc(DateTimeOffset time) => time.UtcDateTime.ToString("yyyyMMdd'T'HHmmss'Z'", CultureInfo.InvariantCulture);

    /// <summary>
    /// Testo per una proprietà TEXT (RFC 5545, 3.3.11): barra rovescia, punto e virgola e virgola sfuggiti, ogni fine
    /// riga (anche un \r isolato o i separatori di riga Unicode) diventa "\n", gli altri caratteri di controllo si
    /// tolgono (il formato non li ammette, la tabulazione sì). Così un nome non può aggiungere righe o proprietà.
    /// </summary>
    internal static string Escape(string text)
    {
        var builder = new StringBuilder(text.Length);
        for (var i = 0; i < text.Length; i++)
        {
            var c = text[i];
            switch (c)
            {
                case '\\' or ';' or ',':
                    builder.Append('\\').Append(c);
                    break;
                case '\r':
                    if (i + 1 < text.Length && text[i + 1] == '\n')
                        i++;
                    builder.Append("\\n");
                    break;
                case '\n' or '\u0085' or (char)0x2028 or (char)0x2029:
                    builder.Append("\\n");
                    break;
                case '\t':
                    builder.Append(c);
                    break;
                default:
                    if (!char.IsControl(c))
                        builder.Append(c);
                    break;
            }
        }
        return builder.ToString();
    }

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
