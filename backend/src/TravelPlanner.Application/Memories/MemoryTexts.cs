using System.Globalization;
using TravelPlanner.Application.Exports;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Memories;

/// <summary>Testi della pagina ricordo in italiano, inglese o spagnolo. Date, durate e tratte vengono da <see cref="ExportTexts"/>.</summary>
public sealed class MemoryTexts
{
    public static readonly MemoryTexts Italian = new(ExportTexts.For("it"))
    {
        With = names => $"Con {names}",
        And = "e",
        DayCount = n => n == 1 ? "1 giorno" : $"{n} giorni",
        Map = "Mappa",
        Program = "Programma",
        DayNumber = n => $"Giorno {n}",
        Photos = "Foto",
        OtherPhotos = "Altre foto del viaggio",
        Video = "Video",
        Expenses = "Spese",
        TotalSpent = "Spesa totale",
        ExpenseCount = n => n == 1 ? "1 spesa" : $"{n} spese",
        PerPerson = amount => $"{amount} a testa",
        Category = c => c switch
        {
            ExpenseCategory.Lodging => "Alloggio",
            ExpenseCategory.Transport => "Trasporti",
            ExpenseCategory.Food => "Cibo",
            ExpenseCategory.Tickets => "Biglietti e visite",
            ExpenseCategory.Shopping => "Acquisti",
            _ => "Altro",
        },
        OpenInMap = "Apri la posizione in OpenStreetMap",
        Footer = date => $"Pagina ricordo creata con Travel Planner. Il link vale fino al {date}.",
        NotFoundTitle = "Pagina non trovata",
        NotFoundBody = "Il link non esiste o è stato ritirato da chi l'aveva creato.",
        ExpiredTitle = "Il link è scaduto",
        ExpiredBody = "Chiedi a chi te l'ha mandato di crearne uno nuovo.",
        Diary = "Diario",
    };

    public static readonly MemoryTexts English = new(ExportTexts.For("en"))
    {
        With = names => $"With {names}",
        And = "and",
        DayCount = n => n == 1 ? "1 day" : $"{n} days",
        Map = "Map",
        Program = "Itinerary",
        DayNumber = n => $"Day {n}",
        Photos = "Photos",
        OtherPhotos = "More photos from the trip",
        Video = "Video",
        Expenses = "Expenses",
        TotalSpent = "Total spent",
        ExpenseCount = n => n == 1 ? "1 expense" : $"{n} expenses",
        PerPerson = amount => $"{amount} each",
        Category = c => c switch
        {
            ExpenseCategory.Lodging => "Accommodation",
            ExpenseCategory.Transport => "Transport",
            ExpenseCategory.Food => "Food",
            ExpenseCategory.Tickets => "Tickets and visits",
            ExpenseCategory.Shopping => "Shopping",
            _ => "Other",
        },
        OpenInMap = "Open the location in OpenStreetMap",
        Footer = date => $"Trip memories made with Travel Planner. The link works until {date}.",
        NotFoundTitle = "Page not found",
        NotFoundBody = "The link doesn't exist or was withdrawn by whoever created it.",
        ExpiredTitle = "The link has expired",
        ExpiredBody = "Ask whoever sent it to you for a new one.",
        Diary = "Diary",
    };

    public static readonly MemoryTexts Spanish = new(ExportTexts.For("es"))
    {
        With = names => $"Con {names}",
        And = "y",
        DayCount = n => n == 1 ? "1 día" : $"{n} días",
        Map = "Mapa",
        Program = "Itinerario",
        DayNumber = n => $"Día {n}",
        Photos = "Fotos",
        OtherPhotos = "Más fotos del viaje",
        Video = "Vídeo",
        Expenses = "Gastos",
        TotalSpent = "Gasto total",
        ExpenseCount = n => n == 1 ? "1 gasto" : $"{n} gastos",
        PerPerson = amount => $"{amount} por persona",
        Category = c => c switch
        {
            ExpenseCategory.Lodging => "Alojamiento",
            ExpenseCategory.Transport => "Transporte",
            ExpenseCategory.Food => "Comida",
            ExpenseCategory.Tickets => "Entradas y visitas",
            ExpenseCategory.Shopping => "Compras",
            _ => "Otros",
        },
        OpenInMap = "Abrir la ubicación en OpenStreetMap",
        Footer = date => $"Recuerdo del viaje creado con Travel Planner. El enlace vale hasta el {date}.",
        NotFoundTitle = "Página no encontrada",
        NotFoundBody = "El enlace no existe o lo ha retirado quien lo creó.",
        ExpiredTitle = "El enlace ha caducado",
        ExpiredBody = "Pide a quien te lo envió que cree uno nuevo.",
        Diary = "Diario",
    };

    private static readonly Dictionary<string, string> Symbols = new() { ["EUR"] = "€", ["GBP"] = "£", ["USD"] = "$", ["JPY"] = "¥" };

    private MemoryTexts(ExportTexts export) => Export = export;

    /// <summary>Testi nella lingua indicata ("it", "en", "es"); in mancanza, italiano.</summary>
    public static MemoryTexts For(string? language) => language switch
    {
        "en" => English,
        "es" => Spanish,
        _ => Italian,
    };

    public ExportTexts Export { get; }

    public string Language => Export.Language;

    public CultureInfo Culture => Export.Culture;

    public required Func<string, string> With { get; init; }
    public required string And { get; init; }
    public required Func<int, string> DayCount { get; init; }
    public required string Map { get; init; }
    public required string Program { get; init; }
    public required Func<int, string> DayNumber { get; init; }
    public required string Photos { get; init; }
    public required string OtherPhotos { get; init; }
    public required string Video { get; init; }
    public required string Expenses { get; init; }
    public required string TotalSpent { get; init; }
    public required Func<int, string> ExpenseCount { get; init; }
    public required Func<string, string> PerPerson { get; init; }
    public required Func<ExpenseCategory, string> Category { get; init; }
    public required string OpenInMap { get; init; }
    public required Func<string, string> Footer { get; init; }
    public required string NotFoundTitle { get; init; }
    public required string NotFoundBody { get; init; }
    public required string ExpiredTitle { get; init; }
    public required string ExpiredBody { get; init; }
    public required string Diary { get; init; }

    /// <summary>"Anna, Marco e Giulia".</summary>
    public string List(IReadOnlyList<string> names) =>
        names.Count <= 1 ? string.Join("", names) : $"{string.Join(", ", names.Take(names.Count - 1))} {And} {names[^1]}";

    /// <summary>"sabato 10 aprile", con l'iniziale maiuscola.</summary>
    public string DayDate(DateOnly date)
    {
        var text = date.ToString("dddd d MMMM", Culture);
        return char.ToUpper(text[0], Culture) + text[1..];
    }

    /// <summary>"1.234,50 €" in italiano e spagnolo, "€1,234.50" in inglese; "120,00 CHF" / "CHF 120.00".</summary>
    public string Money(decimal amount, string currency)
    {
        var number = amount.ToString("N2", Culture);
        var symbol = Symbols.GetValueOrDefault(currency, currency);
        if (Language != "en")
            return $"{number} {symbol}";
        return symbol.Length == 1 ? $"{symbol}{number}" : $"{symbol} {number}";
    }
}
