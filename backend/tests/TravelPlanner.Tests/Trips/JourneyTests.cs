using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text;
using TravelPlanner.Application.Auth;
using TravelPlanner.Application.Exports;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Trips;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Trips;

/// <summary>Spostamenti porta a porta: viaggio di prova in Spagna (Barcellona, Madrid), servizi di percorso spenti (stime).</summary>
public class JourneyTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static async Task<T> Read<T>(HttpResponseMessage response)
    {
        Assert.True(response.IsSuccessStatusCode, await response.Content.ReadAsStringAsync());
        return (await response.Content.ReadFromJsonAsync<T>(ApiJson.Options))!;
    }

    private static Task<TripDto> Read(HttpResponseMessage response) => Read<TripDto>(response);

    private static readonly object HotelBarcelona = new { name = "Hotel Gòtic", latitude = 41.3830, longitude = 2.1760 };
    private static readonly object ElPrat = new { name = "Barcellona El Prat", latitude = 41.2974, longitude = 2.0833 };
    private static readonly object Barajas = new { name = "Madrid Barajas", latitude = 40.4983, longitude = -3.5676 };
    private static readonly object HotelMadrid = new { name = "Hotel Prado", latitude = 40.4140, longitude = -3.6940 };

    /// <summary>Viaggio dal 10 al 12 aprile 2027 con Bruno (ruolo indicato).</summary>
    private async Task<(HttpClient Owner, UserDto OwnerUser, HttpClient Other, UserDto OtherUser, TripDto Trip)> TripAsync(string role = "Editor")
    {
        var (owner, ownerUser) = await factory.CreateUserAsync();
        var (other, otherUser) = await factory.CreateUserAsync();
        var trip = await Read(await owner.PostAsJsonAsync("/api/trips", new { name = "Spagna", startDate = "2027-04-10", endDate = "2027-04-12", timeZone = "Europe/Madrid" }));
        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = otherUser.Email, role }));
        return (owner, ownerUser, other, otherUser, trip);
    }

    private static object Flight(string departure = "15:00", string arrival = "16:25", string date = "2027-04-11", int? advance = null) => new
    {
        kind = "Flight",
        from = ElPrat,
        to = Barajas,
        departureDate = date,
        departureTime = departure,
        arrivalDate = date,
        arrivalTime = arrival,
        carrier = "Iberia",
        number = "IB 1234",
        bookingCode = "X7K2PQ",
        seats = "12A",
        terminal = "T1",
        advanceMinutes = advance,
    };

    private static object Taxi => new { kind = "Taxi", from = HotelBarcelona, to = ElPrat };

    private static object Transit => new { kind = "Transit", from = Barajas, to = HotelMadrid };

    private static Task<HttpResponseMessage> Create(HttpClient client, TripDto trip, params object[] legs) =>
        client.PostAsJsonAsync($"/api/trips/{trip.Id}/journeys", new { id = Guid.NewGuid(), legs });

    private static int Minute(string hhmm) => int.Parse(hhmm[..2]) * 60 + int.Parse(hhmm[3..]);

    private async Task LodgingsAsync(HttpClient client, TripDto trip)
    {
        await Read(await client.PostAsJsonAsync($"/api/trips/{trip.Id}/lodgings", new { name = "Hotel Gòtic", latitude = 41.3830, longitude = 2.1760, checkIn = "2027-04-10", nights = 1 }));
        await Read(await client.PostAsJsonAsync($"/api/trips/{trip.Id}/lodgings", new { name = "Hotel Prado", latitude = 40.4140, longitude = -3.6940, checkIn = "2027-04-11", nights = 2 }));
    }

    [Fact]
    public async Task TaxiFlightAndTransit_DoorToDoor_InTheDay()
    {
        var (owner, _, _, _, trip) = await TripAsync();
        await LodgingsAsync(owner, trip);
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[1].Id}/stops", new { name = "Sagrada Família", latitude = 41.4036, longitude = 2.1744, durationMinutes = 60 }));

        trip = await Read(await Create(owner, trip, Taxi, Flight(), Transit));

        var journey = Assert.Single(trip.Journeys);
        Assert.True(journey.Anchored);
        var (taxi, flight, transit) = (journey.Legs[0], journey.Legs[1], journey.Legs[2]);
        // In aeroporto 2 ore prima del volo: il taxi arriva alle 13:00 e parte il più tardi possibile.
        Assert.Equal(("13:00", ScheduleDirection.Backward), (taxi.Arrival!.Time, taxi.Direction));
        Assert.Equal((120, 30), (flight.Advance, flight.Exit));
        Assert.Equal(("Europe/Madrid", "15:00"), (flight.Departure!.TimeZone, flight.Departure.Time));
        // All'arrivo 30 minuti per uscire, poi i mezzi fino all'hotel.
        Assert.Equal("16:55", transit.Departure!.Time);
        Assert.Equal((taxi.Departure!.Time, "Hotel Gòtic", "Hotel Prado"), (journey.LeaveBy!.Time, journey.Origin!.Name, journey.Destination!.Name));
        Assert.Equal(new DateOnly(2027, 4, 11), journey.Date);

        var day = trip.Days[1];
        var block = Assert.Single(day.Journeys!);
        Assert.Equal((1, false, false, false), (block.Position, block.Inbound, block.Continues, block.Placed));
        // Dalla Sagrada Família all'hotel, in tempo per il taxi.
        Assert.NotNull(block.ApproachLeg);
        Assert.Equal(0, block.LateMinutes);
        Assert.True(block.ApproachArrivalMinute <= block.LeaveByMinute);
        // La sera si arriva all'hotel di Madrid con l'ultima tratta: niente tratta in più.
        Assert.Equal(("Hotel Prado", block.ReadyMinute), (day.End!.Name, day.End.Minute));
        Assert.Null(day.End.Leg);
        Assert.Empty(trip.Days[0].Journeys!);
        Assert.Empty(trip.Days[2].Journeys!);
    }

    [Fact]
    public async Task StopsBefore_FinishLate_AndTheBlockMovesBetweenTheStops()
    {
        var (owner, _, _, _, trip) = await TripAsync();
        var dayId = trip.Days[1].Id;
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{dayId}/stops", new { name = "Museu Picasso", latitude = 41.3852, longitude = 2.1809, durationMinutes = 360 }));
        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{dayId}/stops", new { name = "Museo del Prado", latitude = 40.4138, longitude = -3.6921, durationMinutes = 90 }));
        trip = await Read(await Create(owner, trip, Taxi, Flight()));
        var journey = trip.Journeys[0];
        var block = trip.Days[1].Journeys![0];
        // Tutte e due le tappe prima del volo: si arriva in hotel ben dopo l'ora del taxi.
        Assert.Equal(2, block.Position);
        Assert.True(block.LateMinutes > 0);

        var picasso = trip.Days[1].Stops[0];
        trip = await Read(await owner.PutAsJsonAsync($"/api/trips/{trip.Id}/journeys/{journey.Id}/placement", new { dayId, afterStopId = picasso.Id }));
        block = trip.Days[1].Journeys![0];
        Assert.Equal((1, true), (block.Position, block.Placed));
        // Il Prado viene dopo l'arrivo a Madrid, partendo dall'hotel.
        var prado = trip.Days[1].Stops[1];
        Assert.True(prado.ArrivalMinute >= block.ReadyMinute);
        Assert.NotNull(prado.Leg);

        // Eliminata la tappa dopo cui stava, il blocco resta in cima.
        trip = await Read(await owner.DeleteAsync($"/api/trips/{trip.Id}/stops/{picasso.Id}"));
        block = trip.Days[1].Journeys![0];
        Assert.Equal((0, true), (block.Position, block.Placed));

        // Solo nella giornata della partenza; senza giornata si torna alla posizione predefinita.
        var wrong = await owner.PutAsJsonAsync($"/api/trips/{trip.Id}/journeys/{journey.Id}/placement", new { dayId = trip.Days[2].Id });
        Assert.Equal(HttpStatusCode.BadRequest, wrong.StatusCode);
        trip = await Read(await owner.PutAsJsonAsync($"/api/trips/{trip.Id}/journeys/{journey.Id}/placement", new { dayId = (Guid?)null }));
        Assert.Equal((1, false), (trip.Days[1].Journeys![0].Position, trip.Days[1].Journeys![0].Placed));
    }

    [Fact]
    public async Task MorningTrain_OpensTheFirstDay_ThatStartsWhereItArrives()
    {
        var (owner, _, _, _, trip) = await TripAsync();
        await LodgingsAsync(owner, trip);
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/stops", new { name = "Sagrada Família", latitude = 41.4036, longitude = 2.1744 }));

        trip = await Read(await Create(owner, trip,
            new { kind = "Train", from = new { name = "Madrid Atocha", latitude = 40.4065, longitude = -3.6895 }, to = new { name = "Barcelona Sants", latitude = 41.3793, longitude = 2.1404 },
                departureDate = "2027-04-10", departureTime = "06:00", arrivalDate = "2027-04-10", arrivalTime = "08:45" },
            new { kind = "Taxi", from = new { name = "Barcelona Sants", latitude = 41.3793, longitude = 2.1404 }, to = HotelBarcelona, durationMinutes = 20 }));

        var day = trip.Days[0];
        var block = Assert.Single(day.Journeys!);
        Assert.Equal((0, false), (block.Position, block.Inbound));
        // Nessun alloggio la notte prima: niente tratta per arrivare in stazione; la giornata comincia dall'hotel alle 9:05.
        Assert.Null(block.ApproachLeg);
        Assert.Equal((trip.Journeys[0].Id, "Hotel Gòtic", 9 * 60 + 5), (day.Start!.JourneyId, day.Start.Name, day.Start.Minute));
        Assert.True(day.Stops[0].ArrivalMinute > 9 * 60 + 5);
    }

    [Fact]
    public async Task AfternoonFlight_OnADayWithoutStops_DoesNotOpenTheDay()
    {
        var (owner, _, _, _, trip) = await TripAsync();
        await LodgingsAsync(owner, trip);

        trip = await Read(await Create(owner, trip, Taxi, Flight()));

        var day = trip.Days[1];
        Assert.Equal((0, false), (day.Journeys![0].Position, day.Journeys[0].Placed));
        // La giornata comincia dall'hotel di Barcellona (si esce per il taxi), non dall'arrivo a Madrid.
        Assert.Null(day.EarliestStartMinute);
        Assert.Equal(("Hotel Gòtic", (Guid?)null), (day.Start!.Name, day.Start.JourneyId));
        Assert.Equal("Europe/Madrid", day.TimeZone);
    }

    [Fact]
    public async Task NightTrain_EndsOneDay_AndStartsTheNext()
    {
        var (owner, _, _, _, trip) = await TripAsync();
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[2].Id}/stops", new { name = "Torre Eiffel", latitude = 48.8584, longitude = 2.2945 }));

        trip = await Read(await Create(owner, trip, new
        {
            kind = "Train",
            from = new { name = "Barcelona Sants", latitude = 41.3793, longitude = 2.1404 },
            to = new { name = "Paris Gare de Lyon", latitude = 48.8443, longitude = 2.3743 },
            departureDate = "2027-04-11",
            departureTime = "20:00",
            arrivalDate = "2027-04-12",
            arrivalTime = "09:30",
        }));

        var journey = trip.Journeys[0];
        Assert.Equal("Europe/Paris", journey.Legs[0].Arrival!.TimeZone);
        Assert.True(Assert.Single(trip.Days[1].Journeys!).Continues);
        Assert.Null(trip.Days[1].End);
        var next = trip.Days[2];
        Assert.True(Assert.Single(next.Journeys!).Inbound);
        Assert.Equal((journey.Id, "Paris Gare de Lyon", 9 * 60 + 30), (next.Start!.JourneyId, next.Start.Name, next.Start.Minute));
        Assert.Equal(9 * 60 + 30, next.EarliestStartMinute);
        Assert.True(next.Stops[0].ArrivalMinute > 9 * 60 + 30);
        Assert.Equal("09:00", next.StartTime);

        trip = await Read(await owner.DeleteAsync($"/api/trips/{trip.Id}/journeys/{journey.Id}"));
        Assert.Null(trip.Days[2].Start);
        Assert.Equal(9 * 60, trip.Days[2].Stops[0].ArrivalMinute);
    }

    [Fact]
    public async Task PersonalLegsFromHome_MeetAtTheFlight_AndHomeStaysPrivate()
    {
        var (anna, annaUser, bruno, brunoUser, trip) = await TripAsync();
        var me = await Read<UserDto>(await anna.PutAsJsonAsync("/api/me/home", new { name = "Casa mia", latitude = 45.0711, longitude = 7.6855, address = "Via Po 1" }));
        Assert.Equal(("Casa mia", "Europe/Rome"), (me.Home!.Name, me.Home.TimeZone));
        Assert.Equal("Casa mia", (await Read<UserDto>(await anna.GetAsync("/api/me"))).Home!.Name);
        Assert.Null((await Read<UserDto>(await bruno.GetAsync("/api/me"))).Home);

        var caselle = new { name = "Torino Caselle", latitude = 45.2008, longitude = 7.6497 };
        trip = await Read(await Create(anna, trip,
            new { kind = "Car", from = new { homeUserId = annaUser.Id }, to = caselle, passengerIds = new[] { annaUser.Id } },
            new { kind = "Transit", from = new { name = "Porta Nuova", latitude = 45.0621, longitude = 7.6787 }, to = caselle, passengerIds = new[] { brunoUser.Id } },
            new { kind = "Flight", from = caselle, to = ElPrat, departureDate = "2027-04-10", departureTime = "10:00", arrivalDate = "2027-04-10", arrivalTime = "11:40" }));

        var response = await bruno.GetAsync($"/api/trips/{trip.Id}");
        var json = await response.Content.ReadAsStringAsync();
        trip = await Read(response);
        var journey = trip.Journeys[0];
        var fromHome = journey.Legs[0];
        Assert.Equal((annaUser.Id, "Casa", (double?)null, (string?)null), (fromHome.From.HomeUserId, fromHome.From.Name, fromHome.From.Latitude, fromHome.From.Address));
        Assert.Empty(fromHome.Route!.Path);
        Assert.Equal(0, fromHome.Route.DistanceMeters);
        Assert.DoesNotContain("7.6855", json);
        Assert.DoesNotContain("Via Po", json);
        // Ritrovo al volo: ognuno arriva a Caselle entro le 8:00 con il suo percorso.
        Assert.Equal((journey.Legs[2].Id, "08:00"), (journey.MeetingLegId, journey.MeetingAt!.Time));
        Assert.Equal("08:00", fromHome.Arrival!.Time);
        Assert.Equal("08:00", journey.Legs[1].Arrival!.Time);
        var annaPlan = journey.People.Single(p => p.UserId == annaUser.Id);
        Assert.Equal((fromHome.Id, fromHome.Departure!.Time), (annaPlan.FirstLegId, annaPlan.LeaveBy.Time));
        Assert.Contains(journey.People, p => p.UserId == brunoUser.Id);

        // La Casa di un altro non si sceglie; si può lasciare quella che c'è già modificando la tratta.
        var url = $"/api/trips/{trip.Id}/journeys/{journey.Id}/legs";
        Assert.Equal(HttpStatusCode.BadRequest, (await bruno.PostAsJsonAsync(url, new { kind = "Taxi", from = new { homeUserId = annaUser.Id }, to = caselle })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await bruno.PostAsJsonAsync(url, new { kind = "Taxi", from = new { homeUserId = brunoUser.Id }, to = caselle })).StatusCode);
        await Read(await bruno.PutAsJsonAsync($"{url}/{fromHome.Id}",
            new { kind = "Car", from = new { homeUserId = annaUser.Id }, to = caselle, passengerIds = new[] { annaUser.Id }, notes = "Parcheggio P2" }));
        var ticketFromHome = await anna.PostAsJsonAsync(url, new { kind = "Train", from = new { homeUserId = annaUser.Id }, to = caselle, departureDate = "2027-04-10",
            departureTime = "06:00", arrivalDate = "2027-04-10", arrivalTime = "07:00" });
        Assert.Equal(HttpStatusCode.BadRequest, ticketFromHome.StatusCode);

        // Senza Casa la tratta resta, con una durata stimata.
        Assert.Null((await Read<UserDto>(await anna.DeleteAsync("/api/me/home"))).Home);
        trip = await Read(await anna.GetAsync($"/api/trips/{trip.Id}"));
        Assert.Equal(JourneyPlanner.UnknownLegMinutes, trip.Journeys[0].Legs[0].ScheduledMinutes);
    }

    [Fact]
    public async Task Permissions_Retries_Conflicts_AndValidation()
    {
        var (owner, _, viewer, _, trip) = await TripAsync("Viewer");
        Assert.Equal(HttpStatusCode.Forbidden, (await Create(viewer, trip, Taxi)).StatusCode);
        var (stranger, strangerUser) = await factory.CreateUserAsync();
        Assert.Equal(HttpStatusCode.NotFound, (await Create(stranger, trip, Taxi)).StatusCode);

        var id = Guid.NewGuid();
        var body = new { id, title = "Andata", legs = new[] { Flight() } };
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/journeys", body));
        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/journeys", body));
        var journey = Assert.Single(trip.Journeys);
        Assert.Equal((id, "Andata"), (journey.Id, journey.Title));
        var changes = await Read<TripChangesDto>(await owner.GetAsync($"/api/trips/{trip.Id}/changes"));
        Assert.Contains(changes.Changes, c => c.Entity == "journey" && c.EntityId == id);
        Assert.Contains(changes.Changes, c => c.Entity == "day" && c.EntityId == trip.Days[1].Id);

        var (editor, editorUser) = await factory.CreateUserAsync();
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = editorUser.Email, role = "Editor" }));
        var seen = trip.Version;
        var legUrl = $"/api/trips/{trip.Id}/journeys/{id}/legs/{journey.Legs[0].Id}";
        await Read(await owner.PutAsJsonAsync(legUrl, new { kind = "Flight", from = ElPrat, to = Barajas, departureDate = "2027-04-11", departureTime = "15:30",
            arrivalDate = "2027-04-11", arrivalTime = "16:55", baseVersion = seen }));
        var stale = await editor.PutAsJsonAsync(legUrl, new { kind = "Flight", from = ElPrat, to = Barajas, departureDate = "2027-04-11", departureTime = "16:00",
            arrivalDate = "2027-04-11", arrivalTime = "17:25", baseVersion = seen });
        Assert.Equal(HttpStatusCode.Conflict, stale.StatusCode);

        var url = $"/api/trips/{trip.Id}/journeys/{id}/legs";
        Assert.Equal(HttpStatusCode.BadRequest, (await owner.PostAsJsonAsync(url, new { kind = "Taxi", from = Barajas, to = HotelMadrid, passengerIds = new[] { strangerUser.Id } })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await owner.PostAsJsonAsync(url, new { kind = "Car", from = Barajas, to = HotelMadrid, driverId = strangerUser.Id })).StatusCode);
        // Arrivo prima della partenza (orari locali di ciascun luogo) e fuori dalle date del viaggio.
        Assert.Equal(HttpStatusCode.BadRequest, (await owner.PostAsJsonAsync(url, new { kind = "Train", from = Barajas, to = HotelMadrid, departureDate = "2027-04-11",
            departureTime = "18:00", arrivalDate = "2027-04-11", arrivalTime = "17:00" })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await owner.PostAsJsonAsync(url, new { kind = "Train", from = Barajas, to = HotelMadrid, departureDate = "2027-05-11",
            departureTime = "08:00", arrivalDate = "2027-05-11", arrivalTime = "09:00" })).StatusCode);
        // Senza biglietti né partenza fissa serve il giorno.
        var noDate = await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/journeys", new { legs = new[] { new { kind = "Car", from = HotelBarcelona, to = HotelMadrid } } });
        Assert.Equal(HttpStatusCode.BadRequest, noDate.StatusCode);
        Assert.Contains("date", await noDate.Content.ReadAsStringAsync());
    }

    [Fact]
    public async Task LegsAreAddedBeforeAfter_Moved_AndDeleted_WithDriverAndPassengers()
    {
        var (owner, ownerUser, _, otherUser, trip) = await TripAsync();
        trip = await Read(await Create(owner, trip, Flight()));
        var journey = trip.Journeys[0];
        var url = $"/api/trips/{trip.Id}/journeys/{journey.Id}/legs";
        trip = await Read(await owner.PostAsJsonAsync(url, new { kind = "Car", from = HotelBarcelona, to = ElPrat, position = 0, driverId = ownerUser.Id }));
        trip = await Read(await owner.PostAsJsonAsync(url, new { kind = "ParkingDrop", from = ElPrat, position = 1, shuttle = true, durationMinutes = 5 }));
        trip = await Read(await owner.PostAsJsonAsync(url, new { kind = "Walk", from = Barajas, to = HotelMadrid, passengerIds = new[] { otherUser.Id } }));
        journey = trip.Journeys[0];
        Assert.Equal([JourneyLegKind.Car, JourneyLegKind.ParkingDrop, JourneyLegKind.Flight, JourneyLegKind.Walk], journey.Legs.Select(l => l.Kind));
        Assert.Equal(ownerUser.Id, journey.Legs[0].DriverId);
        // Sosta di 5 minuti più 15 di navetta, finita entro l'ora in cui essere in aeroporto.
        Assert.Equal((20, "13:00"), (journey.Legs[1].ScheduledMinutes, journey.Legs[1].Arrival!.Time));
        Assert.Equal(journey.Legs[1].From.Name, journey.Legs[1].To.Name);
        Assert.Equal([otherUser.Id], journey.Legs[3].PassengerIds);

        trip = await Read(await owner.PostAsJsonAsync($"{url}/{journey.Legs[3].Id}/move", new { position = 0 }));
        Assert.Equal(JourneyLegKind.Walk, trip.Journeys[0].Legs[0].Kind);
        trip = await Read(await owner.DeleteAsync($"{url}/{journey.Legs[3].Id}"));
        Assert.Equal(3, trip.Journeys[0].Legs.Count);
        Assert.Equal([0, 1, 2], trip.Journeys[0].Legs.Select(l => l.Position));
    }

    [Fact]
    public async Task TripDefaults_AndLegOverrides_ChangeTheTimes()
    {
        var (owner, _, viewer, _, trip) = await TripAsync("Viewer");
        trip = await Read(await Create(owner, trip, Taxi, Flight()));
        Assert.Equal(120, trip.JourneyDefaults!.FlightAdvance);

        trip = await Read(await owner.PutAsJsonAsync($"/api/trips/{trip.Id}/journey-defaults", new { flightAdvance = 90 }));
        Assert.Equal((90, 90), (trip.JourneyDefaults!.FlightAdvance, trip.Journeys[0].Legs[1].Advance));
        Assert.Equal("13:30", trip.Journeys[0].Legs[0].Arrival!.Time);
        Assert.Equal(HttpStatusCode.BadRequest, (await owner.PutAsJsonAsync($"/api/trips/{trip.Id}/journey-defaults", new { flightAdvance = 700 })).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await viewer.PutAsJsonAsync($"/api/trips/{trip.Id}/journey-defaults", new { flightAdvance = 60 })).StatusCode);

        var flight = trip.Journeys[0].Legs[1];
        trip = await Read(await owner.PutAsJsonAsync($"/api/trips/{trip.Id}/journeys/{trip.Journeys[0].Id}/legs/{flight.Id}", Flight(advance: 45)));
        Assert.Equal("14:15", trip.Journeys[0].Legs[0].Arrival!.Time);

        // Ritardo annunciato sulla tratta: tutto il resto si sposta.
        trip = await Read(await owner.PutAsJsonAsync($"/api/trips/{trip.Id}/journeys/{trip.Journeys[0].Id}/legs/{flight.Id}",
            new { kind = "Flight", from = ElPrat, to = Barajas, departureDate = "2027-04-11", departureTime = "15:00", arrivalDate = "2027-04-11", arrivalTime = "16:25", delayMinutes = 40 }));
        Assert.Equal(("15:40", "17:05"), (trip.Journeys[0].Legs[1].Departure!.Time, trip.Journeys[0].Legs[1].Arrival!.Time));

        trip = await Read(await owner.PutAsJsonAsync($"/api/trips/{trip.Id}/journey-defaults", new { }));
        Assert.Equal(JourneyDefaults.Standard, trip.JourneyDefaults);
    }

    [Fact]
    public async Task CarTrip_WithoutTickets_LeavesAfterTheStops()
    {
        var (owner, _, _, _, trip) = await TripAsync();
        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/stops", new { name = "Sagrada Família", latitude = 41.4036, longitude = 2.1744, durationMinutes = 120 }));
        var stop = trip.Days[0].Stops[0];
        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/journeys", new
        {
            date = "2027-04-10",
            legs = new[] { new { kind = "Car", from = new { name = "Sagrada Família", latitude = 41.4036, longitude = 2.1744 }, to = new { name = "Zaragoza", latitude = 41.6488, longitude = -0.8891 } } },
        }));

        var journey = trip.Journeys[0];
        Assert.False(journey.Anchored);
        var block = trip.Days[0].Journeys![0];
        Assert.Equal(1, block.Position);
        // Si parte da dove finisce la tappa, quando finisce.
        Assert.Null(block.ApproachLeg);
        Assert.Equal(stop.DepartureMinute, block.DepartureMinute);
        Assert.Equal(stop.DepartureMinute, Minute(journey.Departure!.Time));
        Assert.True(block.ArrivalMinute > block.DepartureMinute + 120);
    }

    [Fact]
    public async Task MovingAndCopyingTheTrip_MoveTheJourneys_AndCopiesKeepOnlyTheSharedLegs()
    {
        var (owner, ownerUser, _, _, trip) = await TripAsync();
        await Read<UserDto>(await owner.PutAsJsonAsync("/api/me/home", new { name = "Casa", latitude = 41.39, longitude = 2.15 }));
        trip = await Read(await Create(owner, trip, new { kind = "Taxi", from = new { homeUserId = ownerUser.Id }, to = ElPrat, passengerIds = new[] { ownerUser.Id } }, Flight(), Transit));

        trip = await Read(await owner.PutAsJsonAsync($"/api/trips/{trip.Id}", new { name = trip.Name, startDate = "2027-04-17", endDate = "2027-04-19" }));
        var journey = Assert.Single(trip.Journeys);
        Assert.Equal((new DateOnly(2027, 4, 18), new DateOnly(2027, 4, 18), "15:00"), (journey.Date, journey.Legs[1].DepartureDate, journey.Legs[1].DepartureTime));
        Assert.Equal(journey.Id, Assert.Single(trip.Days[1].Journeys!).JourneyId);

        var copy = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/copy", new { name = "Di nuovo in Spagna", startDate = "2028-04-10" }));
        var copied = Assert.Single(copy.Journeys);
        Assert.Equal([JourneyLegKind.Flight, JourneyLegKind.Transit], copied.Legs.Select(l => l.Kind));
        Assert.Equal((new DateOnly(2028, 4, 11), "IB 1234", (string?)null, (string?)null), (copied.Legs[0].DepartureDate, copied.Legs[0].Number, copied.Legs[0].BookingCode, copied.Legs[0].Seats));
        Assert.Equal(copied.Id, copy.Days[1].Journeys![0].JourneyId);

        // Accorciando il viaggio prima della partenza lo spostamento si toglie, solo confermando.
        Assert.Equal(HttpStatusCode.BadRequest,
            (await owner.PutAsJsonAsync($"/api/trips/{trip.Id}", new { name = trip.Name, startDate = "2027-04-17", endDate = "2027-04-17" })).StatusCode);
        trip = await Read(await owner.PutAsJsonAsync($"/api/trips/{trip.Id}", new { name = trip.Name, startDate = "2027-04-17", endDate = "2027-04-17", confirmRemovedDays = true }));
        Assert.Empty(trip.Journeys);
    }

    [Fact]
    public async Task CalendarAndPdf_HaveTheJourneyDoorToDoor()
    {
        var (owner, _, _, _, trip) = await TripAsync();
        trip = await Read(await Create(owner, trip, Taxi, Flight(), Transit));
        var journey = trip.Journeys[0];
        var link = await owner.PostAsync($"/api/trips/{trip.Id}/export/ics/link", null);
        var url = (await link.Content.ReadFromJsonAsync<ExportLinkDto>(ApiJson.Options))!.Url;

        var ics = (await factory.CreateClient().GetStringAsync(url)).Replace("\r\n ", "");
        var start = journey.LeaveBy!.At.UtcDateTime.ToString("yyyyMMdd'T'HHmmss'Z'");
        Assert.Contains($"UID:{journey.Id:N}@travel-planner\r\nDTSTAMP:", ics);
        Assert.Contains($"DTSTART:{start}\r\n", ics);
        Assert.Contains("SUMMARY:Volo IB 1234 · Barcellona El Prat → Madrid Barajas", ics);
        Assert.Contains("Prenotazione: X7K2PQ", ics);

        var pdfLink = await owner.PostAsync($"/api/trips/{trip.Id}/export/pdf/link", null);
        var pdf = await factory.CreateClient().GetByteArrayAsync((await pdfLink.Content.ReadFromJsonAsync<ExportLinkDto>(ApiJson.Options))!.Url);
        Assert.Equal("%PDF", Encoding.ASCII.GetString(pdf, 0, 4));
    }

    [Fact]
    public async Task Documents_LinkToALeg()
    {
        var (owner, _, _, _, trip) = await TripAsync();
        trip = await Read(await Create(owner, trip, Flight()));
        var leg = trip.Journeys[0].Legs[0];
        var form = new MultipartFormDataContent();
        var file = new ByteArrayContent(Encoding.ASCII.GetBytes("%PDF-1.4\n% carta d'imbarco\n"));
        file.Headers.ContentType = new MediaTypeHeaderValue("application/pdf");
        form.Add(file, "file", "carta-imbarco.pdf");
        form.Add(new StringContent(leg.Id.ToString()), "journeyLegId");
        trip = await Read(await owner.PostAsync($"/api/trips/{trip.Id}/attachments", form));
        Assert.Equal(leg.Id, Assert.Single(trip.Attachments).JourneyLegId);

        trip = await Read(await owner.DeleteAsync($"/api/trips/{trip.Id}/journeys/{trip.Journeys[0].Id}"));
        Assert.Null(Assert.Single(trip.Attachments).JourneyLegId);
    }
}
