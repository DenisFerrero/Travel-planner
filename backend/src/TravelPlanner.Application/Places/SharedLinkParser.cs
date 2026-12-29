using System.Globalization;
using System.Text.RegularExpressions;

namespace TravelPlanner.Application.Places;

/// <summary>
/// Luogo letto da un testo condiviso. Con le coordinate si può salvare così com'è; altrimenti si cerca
/// <see cref="Query"/>, vicino a <see cref="NearLatitude"/> e <see cref="NearLongitude"/> se si sa quale zona era sulla mappa.
/// </summary>
public record SharedPlace(string? Name, double? Latitude, double? Longitude, string? Query, double? NearLatitude = null, double? NearLongitude = null)
{
    public bool HasPosition => Latitude is not null && Longitude is not null;

    public bool IsEmpty => !HasPosition && string.IsNullOrWhiteSpace(Query);
}

/// <summary>
/// Legge i link di Google Maps, OpenStreetMap, Apple Maps e geo:, senza aprirli. Il centro della mappa (@lat,lon) non è
/// il luogo: serve solo a orientare la ricerca.
/// </summary>
public static partial class SharedLinkParser
{
    public const int MaxTextLength = 4000;

    /// <summary>Primo link del testo (null se non ce n'è) e il resto, una riga per elemento.</summary>
    public static (Uri? Link, List<string> Lines) Split(string text)
    {
        var match = Link().Match(text);
        Uri? link = null;
        if (match.Success)
        {
            var url = match.Value.TrimEnd('.', ',', ';', '"', '\'', '>');
            // La parentesi fa parte del link se vi si apre: geo:0,0?q=41.9,12.5(Colosseo).
            if (!url.Contains('('))
                url = url.TrimEnd(')');
            Uri.TryCreate(url, UriKind.Absolute, out link);
            text = text.Remove(match.Index, match.Length);
        }
        var lines = text.Split('\n', StringSplitOptions.TrimEntries | StringSplitOptions.RemoveEmptyEntries).Select(Clean).OfType<string>().Take(5).ToList();
        return (link, lines);
    }

    /// <summary>Link breve di Google Maps, da aprire per sapere dove porta.</summary>
    public static bool IsShort(Uri link) =>
        link.Scheme == Uri.UriSchemeHttps && link.IsDefaultPort && link.UserInfo.Length == 0
        && (link.Host == "maps.app.goo.gl" || (link.Host == "goo.gl" && link.AbsolutePath.StartsWith("/maps/", StringComparison.Ordinal)));

    public static bool IsGoogleMaps(Uri link) =>
        GoogleHost().IsMatch(link.Host) && (link.Host.StartsWith("maps.", StringComparison.Ordinal) || link.AbsolutePath.StartsWith("/maps", StringComparison.Ordinal));

    /// <summary>
    /// Luogo del testo: dal link se si riconosce, completato con le righe che lo accompagnano (chi condivide spesso ci
    /// mette nome e indirizzo).
    /// </summary>
    public static SharedPlace Parse(Uri? link, IReadOnlyList<string> lines)
    {
        var place = link is null ? new SharedPlace(null, null, null, null) : ParseLink(link);
        var text = lines.Count == 0 ? null : string.Join(", ", lines);
        var name = place.Name ?? (lines.Count == 0 ? null : FirstPart(lines[0]));
        return place with { Name = Limit(name, 200), Query = Limit(place.Query ?? place.Name ?? text, 200) };
    }

    private static SharedPlace ParseLink(Uri link)
    {
        var none = new SharedPlace(null, null, null, null);
        if (link.Scheme == "geo")
            return ParseGeo(link);
        if (link.Scheme != Uri.UriSchemeHttps && link.Scheme != Uri.UriSchemeHttp)
            return none;
        if (IsGoogleMaps(link))
            return ParseGoogle(link);
        var query = ParseQuery(link.Query);
        switch (link.Host)
        {
            case "www.openstreetmap.org" or "openstreetmap.org" or "osm.org" or "www.osm.org":
                var map = OsmMap().Match(link.Fragment);
                var near = map.Success ? Point(map.Groups[1].Value, map.Groups[2].Value) : null;
                var marker = Point(query.GetValueOrDefault("mlat"), query.GetValueOrDefault("mlon"));
                return new SharedPlace(null, marker?.Lat, marker?.Lon, Clean(query.GetValueOrDefault("query")), near?.Lat, near?.Lon);
            case "maps.apple.com" or "maps.apple":
                var name = Clean(query.GetValueOrDefault("name") ?? query.GetValueOrDefault("q"));
                var position = Pair(query.GetValueOrDefault("coordinate")) ?? Pair(query.GetValueOrDefault("ll"));
                if (Pair(name) is { } typed)
                    (position, name) = (typed, null);
                return new SharedPlace(name, position?.Lat, position?.Lon, Join(name, Clean(query.GetValueOrDefault("address"))));
            default:
                return none;
        }
    }

    private static SharedPlace ParseGoogle(Uri link)
    {
        var query = ParseQuery(link.Query);
        var view = GoogleView().Match(link.AbsolutePath);
        var near = view.Success ? Point(view.Groups[1].Value, view.Groups[2].Value) : null;
        // Il punto del luogo; nelle indicazioni stradali ce ne sono diversi e nessuno è "il" luogo.
        var pins = link.AbsolutePath.StartsWith("/maps/dir", StringComparison.Ordinal) ? null : GooglePin().Match(link.AbsolutePath);
        var pin = pins is { Success: true } ? Point(pins.Groups[1].Value, pins.Groups[2].Value) : null;
        var text = GoogleName().Match(link.AbsolutePath) is { Success: true } m
            ? Clean(Decode(m.Groups[1].Value))
            : Clean(query.GetValueOrDefault("q") ?? query.GetValueOrDefault("query") ?? query.GetValueOrDefault("destination"));
        if (Pair(text) is { } typed)
        {
            pin ??= typed;
            text = null;
        }
        return new SharedPlace(text is null ? null : FirstPart(text), pin?.Lat, pin?.Lon, text, near?.Lat, near?.Lon);
    }

    /// <summary>geo:lat,lon oppure geo:0,0?q=lat,lon(Nome) o ?q=testo, come lo scrivono le app di Android.</summary>
    private static SharedPlace ParseGeo(Uri link)
    {
        var parts = link.OriginalString["geo:".Length..].Split('?', 2);
        var position = Pair(parts[0].Split(';')[0]);
        if (position is { Lat: 0, Lon: 0 })
            position = null;
        var text = Clean(parts.Length < 2 ? null : ParseQuery(parts[1]).GetValueOrDefault("q"));
        if (text is null)
            return new SharedPlace(null, position?.Lat, position?.Lon, null);
        if (GeoLabel().Match(text) is { Success: true } label && Pair(label.Groups[1].Value) is { } labelled)
            return new SharedPlace(Clean(label.Groups[2].Value), labelled.Lat, labelled.Lon, null);
        return Pair(text) is { } typed
            ? new SharedPlace(null, typed.Lat, typed.Lon, null)
            : new SharedPlace(FirstPart(text), null, null, text, position?.Lat, position?.Lon);
    }

    private static Dictionary<string, string> ParseQuery(string query)
    {
        var values = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        foreach (var pair in query.TrimStart('?').Split('&', StringSplitOptions.RemoveEmptyEntries))
        {
            var parts = pair.Split('=', 2);
            if (parts.Length == 2)
                values.TryAdd(parts[0], Decode(parts[1]));
        }
        return values;
    }

    private static string Decode(string value) => Uri.UnescapeDataString(value.Replace('+', ' '));

    private static (double Lat, double Lon)? Pair(string? text) =>
        text is not null && Coordinates().Match(text) is { Success: true } m ? Point(m.Groups[1].Value, m.Groups[2].Value) : null;

    private static (double Lat, double Lon)? Point(string? lat, string? lon) =>
        double.TryParse(lat, NumberStyles.Float, CultureInfo.InvariantCulture, out var y)
        && double.TryParse(lon, NumberStyles.Float, CultureInfo.InvariantCulture, out var x)
        && y is >= -90 and <= 90 && x is >= -180 and <= 180
            ? (Math.Round(y, 6), Math.Round(x, 6))
            : null;

    /// <summary>"Hotel Leopold, De Ham 14, 9700 Oudenaarde": il nome è la prima parte.</summary>
    private static string FirstPart(string text) => text.Split(',', 2)[0].Trim() is { Length: > 0 } first ? first : text;

    private static string? Join(string? a, string? b) => a is null ? b : b is null ? a : $"{a}, {b}";

    private static string? Limit(string? text, int length) => text is null || text.Length <= length ? text : text[..length].TrimEnd();

    private static string? Clean(string? text)
    {
        var clean = text is null ? "" : Spaces().Replace(new string(text.Where(c => !char.IsControl(c) || char.IsWhiteSpace(c)).ToArray()), " ").Trim();
        return clean.Length == 0 ? null : clean;
    }

    [GeneratedRegex(@"(?:https?://|\bgeo:)\S+", RegexOptions.IgnoreCase)]
    private static partial Regex Link();

    [GeneratedRegex(@"^(?:www\.|maps\.)?google\.(?:com|[a-z]{2}|com?\.[a-z]{2})$")]
    private static partial Regex GoogleHost();

    [GeneratedRegex(@"/@(-?\d+(?:\.\d+)?),(-?\d+(?:\.\d+)?)")]
    private static partial Regex GoogleView();

    [GeneratedRegex(@"!3d(-?\d+(?:\.\d+)?)!4d(-?\d+(?:\.\d+)?)")]
    private static partial Regex GooglePin();

    [GeneratedRegex(@"^/maps/(?:place|search)/([^/@][^/]*)")]
    private static partial Regex GoogleName();

    [GeneratedRegex(@"map=\d+(?:\.\d+)?/(-?\d+(?:\.\d+)?)/(-?\d+(?:\.\d+)?)")]
    private static partial Regex OsmMap();

    [GeneratedRegex(@"^\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\s*$")]
    private static partial Regex Coordinates();

    [GeneratedRegex(@"^([^()]+)\((.+)\)$")]
    private static partial Regex GeoLabel();

    [GeneratedRegex(@"\s+")]
    private static partial Regex Spaces();
}
