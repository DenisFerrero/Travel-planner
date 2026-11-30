using QuestPDF.Drawing;
using QuestPDF.Fluent;
using QuestPDF.Helpers;
using QuestPDF.Infrastructure;
using TravelPlanner.Application.Exports;
using TravelPlanner.Application.Trips;

namespace TravelPlanner.Infrastructure.Exports;

/// <summary>
/// Programma del viaggio in A4: intestazione con date e partecipanti, una sezione per giornata (orari, tratte, avvisi,
/// note) e l'elenco dei pernottamenti. Font Overpass incluso nell'assembly, come nell'app.
/// </summary>
public class QuestPdfTripRenderer : ITripPdfRenderer
{
    private const string Font = "Overpass";
    private static readonly Color Ink = Color.FromHex("#12343B");
    private static readonly Color Muted = Color.FromHex("#55696D");
    private static readonly Color Contour = Color.FromHex("#B9CBC4");
    private static readonly Color Paper = Color.FromHex("#EEF2EF");
    private static readonly Color Trail = Color.FromHex("#F2B134");
    private static readonly Color Attention = Color.FromHex("#8C5E14");

    static QuestPdfTripRenderer()
    {
        // Licenza Community: gratuita per uso personale e per organizzazioni piccole. I font di sistema sono ignorati
        // (predefinito): il PDF è uguale su Windows e nel container.
        QuestPDF.Settings.License = LicenseType.Community;
        var assembly = typeof(QuestPdfTripRenderer).Assembly;
        foreach (var name in assembly.GetManifestResourceNames().Where(n => n.EndsWith(".ttf", StringComparison.Ordinal)))
        {
            using var stream = assembly.GetManifestResourceStream(name)!;
            FontManager.RegisterFontFromStream(stream);
        }
    }

    public byte[] Render(TripDto trip, ExportTexts texts, DateTimeOffset now) =>
        Document.Create(document => document.Page(page =>
        {
            page.Size(PageSizes.A4);
            page.Margin(40);
            page.PageColor(Colors.White);
            page.DefaultTextStyle(style => style.FontFamily(Font).FontSize(10).FontColor(Ink).LineHeight(1.25f));

            page.Header().PaddingBottom(14).Column(header =>
            {
                header.Item().Text(trip.Name).FontSize(22).ExtraBold();
                header.Item().Text($"{texts.ShortDate(trip.StartDate)} – {texts.ShortDate(trip.EndDate)}").FontSize(11).FontColor(Muted);
                if (!string.IsNullOrWhiteSpace(trip.Description))
                    header.Item().PaddingTop(4).Text(trip.Description.Trim());
                if (trip.Members.Count > 0)
                    header.Item().PaddingTop(4).Text(text =>
                    {
                        text.Span($"{texts.Participants}: ").SemiBold();
                        text.Span(string.Join(", ", trip.Members.Select(m => m.DisplayName)));
                    });
                header.Item().PaddingTop(10).LineHorizontal(2).LineColor(Trail);
            });

            page.Content().Column(content =>
            {
                content.Spacing(16);
                var number = 0;
                foreach (var day in trip.Days)
                    content.Item().Element(c => Day(c, day, ++number, texts));
                if (trip.Lodgings.Count > 0)
                    content.Item().Element(c => Lodgings(c, trip, texts));
            });

            page.Footer().Row(row =>
            {
                row.RelativeItem().Text(texts.GeneratedOn(texts.ShortDate(DateOnly.FromDateTime(now.UtcDateTime)))).FontSize(8).FontColor(Muted);
                row.RelativeItem().AlignRight().Text(text =>
                {
                    text.DefaultTextStyle(style => style.FontSize(8).FontColor(Muted));
                    text.Span($"{texts.Page} ");
                    text.CurrentPageNumber();
                    text.Span($" {texts.Of} ");
                    text.TotalPages();
                });
            });
        })).GeneratePdf();

    private static void Day(IContainer container, TripDayDto day, int number, ExportTexts texts) => container.Column(column =>
    {
        column.Item().Background(Paper).Padding(6).Text(text =>
        {
            text.Span($"{texts.Day} {number}{Dot}").ExtraBold();
            text.Span(texts.LongDate(day.Date)).SemiBold();
            if (!string.IsNullOrWhiteSpace(day.Title))
                text.Span($"{Dot}{day.Title}");
        });
        if (!string.IsNullOrWhiteSpace(day.Notes))
            column.Item().PaddingTop(4).Text(day.Notes.Trim()).FontColor(Muted);

        column.Item().PaddingTop(4).Table(table =>
        {
            table.ColumnsDefinition(columns =>
            {
                columns.ConstantColumn(78);
                columns.RelativeColumn();
            });

            if (day.Stops.Count == 0)
            {
                table.Cell().ColumnSpan(2).PaddingVertical(4).Text(texts.NoStops).FontColor(Muted);
                return;
            }
            if (day.Start is { } start)
                Anchor(table, ExportTexts.Clock(start.Minute), $"{texts.Start}{Dot}{start.Name}");
            foreach (var stop in day.Stops)
            {
                if (stop.Leg is { } leg)
                    Leg(table, Spaced(texts.Leg(leg)));
                table.Cell().BorderTop(0.5f).BorderColor(Contour).PaddingVertical(4)
                    .Text($"{ExportTexts.ClockWithDays(stop.ArrivalMinute)}–{ExportTexts.ClockWithDays(stop.DepartureMinute)}").SemiBold();
                table.Cell().BorderTop(0.5f).BorderColor(Contour).PaddingVertical(4).Column(cell =>
                {
                    cell.Item().Text(stop.Name).SemiBold();
                    if (!string.IsNullOrWhiteSpace(stop.Address))
                        cell.Item().Text(stop.Address).FontSize(9).FontColor(Muted);
                    var warnings = new List<string>();
                    if (stop.LateMinutes > 0)
                        warnings.Add(texts.Late(stop.LateMinutes));
                    if (stop.Opening is { Status: not "open" })
                        warnings.Add(stop.Opening.Hours is { } hours ? $"{texts.Closed} ({hours})" : texts.Closed);
                    if (stop.WaitMinutes > 0)
                        warnings.Add(texts.Wait(stop.WaitMinutes));
                    if (warnings.Count > 0)
                        cell.Item().Text(string.Join(Dot, warnings)).FontSize(9).FontColor(Attention);
                    if (!string.IsNullOrWhiteSpace(stop.Notes))
                        cell.Item().Text(stop.Notes.Trim()).FontSize(9);
                });
            }
            if (day.End is { } end)
            {
                if (end.Leg is { } leg)
                    Leg(table, Spaced(texts.Leg(leg)));
                Anchor(table, ExportTexts.ClockWithDays(end.Minute), $"{texts.End}{Dot}{end.Name}");
            }
        });
    });

    /// <summary>Separatore: il punto mediano di Overpass resta attaccato alla parola che segue.</summary>
    private const string Dot = " – ";

    private static string Spaced(string text) => text.Replace(" · ", Dot);

    private static void Anchor(TableDescriptor table, string time, string label)
    {
        table.Cell().BorderTop(0.5f).BorderColor(Contour).PaddingVertical(4).Text(time).FontColor(Muted);
        table.Cell().BorderTop(0.5f).BorderColor(Contour).PaddingVertical(4).Text(label).FontColor(Muted);
    }

    private static void Leg(TableDescriptor table, string text)
    {
        table.Cell();
        table.Cell().PaddingBottom(2).PaddingLeft(10).BorderLeft(2).BorderColor(Trail).PaddingLeft(6).Text(text).FontSize(8.5f).FontColor(Muted);
    }

    private static void Lodgings(IContainer container, TripDto trip, ExportTexts texts) => container.Column(column =>
    {
        column.Item().Background(Paper).Padding(6).Text(texts.Lodgings).ExtraBold();
        foreach (var lodging in trip.Lodgings.OrderBy(l => l.CheckIn))
            column.Item().BorderBottom(0.5f).BorderColor(Contour).PaddingVertical(4).Column(cell =>
            {
                cell.Item().Text(text =>
                {
                    text.Span(lodging.Name).SemiBold();
                    text.Span($"  {texts.ShortDate(lodging.CheckIn)} – {texts.ShortDate(lodging.CheckOut)}{Dot}{texts.Nights(lodging.Nights)}").FontColor(Muted);
                });
                if (!string.IsNullOrWhiteSpace(lodging.Address))
                    cell.Item().Text(lodging.Address).FontSize(9).FontColor(Muted);
                if (!string.IsNullOrWhiteSpace(lodging.Notes))
                    cell.Item().Text(lodging.Notes.Trim()).FontSize(9);
            });
    });
}
