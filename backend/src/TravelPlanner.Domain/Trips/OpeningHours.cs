using System.Globalization;
using System.Text.RegularExpressions;

namespace TravelPlanner.Domain.Trips;

/// <summary>Esito del confronto tra la visita a una tappa e gli orari di apertura.</summary>
public enum OpeningStatus
{
    /// <summary>Aperto per tutta la visita.</summary>
    Open,

    /// <summary>Chiuso tutto il giorno.</summary>
    Closed,

    /// <summary>Si arriva prima dell'apertura.</summary>
    BeforeOpening,

    /// <summary>Chiude prima della fine della visita.</summary>
    ClosesDuringVisit,

    /// <summary>Si arriva dopo la chiusura.</summary>
    AfterClosing,
}

/// <param name="OpensAt">Prossima apertura (minuti dalla mezzanotte), per <see cref="OpeningStatus.BeforeOpening"/>.</param>
/// <param name="ClosesAt">Chiusura (minuti dalla mezzanotte), per <see cref="OpeningStatus.ClosesDuringVisit"/>.</param>
/// <param name="Hours">Orari del giorno della visita, es. "09:00–13:00, 15:00–19:00".</param>
public record OpeningCheck(OpeningStatus Status, string? Hours, int? OpensAt = null, int? ClosesAt = null);

/// <summary>
/// Orari di apertura nel formato OpenStreetMap, sottoinsieme comune: "24/7", "Mo-Fr 09:00-18:00; Sa 10:00-13:00",
/// "Tu-Su 09:00-13:00,15:00-19:00", "Mo off", intervalli oltre la mezzanotte ("18:00-02:00").
/// Regole su mesi, festivi (PH, SH) o date si ignorano; se la stringa non è riconosciuta non si danno avvisi.
/// </summary>
public sealed partial class OpeningHours
{
    private static readonly string[] DayCodes = ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"];

    /// <summary>Intervalli per giorno (0 = lunedì), in minuti; la chiusura può superare 1440.</summary>
    private readonly List<(int Open, int Close)>[] _days;

    private OpeningHours(List<(int Open, int Close)>[] days) => _days = days;

    public static OpeningHours? Parse(string? value)
    {
        if (string.IsNullOrWhiteSpace(value))
            return null;
        var text = value.Trim();
        var days = Enumerable.Range(0, 7).Select(_ => new List<(int, int)>()).ToArray();
        if (text == "24/7")
        {
            foreach (var d in days)
                d.Add((0, 1440));
            return new OpeningHours(days);
        }

        var recognized = false;
        foreach (var raw in text.Split(';', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries))
        {
            // Festivi e vacanze scolastiche non dipendono dal giorno della settimana: si ignorano.
            if (raw.StartsWith("PH", StringComparison.Ordinal) || raw.StartsWith("SH", StringComparison.Ordinal))
                continue;
            var match = RuleRegex().Match(raw);
            if (!match.Success)
                return null;

            var selected = match.Groups["days"].Success ? ParseDays(match.Groups["days"].Value) : Enumerable.Range(0, 7).ToList();
            if (selected is null)
                return null;

            var times = match.Groups["times"].Value.Trim();
            var intervals = new List<(int, int)>();
            if (times is not ("off" or "closed"))
            {
                foreach (var span in times.Split(',', StringSplitOptions.TrimEntries))
                {
                    var parts = span.Split('-');
                    if (parts.Length != 2 || !TryMinutes(parts[0], out var open) || !TryMinutes(parts[1], out var close))
                        return null;
                    intervals.Add((open, close <= open ? close + 1440 : close));
                }
            }

            // Come in OSM, una regola successiva sostituisce gli orari dei giorni che nomina.
            foreach (var d in selected)
            {
                days[d].Clear();
                days[d].AddRange(intervals);
            }
            recognized = true;
        }
        return recognized ? new OpeningHours(days) : null;
    }

    public OpeningCheck Check(DayOfWeek day, int arrivalMinute, int departureMinute)
    {
        // Le visite oltre la mezzanotte cadono nel giorno dopo.
        var offset = Math.Max(0, arrivalMinute / 1440);
        var index = ((int)day + 6 + offset) % 7;
        var arrival = arrivalMinute - offset * 1440;
        var departure = departureMinute - offset * 1440;

        var today = _days[index];
        var intervals = Around(index);
        var hours = today.Count == 0 ? null : string.Join(", ", today.Select(i => $"{Clock(i.Open)}–{Clock(i.Close)}"));

        if (intervals.Count == 0)
            return new OpeningCheck(OpeningStatus.Closed, null);
        foreach (var (open, close) in intervals)
        {
            if (arrival >= open && arrival < close)
                return departure <= close ? new OpeningCheck(OpeningStatus.Open, hours) : new OpeningCheck(OpeningStatus.ClosesDuringVisit, hours, ClosesAt: close);
        }
        var next = intervals.Where(i => i.Open > arrival).Select(i => (int?)i.Open).FirstOrDefault();
        return next is { } opensAt
            ? new OpeningCheck(OpeningStatus.BeforeOpening, hours, OpensAt: opensAt)
            : new OpeningCheck(OpeningStatus.AfterClosing, hours);
    }

    /// <summary>
    /// Aperture del giorno, contando quella serale del giorno prima e unendo quelle che si toccano a mezzanotte: un luogo
    /// sempre aperto non chiude alle 24.
    /// </summary>
    private List<(int Open, int Close)> Around(int index)
    {
        var merged = new List<(int Open, int Close)>();
        foreach (var (open, close) in Enumerable.Range(-1, 4)
                     .SelectMany(d => _days[(index + d + 7) % 7].Select(i => (Open: i.Open + d * 1440, Close: i.Close + d * 1440)))
                     .OrderBy(i => i.Open))
        {
            if (merged.Count > 0 && open <= merged[^1].Close)
                merged[^1] = (merged[^1].Open, Math.Max(merged[^1].Close, close));
            else
                merged.Add((open, close));
        }
        return [.. merged.Where(i => i.Close > 0 && i.Open < 1440).Select(i => (Math.Max(0, i.Open), i.Close))];
    }

    /// <summary>Aperture di un giorno, utili all'ottimizzazione (finestre orarie); vuoto se quel giorno è chiuso.</summary>
    public IReadOnlyList<(int Open, int Close)> On(DayOfWeek day) => _days[((int)day + 6) % 7].Count == 0 ? [] : Around(((int)day + 6) % 7);

    private static List<int>? ParseDays(string value)
    {
        var result = new List<int>();
        foreach (var part in value.Split(',', StringSplitOptions.TrimEntries))
        {
            var range = part.Split('-');
            var from = Array.IndexOf(DayCodes, range[0]);
            var to = range.Length == 2 ? Array.IndexOf(DayCodes, range[1]) : from;
            if (from < 0 || to < 0 || range.Length > 2)
                return null;
            // "Fr-Mo" attraversa la domenica.
            for (var d = from; ; d = (d + 1) % 7)
            {
                result.Add(d);
                if (d == to)
                    break;
            }
        }
        return result;
    }

    private static bool TryMinutes(string value, out int minutes)
    {
        minutes = 0;
        var parts = value.Trim().Split(':');
        if (parts.Length != 2
            || !int.TryParse(parts[0], NumberStyles.None, CultureInfo.InvariantCulture, out var h)
            || !int.TryParse(parts[1], NumberStyles.None, CultureInfo.InvariantCulture, out var m)
            || h > 48 || m > 59)
            return false;
        minutes = h * 60 + m;
        return true;
    }

    private static string Clock(int minutes) => $"{minutes / 60 % 24:00}:{minutes % 60:00}";

    [GeneratedRegex(@"^(?<days>(?:Mo|Tu|We|Th|Fr|Sa|Su)(?:-(?:Mo|Tu|We|Th|Fr|Sa|Su))?(?:\s*,\s*(?:Mo|Tu|We|Th|Fr|Sa|Su)(?:-(?:Mo|Tu|We|Th|Fr|Sa|Su))?)*)?\s*(?<times>off|closed|[0-9:,\-\s]+)$")]
    private static partial Regex RuleRegex();
}
