using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Tests.Trips;

/// <summary>Calcolo degli orari di uno spostamento, senza database: durate delle tratte libere fisse per tipo.</summary>
public class JourneyScheduleTests
{
    private static readonly TimeSpan Rome = TimeSpan.FromHours(2);

    private static DateTimeOffset At(int hour, int minute, int day = 10) => new(2027, 4, day, hour, minute, 0, Rome);

    private static readonly Guid Anna = Guid.NewGuid();
    private static readonly Guid Bruno = Guid.NewGuid();

    /// <summary>Auto 40 min, taxi 25, a piedi 15, treno regionale libero 50.</summary>
    private static ValueTask<int> Duration(ScheduleLeg leg, DateTimeOffset at, bool arriveBy) => ValueTask.FromResult(leg.Kind switch
    {
        JourneyLegKind.Car => 40,
        JourneyLegKind.Taxi => 25,
        JourneyLegKind.Walk => 15,
        _ => 50,
    });

    private static ScheduleLeg Free(JourneyLegKind kind, params Guid[] passengers) => new(Guid.NewGuid(), kind, passengers);

    private static ScheduleLeg Stop(JourneyLegKind kind, int minutes) => new(Guid.NewGuid(), kind, [], Duration: minutes);

    private static ScheduleLeg Flight(DateTimeOffset departure, DateTimeOffset arrival, Guid[]? passengers = null, int exit = 30) =>
        new(Guid.NewGuid(), JourneyLegKind.Flight, passengers ?? [], departure, arrival, Advance: 120, Exit: exit, MinConnection: 60);

    [Fact]
    public async Task BeforeTheFlight_Backward_AfterIt_Forward_StationStopsInsideTheMargins()
    {
        // Auto fino al parcheggio, navetta compresa nella sosta (10 + 15), controlli, volo 13:40–15:05, ritiro bagagli, taxi.
        var car = Free(JourneyLegKind.Car);
        var parking = Stop(JourneyLegKind.ParkingDrop, 25);
        var security = Stop(JourneyLegKind.Security, 30);
        var flight = Flight(At(13, 40), At(15, 5), exit: 45);
        var baggage = Stop(JourneyLegKind.BaggageClaim, 20);
        var taxi = Free(JourneyLegKind.Taxi);

        var plan = (await JourneySchedule.ComputeAsync([car, parking, security, flight, baggage, taxi], At(9, 0), Duration))!;

        // In aeroporto entro le 11:40 (2 ore prima): i controlli stanno dentro l'anticipo.
        Assert.Equal((At(11, 40), At(12, 10)), (plan.Leg(security.Id).Departure, plan.Leg(security.Id).Arrival));
        Assert.Equal((At(11, 15), At(11, 40)), (plan.Leg(parking.Id).Departure, plan.Leg(parking.Id).Arrival));
        Assert.Equal((At(10, 35), ScheduleDirection.Backward), (plan.Leg(car.Id).Departure, plan.Leg(car.Id).Direction));
        // Uscita 45 minuti (bagaglio da stiva), di cui 20 di ritiro bagagli.
        Assert.Equal(At(15, 25), plan.Leg(baggage.Id).Arrival);
        Assert.Equal((At(15, 50), ScheduleDirection.Forward), (plan.Leg(taxi.Id).Departure, plan.Leg(taxi.Id).Direction));
        Assert.Equal((At(10, 35), At(16, 15)), (plan.LeaveBy, plan.Ready));
        Assert.True(plan.Anchored);
        Assert.Null(plan.MeetingLegId);
        Assert.All(plan.Legs, l => Assert.Equal(0, l.LateMinutes));
    }

    [Fact]
    public async Task TightConnection_IsReported()
    {
        var first = Flight(At(9, 0), At(10, 30));
        var second = Flight(At(11, 15), At(13, 0));

        var plan = (await JourneySchedule.ComputeAsync([first, second], At(8, 0), Duration))!;

        var connection = plan.Leg(second.Id);
        Assert.Equal(45, connection.ConnectionMinutes);
        Assert.True(connection.ShortConnection);
        Assert.Equal(15, connection.LateMinutes);
        Assert.Equal(At(7, 0), plan.LeaveBy);
    }

    [Fact]
    public async Task PersonalLegs_MeetAtTheFirstCommonLeg()
    {
        // Anna in auto da casa, Bruno a piedi; poi il volo insieme e il taxi.
        var annaCar = Free(JourneyLegKind.Car, Anna);
        var brunoWalk = Free(JourneyLegKind.Walk, Bruno);
        var flight = Flight(At(13, 40), At(15, 5));
        var taxi = Free(JourneyLegKind.Taxi);

        var plan = (await JourneySchedule.ComputeAsync([annaCar, brunoWalk, flight, taxi], At(9, 0), Duration))!;

        Assert.Equal(flight.Id, plan.MeetingLegId);
        Assert.Equal(At(11, 40), plan.MeetingAt);
        Assert.Equal(At(11, 0), plan.Leg(annaCar.Id).Departure);
        Assert.Equal(At(11, 25), plan.Leg(brunoWalk.Id).Departure);
        Assert.Equal(At(11, 0), plan.For(Anna)!.LeaveBy);
        Assert.Equal(At(11, 25), plan.For(Bruno)!.LeaveBy);
        // Il gruppo parte dal ritrovo.
        Assert.Equal((flight.Id, At(11, 40)), (plan.OriginLegId, plan.LeaveBy));
        Assert.Equal(At(15, 35), plan.Leg(taxi.Id).Departure);
    }

    [Fact]
    public async Task ChosenMeetingTime_MovesThePersonalLegs()
    {
        var annaCar = Free(JourneyLegKind.Car, Anna);
        var flight = Flight(At(13, 40), At(15, 5));

        var plan = (await JourneySchedule.ComputeAsync([annaCar, flight], At(9, 0), Duration, meetingTime: At(11, 0)))!;

        Assert.Equal(At(11, 0), plan.MeetingAt);
        Assert.Equal((At(10, 20), At(11, 0)), (plan.Leg(annaCar.Id).Departure, plan.Leg(annaCar.Id).Arrival));
    }

    [Fact]
    public async Task DifferentFlights_SharedTaxiWaitsForTheLast()
    {
        var annaFlight = Flight(At(10, 0), At(12, 0), [Anna]);
        var brunoFlight = Flight(At(11, 0), At(13, 30), [Bruno]);
        var taxi = Free(JourneyLegKind.Taxi);

        var plan = (await JourneySchedule.ComputeAsync([annaFlight, brunoFlight, taxi], At(8, 0), Duration))!;

        Assert.Equal(At(14, 0), plan.Leg(taxi.Id).Departure);
        Assert.Equal(At(14, 25), plan.For(Anna)!.Arrival);
        Assert.Equal(taxi.Id, plan.DestinationLegId);
    }

    [Fact]
    public async Task WithoutTickets_GoesForwardFromTheStart()
    {
        var car = Free(JourneyLegKind.Car);
        var walk = Free(JourneyLegKind.Walk);

        var plan = (await JourneySchedule.ComputeAsync([car, walk], At(14, 0), Duration))!;

        Assert.False(plan.Anchored);
        Assert.Equal((At(14, 0), At(14, 55)), (plan.Departure, plan.Arrival));
        Assert.All(plan.Legs, l => Assert.Equal(ScheduleDirection.Forward, l.Direction));
    }

    [Fact]
    public async Task FixedDeparture_TooLateForTheTrain_IsLate()
    {
        // Partenza fissa alle 8:00 in auto (40 min), treno alle 8:45 con 10 minuti di anticipo: 5 minuti tardi.
        var car = new ScheduleLeg(Guid.NewGuid(), JourneyLegKind.Car, [], At(8, 0));
        var train = new ScheduleLeg(Guid.NewGuid(), JourneyLegKind.Train, [], At(8, 45), At(11, 0), Advance: 10, MinConnection: 10);

        var plan = (await JourneySchedule.ComputeAsync([car, train], At(7, 0), Duration))!;

        Assert.Equal(ScheduleDirection.Fixed, plan.Leg(car.Id).Direction);
        Assert.Equal(5, plan.Leg(train.Id).LateMinutes);
    }

    [Fact]
    public async Task Delay_IsAlreadyInTheTicketTimes()
    {
        // Il ritardo lo applica la tratta (FixedDeparture/FixedArrival): qui il volo parte 30 minuti dopo.
        var taxi = Free(JourneyLegKind.Taxi);
        var flight = Flight(At(14, 10), At(15, 35));

        var plan = (await JourneySchedule.ComputeAsync([taxi, flight], At(9, 0), Duration))!;

        Assert.Equal(At(11, 45), plan.Leg(taxi.Id).Departure);
    }

    [Fact]
    public void Leg_AppliesTheDelayToBothTimes()
    {
        var leg = new JourneyLeg
        {
            Kind = JourneyLegKind.Train,
            FromName = "A",
            ToName = "B",
            FromTimeZone = "Europe/Madrid",
            ToTimeZone = "Europe/Madrid",
            DepartureDate = new DateOnly(2027, 4, 10),
            DepartureTime = new TimeOnly(8, 0),
            ArrivalDate = new DateOnly(2027, 4, 10),
            ArrivalTime = new TimeOnly(10, 30),
            DelayMinutes = 20,
        };
        Assert.Equal(At(8, 20), leg.FixedDeparture);
        Assert.Equal(At(10, 50), leg.FixedArrival);
    }

    [Fact]
    public void Defaults_LongHaulFlightsAndBaggage()
    {
        var d = JourneyDefaults.Standard;
        Assert.Equal((120, 180, 10, 45), (d.Advance(JourneyLegKind.Flight, false), d.Advance(JourneyLegKind.Flight, true), d.Advance(JourneyLegKind.Train, false),
            d.Advance(JourneyLegKind.Ferry, false)));
        Assert.Equal((30, 45, 0, 20), (d.Exit(JourneyLegKind.Flight, false), d.Exit(JourneyLegKind.Flight, true), d.Exit(JourneyLegKind.Train, false),
            d.Exit(JourneyLegKind.Ferry, false)));
        Assert.Equal((60, 10, 0), (d.Connection(JourneyLegKind.Flight), d.Connection(JourneyLegKind.Train), d.Connection(JourneyLegKind.Taxi)));
        Assert.False((d with { Shuttle = 601 }).IsValid());
    }
}
