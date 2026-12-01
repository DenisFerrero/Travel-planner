using System.Globalization;
using System.Net;
using System.Text;
using System.Text.Json;
using TravelPlanner.Application.Exports;
using TravelPlanner.Application.Photos;
using TravelPlanner.Application.Routing;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Memories;

/// <summary>Tile raster della mappa della pagina ({z}/{x}/{y}) e la loro attribuzione.</summary>
public sealed record MemoryMapTiles(string Url, string Attribution);

/// <summary>
/// HTML della pagina ricordo, generato sul server: una sola pagina leggera, con i colori e il font dell'app, che si
/// apre su qualsiasi telefono senza installare nulla. La mappa usa Leaflet (da cdnjs, versione fissa con hash) e i
/// tile raster configurati; tutto il resto è HTML e CSS.
/// </summary>
public static class MemoryPage
{
    private const string Ink = "#12343B";
    private const string Paper = "#EEF2EF";
    private const string Surface = "#F8FAF8";
    private const string Contour = "#B9CBC4";
    private const string Trail = "#F2B134";
    private const string Muted = "#55696D";
    private const string Teal = "#2E7D87";

    /// <summary>Un colore per giornata sulla mappa, in ordine.</summary>
    private static readonly string[] DayColors = [Teal, "#C8553D", "#6A4C93", "#3B7D3B", "#B07D1A", "#1F5A99", "#A23B72"];

    public const string LeafletJs = "https://cdnjs.cloudflare.com/ajax/libs/leaflet/1.9.4/leaflet.min.js";
    public const string LeafletJsIntegrity = "sha384-NElt3Op+9NBMCYaef5HxeJmU4Xeard/Lku8ek6hoPTvYkQPh3zLIrJP7KiRocsxO";
    public const string LeafletCss = "https://cdnjs.cloudflare.com/ajax/libs/leaflet/1.9.4/leaflet.min.css";
    public const string LeafletCssIntegrity = "sha384-c6Rcwz4e4CITMbu/NBmnNS8yN2sC3cUElMEMfP3vqqKFp7GOYaaBBCqmaWBjmkjb";

    private static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web);

    private static string E(string? s) => WebUtility.HtmlEncode(s ?? "");

    public static string Render(TripDto trip, TripMemory settings, IReadOnlyList<PhotoDto>? photos, MemoryTexts t, MemoryMapTiles tiles, string nonce)
    {
        var body = new StringBuilder();
        var days = trip.Days.OrderBy(d => d.Date).ToList();
        var dayCount = (trip.EndDate.DayNumber - trip.StartDate.DayNumber) + 1;

        body.Append("<header class=\"hero\"><div class=\"wrap\">");
        body.Append("<p class=\"brand\">Travel Planner</p>");
        body.Append($"<h1>{E(trip.Name)}</h1>");
        body.Append($"<p class=\"meta\">{E(DateRange(trip.StartDate, trip.EndDate, t))} · {E(t.DayCount(dayCount))}</p>");
        if (settings.IncludeParticipants && trip.Members.Count > 0)
        {
            var names = trip.Members.Select(m => FirstName(m.DisplayName)).Order(StringComparer.Create(t.Culture, true)).ToList();
            body.Append($"<p class=\"people\">{E(t.With(t.List(names)))}</p>");
        }
        if (settings.IncludeNotes && !string.IsNullOrWhiteSpace(trip.Description))
            body.Append($"<p class=\"description\">{E(trip.Description.Trim())}</p>");
        body.Append("</div></header><main class=\"wrap\">");

        var hasPlaces = days.Any(d => d.Stops.Count > 0);
        if (settings.IncludeMap && hasPlaces)
            body.Append($"<section><h2>{E(t.Map)}</h2><div id=\"map\" role=\"img\" aria-label=\"{E(t.Map)}\"></div></section>");

        if (settings.IncludeExpenses)
            Expenses(body, trip, t);

        var photosByDay = settings.IncludePhotos && photos is not null
            ? photos.Where(p => p.DayId is not null).GroupBy(p => p.DayId!.Value).ToDictionary(g => g.Key, g => g.ToList())
            : [];

        body.Append($"<section><h2>{E(t.Program)}</h2>");
        var transfers = trip.Transfers.ToDictionary(x => x.Id);
        var memories = settings.IncludeDiary ? new DayMemories(trip) : null;
        foreach (var (day, index) in days.Select((d, i) => (d, i)))
            Day(body, day, index, settings, photosByDay.GetValueOrDefault(day.Id), transfers, memories, t);
        body.Append("</section>");

        if (settings.IncludePhotos && photos?.Where(p => p.DayId is null).ToList() is { Count: > 0 } other)
        {
            body.Append($"<section><h2>{E(t.OtherPhotos)}</h2>");
            Photos(body, other, t);
            body.Append("</section>");
        }

        body.Append("</main>");
        Footer(body, t, settings.ExpiresAt);

        var map = settings.IncludeMap && hasPlaces ? MapScript(days, tiles, nonce) : null;
        return Document(trip.Name, t, body.ToString(), map);
    }

    /// <summary>Pagina di cortesia per un link inesistente, ritirato o scaduto.</summary>
    public static string Message(MemoryTexts t, string title, string text)
    {
        var body = $"""
            <header class="hero"><div class="wrap"><p class="brand">Travel Planner</p><h1>{E(title)}</h1></div></header>
            <main class="wrap"><p class="lead">{E(text)}</p></main>
            """;
        return Document(title, t, body, null);
    }

    /// <summary>
    /// Giornata del ricordo. Gli spostamenti compaiono solo con mezzo, numero, luoghi e orari: codici di prenotazione,
    /// posti e note restano nell'app.
    /// </summary>
    private static void Day(StringBuilder body, TripDayDto day, int index, TripMemory settings, List<PhotoDto>? photos,
        Dictionary<Guid, TransferDto> transfers, DayMemories? memories, MemoryTexts t)
    {
        var color = DayColors[index % DayColors.Length];
        body.Append($"<article class=\"day\" style=\"--day:{color}\">");
        body.Append($"<p class=\"day-label\"><span class=\"dot\"></span>{E(t.DayNumber(index + 1))} · {E(t.DayDate(day.Date))}</p>");
        if (!string.IsNullOrWhiteSpace(day.Title))
            body.Append($"<h3>{E(day.Title)}</h3>");
        if (settings.IncludeNotes && !string.IsNullOrWhiteSpace(day.Notes))
            body.Append($"<p class=\"notes\">{E(day.Notes.Trim())}</p>");

        var dayTransfers = (day.Transfers ?? []).Where(x => transfers.ContainsKey(x.TransferId)).ToList();
        foreach (var x in dayTransfers.Where(x => x.Arrival))
            body.Append($"<p class=\"transfer\">{E(t.Export.Route(transfers[x.TransferId]))} · {E(t.Export.Schedule(transfers[x.TransferId]))}</p>");
        if (day.Stops.Count == 0 && dayTransfers.Count == 0)
            body.Append($"<p class=\"muted\">{E(t.Export.NoStops)}</p>");
        else if (day.Stops.Count > 0)
        {
            body.Append("<ol class=\"stops\">");
            foreach (var (stop, n) in day.Stops.OrderBy(s => s.SortOrder).Select((s, i) => (s, i + 1)))
            {
                if (n > 1 && stop.Leg is { } leg)
                    body.Append($"<li class=\"leg\">{E(t.Export.Leg(leg))}</li>");
                body.Append("<li class=\"stop\">");
                body.Append($"<span class=\"time\">{E(ExportTexts.ClockWithDays(stop.ArrivalMinute))}</span>");
                body.Append($"<span class=\"num\">{n}</span><div>");
                body.Append($"<a class=\"name\" href=\"{E(OsmUrl(stop.Latitude, stop.Longitude))}\" title=\"{E(t.OpenInMap)}\" rel=\"noopener noreferrer\" target=\"_blank\">{E(stop.Name)}</a>");
                if (!string.IsNullOrWhiteSpace(stop.Address))
                    body.Append($"<span class=\"address\">{E(stop.Address)}</span>");
                if (settings.IncludeNotes && !string.IsNullOrWhiteSpace(stop.Notes))
                    body.Append($"<span class=\"notes\">{E(stop.Notes.Trim())}</span>");
                if (memories is not null)
                    StopMemories(body, stop, memories, t);
                body.Append("</div></li>");
            }
            body.Append("</ol>");
        }
        foreach (var x in dayTransfers.Where(x => !x.Arrival))
            body.Append($"<p class=\"transfer\">{E(t.Export.Route(transfers[x.TransferId]))} · {E(t.Export.Schedule(transfers[x.TransferId]))}</p>");

        if (memories?.Diary[day.Id].ToList() is { Count: > 0 } entries)
        {
            body.Append($"<div class=\"diary\"><p class=\"diary-title\">{E(t.Diary)}</p>");
            foreach (var entry in entries)
                body.Append($"<p class=\"entry\">{E(entry.Text)}<span class=\"by\">{E(FirstName(entry.Author.DisplayName))}, {E(memories.Clock(entry.CreatedAt))}</span></p>");
            body.Append("</div>");
        }

        if (photos is { Count: > 0 })
            Photos(body, photos, t);
        body.Append("</article>");
    }

    /// <summary>Spunta "ci siamo stati", media dei voti e frasi (con il nome di battesimo) sotto la tappa.</summary>
    private static void StopMemories(StringBuilder body, StopDto stop, DayMemories memories, MemoryTexts t)
    {
        var reviews = memories.Reviews[stop.Id].ToList();
        if (t.Export.Memories(stop, [.. reviews.Select(r => r.Rating)]) is not { } summary)
            return;
        var stars = reviews.Count == 0 ? "" : $"<span class=\"stars\" aria-hidden=\"true\">{Stars(reviews.Average(r => r.Rating))}</span> ";
        var check = stop.Visit is null ? "" : "<span class=\"check\" aria-hidden=\"true\">✓</span> ";
        body.Append($"<span class=\"memories\">{check}{stars}{E(summary)}</span>");
        foreach (var review in reviews.Where(r => r.Comment is not null))
            body.Append($"<span class=\"comment\">“{E(review.Comment)}”<span class=\"by\"> – {E(FirstName(review.User.DisplayName))}</span></span>");
    }

    /// <summary>Stelle piene e vuote, arrotondate alla stella più vicina: es. "★★★★☆".</summary>
    private static string Stars(double average)
    {
        var full = (int)Math.Round(average, MidpointRounding.AwayFromZero);
        return new string('★', full) + new string('☆', 5 - full);
    }

    /// <summary>Voti e diario del viaggio raggruppati per tappa e giornata, con l'ora delle voci nel fuso del viaggio.</summary>
    private sealed class DayMemories(TripDto trip)
    {
        private readonly TimeZoneInfo? _zone = TimeZoneInfo.TryFindSystemTimeZoneById(trip.TimeZone, out var zone) ? zone : null;

        public ILookup<Guid, StopReviewDto> Reviews { get; } = (trip.Reviews ?? []).ToLookup(r => r.StopId);

        public ILookup<Guid, DiaryEntryDto> Diary { get; } = (trip.Diary ?? []).OrderBy(e => e.CreatedAt).ToLookup(e => e.DayId);

        public string Clock(DateTimeOffset at) => (_zone is null ? at : TimeZoneInfo.ConvertTime(at, _zone)).ToString("HH:mm", CultureInfo.InvariantCulture);
    }

    private static void Photos(StringBuilder body, List<PhotoDto> photos, MemoryTexts t)
    {
        body.Append("<div class=\"photos\">");
        foreach (var p in photos)
        {
            var href = p.IsVideo ? p.OriginalUrl : p.PreviewUrl;
            var label = p.IsVideo ? t.Video : t.Photos;
            body.Append($"<a href=\"{E(href)}\" target=\"_blank\" rel=\"noopener noreferrer\"{(p.IsVideo ? " class=\"video\"" : "")}>");
            body.Append($"<img src=\"{E(p.ThumbnailUrl)}\" alt=\"{E(label)}\" loading=\"lazy\" decoding=\"async\"></a>");
        }
        body.Append("</div>");
    }

    private static void Expenses(StringBuilder body, TripDto trip, MemoryTexts t)
    {
        // I rimborsi tra persone non sono spese del viaggio; i conti tra i partecipanti non compaiono mai.
        var expenses = trip.Expenses.Where(e => e.Category != ExpenseCategory.Settlement).ToList();
        if (expenses.Count == 0)
            return;
        var total = expenses.Sum(e => e.AmountInTripCurrency);
        var people = Math.Max(1, trip.Members.Count);
        body.Append($"<section><h2>{E(t.Expenses)}</h2><div class=\"card\">");
        body.Append($"<p class=\"muted\">{E(t.TotalSpent)}</p><p class=\"total\">{E(t.Money(total, trip.Currency))}</p>");
        body.Append($"<p class=\"muted\">{E(t.ExpenseCount(expenses.Count))}, {E(t.PerPerson(t.Money(Math.Round(total / people, 2), trip.Currency)))}</p>");
        body.Append("<ul class=\"categories\">");
        var max = expenses.GroupBy(e => e.Category).Max(g => g.Sum(e => e.AmountInTripCurrency));
        foreach (var group in expenses.GroupBy(e => e.Category).OrderByDescending(g => g.Sum(e => e.AmountInTripCurrency)))
        {
            var sum = group.Sum(e => e.AmountInTripCurrency);
            var width = max == 0 ? 0 : Math.Max(2, (int)Math.Round(sum / max * 100));
            body.Append($"<li><span>{E(t.Category(group.Key))}</span><span class=\"bar\"><i style=\"width:{width}%\"></i></span><span class=\"amount\">{E(t.Money(sum, trip.Currency))}</span></li>");
        }
        body.Append("</ul></div></section>");
    }

    private static void Footer(StringBuilder body, MemoryTexts t, DateTimeOffset expiresAt)
    {
        var date = expiresAt.ToString("d MMMM yyyy", t.Culture);
        body.Append($"<footer class=\"wrap\"><p>{E(t.Footer(date))}</p><p class=\"languages\">");
        // Ogni lingua è scritta in quella lingua; la pagina resta la stessa, cambia solo il parametro.
        foreach (var (code, name) in new[] { ("it", "Italiano"), ("en", "English"), ("es", "Español") })
            body.Append(code == t.Language ? $"<span>{name}</span>" : $"<a href=\"?lang={code}\" hreflang=\"{code}\">{name}</a>");
        body.Append("</p></footer>");
    }

    private static string MapScript(List<TripDayDto> days, MemoryMapTiles tiles, string nonce)
    {
        var data = new
        {
            tiles = tiles.Url,
            attribution = tiles.Attribution,
            days = days.Select((d, i) => new
            {
                color = DayColors[i % DayColors.Length],
                stops = d.Stops.OrderBy(s => s.SortOrder).Select(s => new { lat = s.Latitude, lon = s.Longitude, name = s.Name }).ToList(),
                paths = d.Stops.OrderBy(s => s.SortOrder).Skip(1).Select(s => s.Leg).OfType<LegDto>().Select(Path).Where(p => p.Count > 1).ToList(),
            }).ToList(),
        };
        // Il JSON è dentro un tag <script type="application/json">: il serializzatore codifica già < > & come <…
        return $$"""
            <script type="application/json" id="map-data">{{JsonSerializer.Serialize(data, Json)}}</script>
            <script src="{{LeafletJs}}" integrity="{{LeafletJsIntegrity}}" crossorigin="anonymous" referrerpolicy="no-referrer"></script>
            <script nonce="{{nonce}}">
            (function () {
              var data = JSON.parse(document.getElementById('map-data').textContent);
              var map = L.map('map', { scrollWheelZoom: false });
              L.tileLayer(data.tiles, { attribution: data.attribution, maxZoom: 19 }).addTo(map);
              var bounds = [];
              data.days.forEach(function (day) {
                day.paths.forEach(function (path) {
                  L.polyline(path, { color: day.color, weight: 4, opacity: 0.85 }).addTo(map);
                });
                day.stops.forEach(function (stop, i) {
                  var icon = L.divIcon({ className: 'pin', html: '<span style="background:' + day.color + '">' + (i + 1) + '</span>', iconSize: [26, 26], iconAnchor: [13, 13] });
                  L.marker([stop.lat, stop.lon], { icon: icon, title: stop.name, alt: stop.name }).addTo(map).bindTooltip(stop.name);
                  bounds.push([stop.lat, stop.lon]);
                });
              });
              if (bounds.length === 1) map.setView(bounds[0], 15);
              else map.fitBounds(bounds, { padding: [24, 24] });
            })();
            </script>
            """;
    }

    /// <summary>Punti [lat, lon] della tratta; per i mezzi pubblici, se manca il percorso intero, quelli dei singoli tratti.</summary>
    private static List<double[]> Path(LegDto leg) =>
        leg.Path.Length > 1 ? [.. leg.Path] : [.. (leg.Steps ?? []).SelectMany(s => s.Path)];

    private static string Document(string title, MemoryTexts t, string body, string? map)
    {
        var leaflet = map is null ? "" : $"""<link rel="stylesheet" href="{LeafletCss}" integrity="{LeafletCssIntegrity}" crossorigin="anonymous" referrerpolicy="no-referrer">""";
        return $$"""
            <!doctype html>
            <html lang="{{t.Language}}">
            <head>
            <meta charset="utf-8">
            <meta name="viewport" content="width=device-width, initial-scale=1">
            <meta name="robots" content="noindex, nofollow">
            <meta name="referrer" content="no-referrer">
            <meta name="color-scheme" content="light dark">
            <title>{{E(title)}} · Travel Planner</title>
            {{leaflet}}
            <style>
            @font-face { font-family: Overpass; font-weight: 400; src: url(/assets/assets/fonts/Overpass-Regular.ttf) format('truetype'); font-display: swap; }
            @font-face { font-family: Overpass; font-weight: 600; src: url(/assets/assets/fonts/Overpass-SemiBold.ttf) format('truetype'); font-display: swap; }
            @font-face { font-family: Overpass; font-weight: 800; src: url(/assets/assets/fonts/Overpass-ExtraBold.ttf) format('truetype'); font-display: swap; }
            :root { --ink: {{Ink}}; --ink-fill: {{Ink}}; --paper: {{Paper}}; --surface: {{Surface}}; --contour: {{Contour}}; --muted: {{Muted}}; --teal: {{Teal}}; }
            /* Tema scuro del dispositivo: le stesse tinte dell'app (AppPalette.dark); l'intestazione resta del marchio. */
            @media (prefers-color-scheme: dark) {
              :root { --ink: #E4EDE9; --ink-fill: #2A5E67; --paper: #0F1E21; --surface: #172A2E; --contour: #3A5257; --muted: #9DB1AF; --teal: #6CC0CA; }
              .leaflet-tile-pane { filter: invert(1) hue-rotate(180deg) brightness(.95) contrast(.9); }
            }
            * { box-sizing: border-box; }
            body { margin: 0; background: var(--paper); color: var(--ink); font: 16px/1.5 Overpass, 'Segoe UI', Roboto, Helvetica, Arial, sans-serif; }
            .wrap { max-width: 860px; margin: 0 auto; padding: 0 16px; }
            .hero { background: {{Ink}}; color: #fff; border-bottom: 4px solid {{Trail}}; padding: 28px 0 24px; }
            .brand { margin: 0 0 6px; font-weight: 600; letter-spacing: .3px; color: {{Trail}}; font-size: 14px; }
            h1 { margin: 0; font-size: clamp(28px, 6vw, 40px); line-height: 1.15; font-weight: 800; }
            .meta, .people, .description { margin: 8px 0 0; color: #D7E2DE; }
            .description { white-space: pre-line; }
            main { padding-bottom: 8px; }
            section { margin-top: 28px; }
            h2 { font-size: 22px; font-weight: 800; margin: 0 0 12px; }
            h3 { font-size: 20px; margin: 2px 0 8px; font-weight: 800; }
            .lead { font-size: 18px; margin-top: 28px; }
            .muted { color: var(--muted); margin: 0; }
            #map { height: min(60vh, 420px); border-radius: 12px; border: 1px solid var(--contour); background: var(--surface); }
            .pin span { display: flex; align-items: center; justify-content: center; width: 26px; height: 26px; border-radius: 50%; color: #fff; font: 700 13px/1 Overpass, sans-serif; border: 2px solid {{Trail}}; box-shadow: 0 1px 3px rgba(0,0,0,.3); }
            .card, .day { background: var(--surface); border: 1px solid var(--contour); border-radius: 12px; padding: 16px; }
            .day { margin-bottom: 16px; border-left: 4px solid var(--day); }
            .day-label { margin: 0; color: var(--teal); font-weight: 600; display: flex; align-items: center; gap: 8px; }
            .dot { width: 10px; height: 10px; border-radius: 50%; background: var(--day); flex: none; }
            .notes { display: block; color: var(--muted); white-space: pre-line; margin: 4px 0 0; }
            .memories { display: block; color: var(--muted); font-size: 14px; margin-top: 2px; }
            .memories .check { color: var(--teal); font-weight: 700; }
            .memories .stars { color: {{Trail}}; letter-spacing: 1px; }
            .comment { display: block; font-size: 14px; font-style: italic; margin-top: 2px; }
            .by { font-style: normal; color: var(--muted); }
            .diary { margin-top: 12px; padding-top: 8px; border-top: 1px dashed var(--contour); }
            .diary-title { margin: 0 0 4px; font-weight: 600; color: var(--teal); }
            .entry { margin: 6px 0 0; white-space: pre-line; }
            .entry .by { display: block; font-size: 13px; }
            .stops { list-style: none; margin: 8px 0 0; padding: 0; }
            .stop { display: grid; grid-template-columns: 56px 26px 1fr; gap: 10px; align-items: start; padding: 8px 0; }
            .time { font-weight: 600; font-variant-numeric: tabular-nums; padding-top: 2px; }
            .num { width: 26px; height: 26px; border-radius: 50%; background: var(--ink-fill); color: #fff; display: flex; align-items: center; justify-content: center; font-weight: 700; font-size: 13px; border: 2px solid {{Trail}}; }
            .name { color: var(--ink); font-weight: 600; font-size: 18px; text-decoration: none; }
            .name:hover { text-decoration: underline; }
            .address { display: block; color: var(--muted); font-size: 14px; }
            .transfer { margin: 8px 0 0; padding: 6px 10px; border-left: 3px solid {{Trail}}; background: var(--paper); font-weight: 600; }
            .leg { margin-left: 79px; padding: 2px 0 2px 12px; border-left: 2px dashed var(--contour); color: var(--muted); font-size: 14px; }
            .photos { display: grid; grid-template-columns: repeat(auto-fill, minmax(110px, 1fr)); gap: 6px; margin-top: 12px; }
            .photos a { position: relative; display: block; aspect-ratio: 1; overflow: hidden; border-radius: 8px; background: var(--contour); }
            .photos img { width: 100%; height: 100%; object-fit: cover; display: block; }
            .photos a.video::after { content: '▶'; position: absolute; inset: auto 6px 6px auto; width: 26px; height: 26px; border-radius: 50%; background: rgba(18,52,59,.8); color: #fff; font-size: 12px; display: flex; align-items: center; justify-content: center; }
            .total { font-size: 34px; font-weight: 800; margin: 0; }
            .categories { list-style: none; padding: 0; margin: 14px 0 0; }
            .categories li { display: grid; grid-template-columns: minmax(110px, 1fr) 2fr auto; gap: 12px; align-items: center; padding: 4px 0; }
            .bar { height: 8px; background: var(--paper); border-radius: 4px; overflow: hidden; }
            .bar i { display: block; height: 100%; background: var(--teal); border-radius: 4px; }
            .amount { font-variant-numeric: tabular-nums; text-align: right; }
            footer { color: var(--muted); font-size: 14px; padding-top: 16px; padding-bottom: 32px; }
            footer p { margin: 4px 0; }
            .languages { display: flex; gap: 14px; }
            .languages a { color: var(--teal); }
            .languages span { font-weight: 600; }
            @media (max-width: 480px) {
              .stop { grid-template-columns: 46px 26px 1fr; gap: 8px; }
              .leg { margin-left: 64px; }
              .categories li { grid-template-columns: 1fr auto; }
              .categories .bar { grid-column: 1 / -1; grid-row: 2; }
            }
            </style>
            </head>
            <body>
            {{body}}
            {{map ?? ""}}
            </body>
            </html>
            """;
    }

    private static string DateRange(DateOnly start, DateOnly end, MemoryTexts t)
    {
        var c = t.Culture;
        if (start == end)
            return start.ToString("d MMMM yyyy", c);
        if (start.Year != end.Year)
            return $"{start.ToString("d MMM yyyy", c)} – {end.ToString("d MMM yyyy", c)}";
        if (start.Month != end.Month)
            return $"{start.ToString("d MMMM", c)} – {end.ToString("d MMMM yyyy", c)}";
        return $"{start.Day}–{end.ToString("d MMMM yyyy", c)}";
    }

    private static string FirstName(string displayName) =>
        displayName.Trim().Split(' ', StringSplitOptions.RemoveEmptyEntries).FirstOrDefault() ?? displayName;

    private static string OsmUrl(double lat, double lon)
    {
        var la = lat.ToString("0.######", CultureInfo.InvariantCulture);
        var lo = lon.ToString("0.######", CultureInfo.InvariantCulture);
        return $"https://www.openstreetmap.org/?mlat={la}&mlon={lo}#map=17/{la}/{lo}";
    }
}
