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
        Home = "Casa",
        Driver = n => $"guida {n}",
        Meeting = c => $"ritrovo alle {c}",
        ShortConnection = m => $"coincidenza di soli {m} min",
        Terminal = "Terminal",
        Rate = "Tariffa",
        Desk = "Orari",
        ParkedCar = "Auto",
        Level = "piano",
        Spot = "posto",
        Ticket = "ticket",
        TimesToComplete = "orari da completare",
        Baggage = "Bagagli",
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
        Home = "Home",
        Driver = n => $"{n} drives",
        Meeting = c => $"meet at {c}",
        ShortConnection = m => $"only {m} min to connect",
        Terminal = "Terminal",
        Rate = "Rate",
        Desk = "Opening hours",
        ParkedCar = "Car",
        Level = "level",
        Spot = "space",
        Ticket = "ticket",
        TimesToComplete = "times to be added",
        Baggage = "Baggage",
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
        Home = "Casa",
        Driver = n => $"conduce {n}",
        Meeting = c => $"encuentro a las {c}",
        ShortConnection = m => $"conexión de solo {m} min",
        Terminal = "Terminal",
        Rate = "Tarifa",
        Desk = "Horario",
        ParkedCar = "Coche",
        Level = "planta",
        Spot = "plaza",
        Ticket = "tique",
        TimesToComplete = "horarios por completar",
        Baggage = "Equipaje",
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
    public required string Home { get; init; }
    public required Func<string, string> Driver { get; init; }
    public required Func<string, string> Meeting { get; init; }
    public required Func<int, string> ShortConnection { get; init; }
    public required string Terminal { get; init; }
    public required string Rate { get; init; }
    public required string Desk { get; init; }
    public required string ParkedCar { get; init; }
    public required string Level { get; init; }
    public required string Spot { get; init; }
    public required string Ticket { get; init; }
    public required string TimesToComplete { get; init; }
    public required string Baggage { get; init; }

    public string Kind(JourneyLegKind kind) => (Language, kind) switch
    {
        ("en", JourneyLegKind.Flight) => "Flight",
        ("en", JourneyLegKind.Train) => "Train",
        ("en", JourneyLegKind.Ferry) => "Ferry",
        ("en", JourneyLegKind.Bus) => "Bus",
        ("en", JourneyLegKind.Walk) => "On foot",
        ("en", JourneyLegKind.Car) => "Car",
        ("en", JourneyLegKind.Taxi) => "Taxi",
        ("en", JourneyLegKind.Transit) => "Public transport",
        ("en", JourneyLegKind.Bike) => "Bike",
        ("en", JourneyLegKind.Lift) => "Lift",
        ("en", JourneyLegKind.ParkingDrop) => "Park the car",
        ("en", JourneyLegKind.ParkingPickup) => "Pick up the car",
        ("en", JourneyLegKind.RentalPickup) => "Rental pick-up",
        ("en", JourneyLegKind.RentalReturn) => "Rental return",
        ("en", JourneyLegKind.Security) => "Security",
        ("en", JourneyLegKind.BaggageClaim) => "Baggage claim",
        ("en", _) => "Stop",
        ("es", JourneyLegKind.Flight) => "Vuelo",
        ("es", JourneyLegKind.Train) => "Tren",
        ("es", JourneyLegKind.Ferry) => "Ferry",
        ("es", JourneyLegKind.Bus) => "Autobús",
        ("es", JourneyLegKind.Walk) => "A pie",
        ("es", JourneyLegKind.Car) => "Coche",
        ("es", JourneyLegKind.Taxi) => "Taxi",
        ("es", JourneyLegKind.Transit) => "Transporte público",
        ("es", JourneyLegKind.Bike) => "Bici",
        ("es", JourneyLegKind.Lift) => "Nos llevan",
        ("es", JourneyLegKind.ParkingDrop) => "Dejar el coche",
        ("es", JourneyLegKind.ParkingPickup) => "Recoger el coche",
        ("es", JourneyLegKind.RentalPickup) => "Recogida del alquiler",
        ("es", JourneyLegKind.RentalReturn) => "Devolución del alquiler",
        ("es", JourneyLegKind.Security) => "Controles",
        ("es", JourneyLegKind.BaggageClaim) => "Recogida de equipaje",
        ("es", _) => "Parada",
        (_, JourneyLegKind.Flight) => "Volo",
        (_, JourneyLegKind.Train) => "Treno",
        (_, JourneyLegKind.Ferry) => "Traghetto",
        (_, JourneyLegKind.Bus) => "Bus",
        (_, JourneyLegKind.Walk) => "A piedi",
        (_, JourneyLegKind.Car) => "Auto",
        (_, JourneyLegKind.Taxi) => "Taxi",
        (_, JourneyLegKind.Transit) => "Mezzi pubblici",
        (_, JourneyLegKind.Bike) => "Bici",
        (_, JourneyLegKind.Lift) => "Ci accompagnano",
        (_, JourneyLegKind.ParkingDrop) => "Lascia l'auto",
        (_, JourneyLegKind.ParkingPickup) => "Riprendi l'auto",
        (_, JourneyLegKind.RentalPickup) => "Ritiro del noleggio",
        (_, JourneyLegKind.RentalReturn) => "Riconsegna del noleggio",
        (_, JourneyLegKind.Security) => "Controlli",
        (_, JourneyLegKind.BaggageClaim) => "Ritiro bagagli",
        _ => "Sosta",
    };

    /// <summary>Nome di un luogo, "Casa" per la Casa di qualcuno.</summary>
    public string Place(JourneyPointDto point) => point.HomeUserId is null ? point.Name : Home;

    /// <summary>Spostamento in breve: il titolo, oppure "Barcellona → Madrid".</summary>
    public string Title(JourneyDto journey) =>
        journey.Title ?? (journey.Origin is { } o && journey.Destination is { } d ? $"{Place(o)} → {Place(d)}" : Transfers);

    /// <summary>Spostamento in una riga, con il biglietto se ce n'è uno solo: "Volo IB 1234 · Barcellona → Madrid".</summary>
    public string Route(JourneyDto journey)
    {
        var tickets = journey.Legs.Where(l => l.Family == JourneyLegFamily.Ticketed).ToList();
        return tickets.Count == 1 && journey.Title is null ? Route(tickets[0]) : Title(journey);
    }

    /// <summary>Tratta in una riga, es. "Volo AZ 1234 · Roma Fiumicino → Lisbona" o "Lascia l'auto · Parcheggio P1".</summary>
    public string Route(JourneyLegDto leg) => leg.Family == JourneyLegFamily.Stop
        ? $"{Kind(leg.Kind)} · {Place(leg.From)}"
        : $"{Kind(leg.Kind)}{(leg.Number is { } n ? " " + n : "")} · {Place(leg.From)} → {Place(leg.To)}";

    /// <summary>
    /// Orari locali della tratta, es. "18:00 → 19:35 (+1)"; con fusi diversi anche la differenza dall'UTC di ciascun
    /// luogo: "18:00 (UTC+1) → 19:35 (UTC+0)".
    /// </summary>
    public string Schedule(JourneyLegDto leg)
    {
        if (leg.NeedsTimes)
            return TimesToComplete;
        if (leg.Departure is not { } departure || leg.Arrival is not { } arrival)
            return "";
        var days = arrival.Date.DayNumber - departure.Date.DayNumber;
        var end = days > 0 ? $"{arrival.Time} (+{days})" : arrival.Time;
        if (departure.At.Offset == arrival.At.Offset)
            return $"{departure.Time} → {end}";
        return $"{departure.Time} ({Offset(departure.At.Offset)}) → {end} ({Offset(arrival.At.Offset)})";
    }

    /// <summary>Dettagli di una tratta: compagnia, terminal, prenotazione, posti, chi guida, chi la fa.</summary>
    public List<string> Details(JourneyLegDto leg, IReadOnlyDictionary<Guid, string> members)
    {
        var details = new List<string>();
        if (leg.Carrier is { } carrier)
            details.Add(carrier);
        if (leg.Terminal is { } terminal)
            details.Add($"{Terminal} {terminal}");
        if (leg.BookingCode is { } code)
            details.Add($"{Booking}: {code}");
        if (leg.Seats is { } seats)
            details.Add($"{Seats}: {seats}");
        if (leg.BaggageAllowance is { } baggage)
            details.Add($"{Baggage}: {baggage}");
        if (leg.Rate is { } rate)
            details.Add($"{Rate}: {rate}");
        if (leg.OpeningHours is { } hours)
            details.Add($"{Desk}: {hours}");
        var parked = new[] { leg.ParkingLevel is { } l ? $"{Level} {l}" : null, leg.ParkingSpot is { } p ? $"{Spot} {p}" : null,
            leg.ParkingTicket is { } t ? $"{Ticket} {t}" : null, leg.ParkingNote }.OfType<string>().ToList();
        if (parked.Count > 0)
            details.Add($"{ParkedCar}: {string.Join(", ", parked)}");
        if (leg.DriverId is { } driver && members.TryGetValue(driver, out var name))
            details.Add(Driver(name));
        if (leg.PassengerIds.Count > 0)
            details.Add($"{Passengers}: {string.Join(", ", leg.PassengerIds.Select(id => members.GetValueOrDefault(id)).OfType<string>())}");
        if (leg.ShortConnection && leg.ConnectionMinutes is { } connection)
            details.Add(ShortConnection(connection));
        return details;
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
