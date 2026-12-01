using NetTopologySuite.Geometries;

namespace TravelPlanner.Domain.Trips;

/// <summary>Mezzo di uno spostamento tra città.</summary>
public enum TransferKind
{
    Flight,
    Train,
    Ferry,
    Bus,
    Other,
}

/// <summary>
/// Spostamento lungo tra due luoghi (volo, treno, traghetto, bus). Partenza e arrivo sono nell'ora locale del
/// rispettivo luogo, con il suo fuso: un volo Roma–Lisbona parte alle 18:00 di Roma e arriva alle 19:35 di Lisbona.
/// I fusi si ricavano dalle coordinate.
/// </summary>
public class Transfer
{
    /// <summary>Durata massima: oltre non è uno spostamento ma un pezzo di viaggio.</summary>
    public const int MaxHours = 72;

    public const int MaxPerTrip = 100;

    public Guid Id { get; set; } = Guid.CreateVersion7();

    public Guid TripId { get; set; }

    public TransferKind Kind { get; set; }

    public required string FromName { get; set; }

    /// <summary>Coordinate WGS84 (SRID 4326): X = longitudine, Y = latitudine.</summary>
    public required Point FromLocation { get; set; }

    public string? FromAddress { get; set; }

    public required string ToName { get; set; }

    public required Point ToLocation { get; set; }

    public string? ToAddress { get; set; }

    public DateOnly DepartureDate { get; set; }

    public TimeOnly DepartureTime { get; set; }

    /// <summary>Fuso IANA del luogo di partenza.</summary>
    public string DepartureTimeZone { get; set; } = "Europe/Rome";

    public DateOnly ArrivalDate { get; set; }

    public TimeOnly ArrivalTime { get; set; }

    public string ArrivalTimeZone { get; set; } = "Europe/Rome";

    /// <summary>Compagnia, es. "ITA Airways" o "Trenitalia".</summary>
    public string? Carrier { get; set; }

    /// <summary>Numero del volo o del treno, es. "AZ 1234" o "FR 9531".</summary>
    public string? Number { get; set; }

    public string? BookingCode { get; set; }

    /// <summary>Posti, carrozza, cabina…</summary>
    public string? Seats { get; set; }

    public string? Notes { get; set; }

    /// <summary>Chi viaggia con questo spostamento; vuoto = tutti i partecipanti.</summary>
    public List<Guid> PassengerIds { get; set; } = [];

    public DateTimeOffset DepartureAt => Zoned(DepartureDate, DepartureTime, DepartureTimeZone);

    public DateTimeOffset ArrivalAt => Zoned(ArrivalDate, ArrivalTime, ArrivalTimeZone);

    /// <summary>Durata reale, anche tra fusi diversi.</summary>
    public int DurationMinutes => (int)(ArrivalAt - DepartureAt).TotalMinutes;

    /// <summary>Data e ora locali di un fuso come istante; un'ora che non esiste (cambio dell'ora legale) slitta avanti.</summary>
    public static DateTimeOffset Zoned(DateOnly date, TimeOnly time, string timeZone)
    {
        var zone = TimeZoneInfo.TryFindSystemTimeZoneById(timeZone, out var z) ? z : TimeZoneInfo.Utc;
        var local = date.ToDateTime(time, DateTimeKind.Unspecified);
        if (zone.IsInvalidTime(local))
            local = local.AddHours(1);
        return new DateTimeOffset(local, zone.GetUtcOffset(local));
    }
}

public static class TransferKinds
{
    /// <summary>Quanto prima della partenza conviene essere sul posto (controlli, imbarco, auto sul traghetto).</summary>
    public static int CheckInMinutes(this TransferKind kind) => kind switch
    {
        TransferKind.Flight => 120,
        TransferKind.Ferry => 45,
        TransferKind.Train or TransferKind.Bus => 10,
        _ => 0,
    };

    /// <summary>Quanto dopo l'arrivo si è liberi di ripartire (bagagli, sbarco).</summary>
    public static int ExitMinutes(this TransferKind kind) => kind switch
    {
        TransferKind.Flight => 30,
        TransferKind.Ferry => 20,
        _ => 0,
    };
}

/// <summary>
/// Spostamento visto da una giornata: partenza e arrivo in minuti dalla mezzanotte della giornata, ciascuno nell'ora
/// locale del proprio luogo (negativi = giorno prima, oltre 1440 = giorno dopo), come gli orari del programma, che
/// sono sempre quelli del posto in cui si è. <see cref="Arrival"/>: si arriva in questa giornata (in alto nel
/// programma); altrimenti si parte (in fondo).
/// </summary>
public record DayTransfer(Transfer Transfer, bool Arrival, int DepartureMinute, int ArrivalMinute);

/// <summary>
/// Spostamenti di una giornata. Con partenza e arrivo automatici la giornata in cui si arriva parte dal luogo
/// d'arrivo (non prima di essere usciti, <see cref="EarliestStart"/>), quella in cui si parte finisce al luogo di
/// partenza, dove si deve essere entro <see cref="LatestEnd"/>.
/// </summary>
public sealed record DayTransferPlan(IReadOnlyList<DayTransfer> Transfers, DayTransfer? Inbound, DayTransfer? Outbound)
{
    public static readonly DayTransferPlan None = new([], null, null);

    public int? EarliestStart => Inbound is { } i ? i.ArrivalMinute + i.Transfer.Kind.ExitMinutes() : null;

    public int? LatestEnd => Outbound is { } o ? o.DepartureMinute - o.Transfer.Kind.CheckInMinutes() : null;

    /// <summary>La partenza della giornata è il luogo d'arrivo dello spostamento.</summary>
    public bool StartsFromTransfer(TripDay day) => Inbound is not null && day.StartAnchor.Kind == AnchorKind.Auto;

    /// <summary>L'arrivo della giornata è il luogo di partenza dello spostamento.</summary>
    public bool EndsAtTransfer(TripDay day) => Outbound is not null && day.EndAnchor.Kind == AnchorKind.Auto;

    /// <summary>Ora da cui si calcolano gli orari: quella scelta, o più tardi se prima non si è ancora arrivati.</summary>
    public TimeOnly StartTime(TripDay day)
    {
        var chosen = day.StartTime.Hour * 60 + day.StartTime.Minute;
        if (!StartsFromTransfer(day) || EarliestStart is not { } earliest || earliest <= chosen)
            return day.StartTime;
        var minute = Math.Min(earliest, 23 * 60 + 59);
        return new TimeOnly(minute / 60, minute % 60);
    }
}

public static class DayTransfers
{
    /// <summary>
    /// Spostamenti che partono o arrivano nella giornata (date locali). Uno spostamento che parte e arriva lo stesso
    /// giorno conta come arrivo se parte prima dell'ora d'inizio della giornata (es. volo alle 7, giornata dalle 9
    /// nella città d'arrivo), altrimenti come partenza (la giornata finisce lì).
    /// </summary>
    public static DayTransferPlan For(TripDay day, IReadOnlyList<Transfer> transfers)
    {
        if (transfers.Count == 0)
            return DayTransferPlan.None;
        var start = day.StartTime.Hour * 60 + day.StartTime.Minute;
        var list = new List<DayTransfer>();
        foreach (var t in transfers.OrderBy(t => t.DepartureAt))
        {
            var departsToday = t.DepartureDate == day.Date;
            var arrivesToday = t.ArrivalDate == day.Date;
            if (!departsToday && !arrivesToday)
                continue;
            var departure = Minute(t.DepartureDate, t.DepartureTime, day.Date);
            list.Add(new DayTransfer(t, arrivesToday && (!departsToday || departure < start), departure, Minute(t.ArrivalDate, t.ArrivalTime, day.Date)));
        }
        if (list.Count == 0)
            return DayTransferPlan.None;
        return new DayTransferPlan(
            list,
            list.Where(t => t.Arrival).MaxBy(t => t.ArrivalMinute),
            list.Where(t => !t.Arrival).MinBy(t => t.DepartureMinute));
    }

    private static int Minute(DateOnly date, TimeOnly time, DateOnly day) => (date.DayNumber - day.DayNumber) * 1440 + time.Hour * 60 + time.Minute;
}
