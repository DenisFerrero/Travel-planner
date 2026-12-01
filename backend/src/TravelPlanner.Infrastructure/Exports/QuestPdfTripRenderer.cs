using QuestPDF.Drawing;
using QuestPDF.Fluent;
using QuestPDF.Helpers;
using QuestPDF.Infrastructure;
using TravelPlanner.Application.Exports;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Infrastructure.Exports;

/// <summary>
/// Programma del viaggio in A4: intestazione con date e partecipanti, una sezione per giornata (orari, tratte, avvisi,
/// note), i pernottamenti, le liste (da fare, bagagli) e il budget previsto. Font Overpass incluso nell'assembly,
/// come nell'app.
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
                var transfers = trip.Transfers.ToDictionary(t => t.Id);
                var ratings = (trip.Reviews ?? []).ToLookup(r => r.StopId, r => r.Rating);
                foreach (var day in trip.Days)
                    content.Item().Element(c => Day(c, day, ++number, transfers, ratings, texts));
                if (trip.Transfers.Count > 0)
                    content.Item().Element(c => Transfers(c, trip, texts));
                if (trip.Lodgings.Count > 0)
                    content.Item().Element(c => Lodgings(c, trip, texts));
                foreach (var (kind, title) in new[] { (ChecklistKind.Todo, texts.Todo), (ChecklistKind.Packing, texts.Packing) })
                    if (trip.Checklist.Where(i => i.Kind == kind).OrderBy(i => i.Position).ToList() is { Count: > 0 } items)
                        content.Item().Element(c => Checklist(c, title, items, trip.Members.Count, texts));
                if (trip.Budget is { } budget)
                    content.Item().Element(c => Budget(c, trip, budget, texts));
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

    private static void Day(IContainer container, TripDayDto day, int number, Dictionary<Guid, TransferDto> transfers, ILookup<Guid, int> ratings,
        ExportTexts texts) => container.Column(column =>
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

            var dayTransfers = (day.Transfers ?? []).Where(t => transfers.ContainsKey(t.TransferId)).ToList();
            foreach (var t in dayTransfers.Where(t => t.Arrival))
                Transfer(table, ExportTexts.Clock(t.ArrivalMinute), texts.Route(transfers[t.TransferId]), null);
            if (day.Stops.Count == 0)
            {
                table.Cell().ColumnSpan(2).PaddingVertical(4).Text(texts.NoStops).FontColor(Muted);
                DepartingTransfers(table, day, dayTransfers, transfers, texts);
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
                    if (texts.Memories(stop, [.. ratings[stop.Id]]) is { } memories)
                        cell.Item().Text(memories).FontSize(9).FontColor(Muted);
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
            DepartingTransfers(table, day, dayTransfers, transfers, texts);
        });
    });

    /// <summary>Spostamenti in partenza: il primo dice entro quando essere lì e avvisa se il programma finisce troppo tardi.</summary>
    private static void DepartingTransfers(TableDescriptor table, TripDayDto day, List<DayTransferDto> dayTransfers, Dictionary<Guid, TransferDto> transfers,
        ExportTexts texts)
    {
        var first = true;
        foreach (var t in dayTransfers.Where(t => !t.Arrival))
        {
            var notes = new List<string>();
            string? warning = null;
            if (first && day.LatestEndMinute is { } latest)
            {
                notes.Add(texts.BeThereBy(ExportTexts.Clock(latest)));
                if (day.End is { } end && end.Minute > latest)
                    warning = texts.LateForTransfer(end.Minute - latest);
            }
            first = false;
            var label = notes.Count > 0 ? $"{texts.Route(transfers[t.TransferId])}{Dot}{string.Join(Dot, notes)}" : texts.Route(transfers[t.TransferId]);
            Transfer(table, ExportTexts.Clock(t.DepartureMinute), label, warning);
        }
    }

    private static void Transfer(TableDescriptor table, string time, string label, string? warning)
    {
        table.Cell().BorderTop(0.5f).BorderColor(Contour).PaddingVertical(4).Text(time).SemiBold();
        table.Cell().BorderTop(0.5f).BorderColor(Contour).PaddingVertical(4).Column(cell =>
        {
            cell.Item().Text(Spaced(label)).SemiBold();
            if (warning is not null)
                cell.Item().Text(warning).FontSize(9).FontColor(Attention);
        });
    }

    /// <summary>Tutti gli spostamenti con i dettagli della prenotazione, da avere a portata di mano.</summary>
    private static void Transfers(IContainer container, TripDto trip, ExportTexts texts) => container.Column(column =>
    {
        column.Item().Background(Paper).Padding(6).Text(texts.Transfers).ExtraBold();
        var members = trip.Members.ToDictionary(m => m.UserId, m => m.DisplayName);
        foreach (var transfer in trip.Transfers)
        {
            column.Item().BorderBottom(0.5f).BorderColor(Contour).PaddingVertical(4).Column(cell =>
            {
                cell.Item().Text(text =>
                {
                    text.Span(Spaced(texts.Route(transfer))).SemiBold();
                    text.Span(Spaced($"  {texts.ShortDate(transfer.DepartureDate)}{Dot}{texts.Schedule(transfer)}{Dot}{texts.Duration(transfer.DurationMinutes)}")).FontColor(Muted);
                });
                var details = new List<string>();
                if (transfer.Carrier is { } carrier)
                    details.Add(carrier);
                if (transfer.BookingCode is { } code)
                    details.Add($"{texts.Booking}: {code}");
                if (transfer.Seats is { } seats)
                    details.Add($"{texts.Seats}: {seats}");
                if (transfer.PassengerIds.Count > 0)
                    details.Add($"{texts.Passengers}: {string.Join(", ", transfer.PassengerIds.Select(id => members.GetValueOrDefault(id)).OfType<string>())}");
                if (details.Count > 0)
                    cell.Item().Text(string.Join(Dot, details)).FontSize(9);
                if (!string.IsNullOrWhiteSpace(transfer.Notes))
                    cell.Item().Text(transfer.Notes.Trim()).FontSize(9);
            });
        }
    });

    /// <summary>Separatore: il punto mediano di Overpass resta attaccato alla parola che segue.</summary>
    private const string Dot = " – ";

    /// <summary>Anche la freccia degli spostamenti, che in Overpass manca.</summary>
    private static string Spaced(string text) => text.Replace(" · ", Dot).Replace("→", "›");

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

    /// <summary>
    /// Una lista con una casella per voce, spuntata se fatta, per usarla anche su carta. Le voci "per ognuno" sono
    /// fatte quando tutti le hanno spuntate e mostrano quanti l'hanno già fatto.
    /// </summary>
    private static void Checklist(IContainer container, string title, List<ChecklistItemDto> items, int members, ExportTexts texts) => container.Column(column =>
    {
        column.Item().Background(Paper).Padding(6).Text(title).ExtraBold();
        foreach (var item in items)
        {
            var done = item.PerPerson ? members > 0 && item.CheckedBy.Count(p => p.IsMember) >= members : item.DoneBy is not null;
            column.Item().BorderBottom(0.5f).BorderColor(Contour).PaddingVertical(4).Row(row =>
            {
                row.ConstantItem(18).PaddingTop(1).Width(10).Height(10).Border(1).BorderColor(done ? Muted : Ink)
                    .Background(done ? Contour : Colors.White);
                row.RelativeItem().Column(cell =>
                {
                    var name = cell.Item().Text(item.Text).SemiBold();
                    if (done)
                        name.FontColor(Muted).Strikethrough();
                    var details = new List<string>();
                    if (item.PerPerson)
                        details.Add($"{texts.ForEveryone} ({item.CheckedBy.Count(p => p.IsMember)}/{members})");
                    else if (item.DoneBy is { } by)
                        details.Add(texts.DoneBy(FirstName(by)));
                    else if (item.Assignee is { } assignee)
                        details.Add(texts.Assignee(FirstName(assignee)));
                    if (item.DueDate is { } due && !done)
                        details.Add(texts.Due(texts.ShortDate(due)));
                    if (details.Count > 0)
                        cell.Item().Text(string.Join(Dot, details)).FontSize(9).FontColor(Muted);
                    if (!string.IsNullOrWhiteSpace(item.Notes))
                        cell.Item().Text(item.Notes.Trim()).FontSize(9);
                });
            });
        }
    });

    /// <summary>Budget previsto e spesa fin qui (senza i rimborsi tra persone), in totale e per categoria.</summary>
    private static void Budget(IContainer container, TripDto trip, TripBudget budget, ExportTexts texts) => container.Column(column =>
    {
        var members = Math.Max(trip.Members.Count, 1);
        var expenses = trip.Expenses.Where(e => e.Category != ExpenseCategory.Settlement).ToList();
        string Money(decimal amount) => texts.Money(amount, trip.Currency);
        string Status(decimal spent, decimal planned) =>
            spent <= planned ? texts.Left(Money(planned - spent)) : texts.Over(Money(spent - planned));

        column.Item().Background(Paper).Padding(6).Text(texts.Budget).ExtraBold();
        if (budget.GroupTotal(members) is { } total)
        {
            var spent = expenses.Sum(e => e.AmountInTripCurrency);
            column.Item().PaddingVertical(4).Text(text =>
            {
                text.Span(texts.SpentOf(Money(spent), Money(total))).SemiBold();
                text.Span($"{Dot}{Status(spent, total)}").FontColor(spent > total ? Attention : Muted);
            });
            if (budget.PerPerson)
                column.Item().Text(texts.PlannedPerPerson(Money(budget.Total ?? budget.Categories.Sum(c => c.Amount)), members)).FontSize(9).FontColor(Muted);
        }
        foreach (var category in budget.Categories)
        {
            var planned = budget.PerPerson ? category.Amount * members : category.Amount;
            var spent = expenses.Where(e => e.Category == category.Category).Sum(e => e.AmountInTripCurrency);
            column.Item().BorderBottom(0.5f).BorderColor(Contour).PaddingVertical(4).Row(row =>
            {
                row.RelativeItem().Text(texts.Category(category.Category)).SemiBold();
                row.AutoItem().Text($"{Money(spent)} / {Money(planned)}");
                row.ConstantItem(130).AlignRight().Text(Status(spent, planned)).FontSize(9).FontColor(spent > planned ? Attention : Muted);
            });
        }
    });

    private static string FirstName(PersonDto person) =>
        person.DisplayName.Trim().Split(' ', StringSplitOptions.RemoveEmptyEntries).FirstOrDefault() ?? person.DisplayName;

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
