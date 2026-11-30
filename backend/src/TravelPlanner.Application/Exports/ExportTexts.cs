using System.Globalization;
using TravelPlanner.Application.Memories;
using TravelPlanner.Application.Routing;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Exports;

/// <summary>Testi dei file esportati, in italiano, inglese o spagnolo secondo la lingua di chi li chiede.</summary>
public sealed class ExportTexts
{
    public static readonly ExportTexts Italian = new("it", new CultureInfo("it-IT"))
    {
        Program = "Programma",
        Day = "Giorno",
        Lodgings = "Pernottamenti",
        Participants = "Partecipanti",
        Start = "Partenza",
        End = "Arrivo",
        Nights = n => n == 1 ? "1 notte" : $"{n} notti",
        Stay = "Pernottamento",
        NoStops = "Nessuna tappa in programma.",
        Wait = m => $"attesa {m} min",
        Late = m => $"in ritardo di {m} min sull'orario fisso",
        Closed = "chiuso in quell'orario",
        Estimated = "stima",
        Notes = "Note",
        GeneratedOn = d => $"Creato il {d}",
        Page = "Pagina",
        Of = "di",
        Todo = "Da fare",
        Packing = "Bagagli",
        ForEveryone = "per ognuno",
        Assignee = n => $"se ne occupa {n}",
        DoneBy = n => $"fatto da {n}",
        Due = d => $"entro {d}",
        Budget = "Budget previsto",
        PlannedPerPerson = (a, n) => $"{a} a persona, {n} persone",
        SpentOf = (s, p) => $"Speso {s} di {p}",
        Left = a => $"restano {a}",
        Over = a => $"sforato di {a}",
    };

    public static readonly ExportTexts English = new("en", new CultureInfo("en-GB"))
    {
        Program = "Itinerary",
        Day = "Day",
        Lodgings = "Accommodation",
        Participants = "Participants",
        Start = "Start",
        End = "End",
        Nights = n => n == 1 ? "1 night" : $"{n} nights",
        Stay = "Stay",
        NoStops = "No stops planned.",
        Wait = m => $"{m} min wait",
        Late = m => $"{m} min late for the fixed time",
        Closed = "closed at that time",
        Estimated = "estimate",
        Notes = "Notes",
        GeneratedOn = d => $"Created on {d}",
        Page = "Page",
        Of = "of",
        Todo = "To do",
        Packing = "Packing",
        ForEveryone = "for everyone",
        Assignee = n => $"{n} is on it",
        DoneBy = n => $"done by {n}",
        Due = d => $"by {d}",
        Budget = "Planned budget",
        PlannedPerPerson = (a, n) => $"{a} per person, {n} people",
        SpentOf = (s, p) => $"Spent {s} of {p}",
        Left = a => $"{a} left",
        Over = a => $"over by {a}",
    };

    public static readonly ExportTexts Spanish = new("es", new CultureInfo("es-ES"))
    {
        Program = "Programa",
        Day = "Día",
        Lodgings = "Alojamientos",
        Participants = "Participantes",
        Start = "Salida",
        End = "Llegada",
        Nights = n => n == 1 ? "1 noche" : $"{n} noches",
        Stay = "Alojamiento",
        NoStops = "Ninguna parada prevista.",
        Wait = m => $"espera de {m} min",
        Late = m => $"{m} min tarde respecto a la hora fija",
        Closed = "cerrado a esa hora",
        Estimated = "estimación",
        Notes = "Notas",
        GeneratedOn = d => $"Creado el {d}",
        Page = "Página",
        Of = "de",
        Todo = "Por hacer",
        Packing = "Equipaje",
        ForEveryone = "para cada uno",
        Assignee = n => $"se encarga {n}",
        DoneBy = n => $"hecho por {n}",
        Due = d => $"antes del {d}",
        Budget = "Presupuesto previsto",
        PlannedPerPerson = (a, n) => $"{a} por persona, {n} personas",
        SpentOf = (s, p) => $"Gastado {s} de {p}",
        Left = a => $"quedan {a}",
        Over = a => $"excedido en {a}",
    };

    private ExportTexts(string language, CultureInfo culture) => (Language, Culture) = (language, culture);

    public static ExportTexts For(string? language) => language switch
    {
        "en" => English,
        "es" => Spanish,
        _ => Italian,
    };

    public string Language { get; }

    public CultureInfo Culture { get; }

    public required string Program { get; init; }
    public required string Day { get; init; }
    public required string Lodgings { get; init; }
    public required string Participants { get; init; }
    public required string Start { get; init; }
    public required string End { get; init; }
    public required Func<int, string> Nights { get; init; }
    public required string Stay { get; init; }
    public required string NoStops { get; init; }
    public required Func<int, string> Wait { get; init; }
    public required Func<int, string> Late { get; init; }
    public required string Closed { get; init; }
    public required string Estimated { get; init; }
    public required string Notes { get; init; }
    public required Func<string, string> GeneratedOn { get; init; }
    public required string Page { get; init; }
    public required string Of { get; init; }
    public required string Todo { get; init; }
    public required string Packing { get; init; }
    public required string ForEveryone { get; init; }
    public required Func<string, string> Assignee { get; init; }
    public required Func<string, string> DoneBy { get; init; }
    public required Func<string, string> Due { get; init; }
    public required string Budget { get; init; }
    public required Func<string, int, string> PlannedPerPerson { get; init; }
    public required Func<string, string, string> SpentOf { get; init; }
    public required Func<string, string> Left { get; init; }
    public required Func<string, string> Over { get; init; }

    /// <summary>Importi e categorie come nella pagina ricordo, per avere un solo formato.</summary>
    public string Money(decimal amount, string currency) => MemoryTexts.For(Language).Money(amount, currency);

    public string Category(ExpenseCategory category) => MemoryTexts.For(Language).Category(category);

    public string Mode(TravelMode mode) => (Language, mode) switch
    {
        ("en", TravelMode.Walk) => "Walk",
        ("en", TravelMode.Bike) => "Bike",
        ("en", TravelMode.Car) => "Car",
        ("en", TravelMode.Transit) => "Public transport",
        ("es", TravelMode.Walk) => "A pie",
        ("es", TravelMode.Bike) => "En bici",
        ("es", TravelMode.Car) => "En coche",
        ("es", TravelMode.Transit) => "Transporte público",
        (_, TravelMode.Walk) => "A piedi",
        (_, TravelMode.Bike) => "In bici",
        (_, TravelMode.Car) => "In auto",
        _ => "Mezzi pubblici",
    };

    /// <summary>Tratta in una riga, es. "Mezzi pubblici · 25 min · 4,2 km · 4, M1".</summary>
    public string Leg(LegDto leg)
    {
        var parts = new List<string> { Mode(leg.Mode), Duration(leg.DurationMinutes) };
        if (leg.DistanceMeters > 0)
            parts.Add(Distance(leg.DistanceMeters));
        if (leg.Steps?.Where(s => s.Line is not null).Select(s => s.Line!).ToList() is { Count: > 0 } lines)
            parts.Add(string.Join(", ", lines));
        var text = string.Join(" · ", parts);
        return leg.Source == "estimate" ? $"{text} ({Estimated})" : text;
    }

    /// <summary>Data lunga, es. "lunedì 2 giugno 2027".</summary>
    public string LongDate(DateOnly date) => date.ToString("dddd d MMMM yyyy", Culture);

    public string ShortDate(DateOnly date) => date.ToString("d MMM yyyy", Culture);

    /// <summary>Minuti dalla mezzanotte come "HH:mm" (oltre le 24 si riparte da 00:00).</summary>
    public static string Clock(int minute) => $"{minute / 60 % 24:00}:{minute % 60:00}";

    /// <summary>Come <see cref="Clock"/>, con i giorni dopo quello della giornata: "10:32 (+3)".</summary>
    public static string ClockWithDays(int minute) => minute >= 1440 ? $"{Clock(minute)} (+{minute / 1440})" : Clock(minute);

    public string Duration(int minutes) => minutes < 60
        ? $"{minutes} min"
        : minutes % 60 == 0 ? $"{minutes / 60} h" : $"{minutes / 60} h {minutes % 60} min";

    public string Distance(int meters) => meters < 1000
        ? $"{meters} m"
        : (meters / 1000.0).ToString(meters < 10_000 ? "0.0" : "0", Culture) + " km";
}
