using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Trips;

/// <summary>Luogo di partenza o di arrivo di uno spostamento (stazione, aeroporto, porto…).</summary>
public record TransferPointDto(string Name, double Latitude, double Longitude, string? Address);

/// <summary>
/// Spostamento lungo. Date e orari ("HH:mm") sono locali del luogo, nel fuso indicato accanto;
/// <see cref="DepartureAt"/> e <see cref="ArrivalAt"/> sono gli stessi istanti con lo scarto dall'UTC.
/// <see cref="PassengerIds"/> vuoto = tutti i partecipanti.
/// </summary>
public record TransferDto(
    Guid Id,
    TransferKind Kind,
    TransferPointDto From,
    TransferPointDto To,
    DateOnly DepartureDate,
    string DepartureTime,
    string DepartureTimeZone,
    DateOnly ArrivalDate,
    string ArrivalTime,
    string ArrivalTimeZone,
    DateTimeOffset DepartureAt,
    DateTimeOffset ArrivalAt,
    int DurationMinutes,
    int CheckInMinutes,
    int ExitMinutes,
    string? Carrier,
    string? Number,
    string? BookingCode,
    string? Seats,
    string? Notes,
    List<Guid> PassengerIds);

public record TransferPointInput(string? Name, double? Latitude, double? Longitude, string? Address);

/// <summary>
/// Orari locali "HH:mm"; i fusi si ricavano dalle coordinate. <see cref="Id"/> scelto dall'app, per creare lo
/// spostamento anche offline senza doppioni quando la coda viene ripetuta.
/// </summary>
public record TransferInput(
    Guid? Id,
    TransferKind? Kind,
    TransferPointInput? From,
    TransferPointInput? To,
    DateOnly? DepartureDate,
    string? DepartureTime,
    DateOnly? ArrivalDate,
    string? ArrivalTime,
    string? Carrier,
    string? Number,
    string? BookingCode,
    string? Seats,
    string? Notes,
    List<Guid>? PassengerIds,
    long? BaseVersion = null);

/// <summary>
/// Spostamento in una giornata: minuti dalla mezzanotte della giornata nell'ora locale di ciascun luogo
/// (negativi = giorno prima). <see cref="Arrival"/>: si arriva in questa giornata, altrimenti si parte.
/// </summary>
public record DayTransferDto(Guid TransferId, bool Arrival, int DepartureMinute, int ArrivalMinute);

public static class TransferMappings
{
    public static TransferDto ToDto(this Transfer t) => new(
        t.Id,
        t.Kind,
        new TransferPointDto(t.FromName, t.FromLocation.Y, t.FromLocation.X, t.FromAddress),
        new TransferPointDto(t.ToName, t.ToLocation.Y, t.ToLocation.X, t.ToAddress),
        t.DepartureDate,
        Times.Format(t.DepartureTime),
        t.DepartureTimeZone,
        t.ArrivalDate,
        Times.Format(t.ArrivalTime),
        t.ArrivalTimeZone,
        t.DepartureAt,
        t.ArrivalAt,
        t.DurationMinutes,
        t.Kind.CheckInMinutes(),
        t.Kind.ExitMinutes(),
        t.Carrier,
        t.Number,
        t.BookingCode,
        t.Seats,
        t.Notes,
        t.PassengerIds);
}
