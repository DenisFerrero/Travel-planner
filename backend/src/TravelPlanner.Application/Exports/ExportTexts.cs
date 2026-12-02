using System.Globalization;
using TravelPlanner.Application.Routing;
using TravelPlanner.Application.Trips;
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
        Visited = "Ci siamo stati",
        Rating = (avg, n) => $"{avg} su 5 ({(n == 1 ? "1 voto" : $"{n} voti")})",
        Transfers = "Spostamenti",
        BeThereBy = c => $"essere lì entro le {c}",
        LateForTransfer = m => $"si arriva {m} min dopo l'ora consigliata",
        Booking = "Prenotazione",
        Seats = "Posti",
        Passengers = "Viaggiano",
        Trip = "Viaggio",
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
        Visited = "We were here",
        Rating = (avg, n) => $"{avg} out of 5 ({(n == 1 ? "1 vote" : $"{n} votes")})",
        Transfers = "Journeys",
        BeThereBy = c => $"be there by {c}",
        LateForTransfer = m => $"arriving {m} min after the recommended time",
        Booking = "Booking",
        Seats = "Seats",
        Passengers = "Travelling",
        Trip = "Trip",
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
        Visited = "Estuvimos aquí",
        Rating = (avg, n) => $"{avg} de 5 ({(n == 1 ? "1 voto" : $"{n} votos")})",
        Transfers = "Desplazamientos",
        BeThereBy = c => $"estar allí antes de las {c}",
        LateForTransfer = m => $"se llega {m} min después de la hora aconsejada",
        Booking = "Reserva",
        Seats = "Asientos",
        Passengers = "Viajan",
        Trip = "Viaje",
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
    public required string Visited { get; init; }
    public required Func<string, int, string> Rating { get; init; }

    /// <summary>Media dei voti, es. "4,5 su 5 (3 voti)".</summary>
    public string Stars(double average, int count) => Rating(average.ToString("0.0", Culture), count);

    /// <summary>"Ci siamo stati" e media dei voti di una tappa, se ci sono (null altrimenti).</summary>
    public string? Memories(StopDto stop, IReadOnlyCollection<int> ratings)
    {
        var parts = new List<string>();
        if (stop.Visit is not null)
            parts.Add(Visited);
        if (ratings.Count > 0)
            parts.Add(Stars(ratings.Average(), ratings.Count));
        return parts.Count == 0 ? null : string.Join(" – ", parts);
    }
    public required string Transfers { get; init; }
    public required Func<string, string> BeThereBy { get; init; }
    public required Func<int, string> LateForTransfer { get; init; }
    public required string Booking { get; init; }
    public required string Seats { get; init; }
    public required string Passengers { get; init; }

    public required string Trip { get; init; }

    public string Kind(TransferKind kind) => (Language, kind) switch
    {
        ("en", TransferKind.Flight) => "Flight",
        ("en", TransferKind.Train) => "Train",
        ("en", TransferKind.Ferry) => "Ferry",
        ("en", TransferKind.Bus) => "Bus",
        ("en", _) => "Journey",
        ("es", TransferKind.Flight) => "Vuelo",
        ("es", TransferKind.Train) => "Tren",
        ("es", TransferKind.Ferry) => "Ferry",
        ("es", TransferKind.Bus) => "Autobús",
        ("es", _) => "Desplazamiento",
        (_, TransferKind.Flight) => "Volo",
        (_, TransferKind.Train) => "Treno",
        (_, TransferKind.Ferry) => "Traghetto",
        (_, TransferKind.Bus) => "Bus",
        _ => "Spostamento",
    };

    /// <summary>Spostamento in una riga, es. "Volo AZ 1234 · Roma Fiumicino → Lisbona".</summary>
    public string Route(TransferDto transfer) =>
        $"{Kind(transfer.Kind)}{(transfer.Number is { } n ? " " + n : "")} · {transfer.From.Name} → {transfer.To.Name}";

    /// <summary>
    /// Orari locali, es. "18:00 → 19:35 (+1)"; con fusi diversi anche la differenza dall'UTC di ciascun luogo:
    /// "18:00 (UTC+1) → 19:35 (UTC+0)".
    /// </summary>
    public string Schedule(TransferDto transfer)
    {
        var days = transfer.ArrivalDate.DayNumber - transfer.DepartureDate.DayNumber;
        var arrival = days > 0 ? $"{transfer.ArrivalTime} (+{days})" : transfer.ArrivalTime;
        if (transfer.DepartureAt.Offset == transfer.ArrivalAt.Offset)
            return $"{transfer.DepartureTime} → {arrival}";
        return $"{transfer.DepartureTime} ({Offset(transfer.DepartureAt.Offset)}) → {arrival} ({Offset(transfer.ArrivalAt.Offset)})";
    }

    private static string Offset(TimeSpan offset) =>
        "UTC" + (offset < TimeSpan.Zero ? "−" : "+") + (offset.Minutes == 0 ? $"{Math.Abs(offset.Hours)}" : $"{Math.Abs(offset.Hours)}:{Math.Abs(offset.Minutes):00}");

    private static readonly Dictionary<string, string> Symbols = new() { ["EUR"] = "€", ["GBP"] = "£", ["USD"] = "$", ["JPY"] = "¥" };

    /// <summary>"1.234,50 €" in italiano e spagnolo, "€1,234.50" in inglese; "120,00 CHF" / "CHF 120.00".</summary>
    public string Money(decimal amount, string currency)
    {
        var number = amount.ToString("N2", Culture);
        var symbol = Symbols.GetValueOrDefault(currency, currency);
        if (Language != "en")
            return $"{number} {symbol}";
        return symbol.Length == 1 ? $"{symbol}{number}" : $"{symbol} {number}";
    }

    public string Category(ExpenseCategory category) => (Language, category) switch
    {
        ("en", ExpenseCategory.Lodging) => "Accommodation",
        ("en", ExpenseCategory.Transport) => "Transport",
        ("en", ExpenseCategory.Food) => "Food",
        ("en", ExpenseCategory.Tickets) => "Tickets and visits",
        ("en", ExpenseCategory.Shopping) => "Shopping",
        ("en", _) => "Other",
        ("es", ExpenseCategory.Lodging) => "Alojamiento",
        ("es", ExpenseCategory.Transport) => "Transporte",
        ("es", ExpenseCategory.Food) => "Comida",
        ("es", ExpenseCategory.Tickets) => "Entradas y visitas",
        ("es", ExpenseCategory.Shopping) => "Compras",
        ("es", _) => "Otros",
        (_, ExpenseCategory.Lodging) => "Alloggio",
        (_, ExpenseCategory.Transport) => "Trasporti",
        (_, ExpenseCategory.Food) => "Cibo",
        (_, ExpenseCategory.Tickets) => "Biglietti e visite",
        (_, ExpenseCategory.Shopping) => "Acquisti",
        _ => "Altro",
    };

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
