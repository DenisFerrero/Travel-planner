using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text;
using System.Text.Json;
using TravelPlanner.Application.Auth;
using TravelPlanner.Application.Exports;
using TravelPlanner.Application.Notifications;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Notifications;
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
    public async Task FirstDay_LeavingFromElsewhere_DoesNotStartAtTonightsHotel()
    {
        var (owner, _, _, _, trip) = await TripAsync();
        // Solo l'hotel di Madrid, dalla prima notte: il primo giorno si parte da Barcellona in taxi e volo.
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/lodgings", new { name = "Hotel Prado", latitude = 40.4140, longitude = -3.6940, checkIn = "2027-04-10", nights = 2 }));
        trip = await Read(await Create(owner, trip, Taxi, Flight(date: "2027-04-10")));

        var day = trip.Days[0];
        // La mattina non si è all'hotel di stasera: niente partenza da lì né tratta Madrid → Barcellona prima del taxi.
        Assert.Null(day.Start);
        Assert.Null(Assert.Single(day.Journeys!).ApproachLeg);
        Assert.Equal("Hotel Prado", day.End!.Name);
        // Senza spostamenti, il primo giorno comincia ancora dall'hotel di stasera.
        Assert.Equal("Hotel Prado", trip.Days[1].Start!.Name);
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
    public async Task HomeOfSomeoneElse_CannotBeMeasured_AndItsTimeStays()
    {
        // R2-01: cambiando destinazione o mezzo la durata diceva quanto dista la Casa di Anna. R2-04: salvando una nota
        // Bruno spostava la partenza fissa nel fuso del viaggio.
        var (anna, annaUser, bruno, _, trip) = await TripAsync();
        await Read<UserDto>(await anna.PutAsJsonAsync("/api/me/home", new { name = "Casa", latitude = 40.75, longitude = -73.98 }));
        var home = new { homeUserId = annaUser.Id };
        object Car(object from, object to, string kind = "Car", string? notes = null) =>
            new { kind, from, to, passengerIds = new[] { annaUser.Id }, departureDate = "2027-04-11", departureTime = "06:00", notes };
        trip = await Read(await Create(anna, trip, Car(home, ElPrat), Flight()));
        var leg = trip.Journeys[0].Legs[0];
        Assert.Equal(("06:00", "America/New_York"), (leg.Departure!.Time, leg.Departure.TimeZone));
        var url = $"/api/trips/{trip.Id}/journeys/{trip.Journeys[0].Id}/legs/{leg.Id}";

        foreach (var probe in new[] { Car(home, HotelMadrid), Car(home, ElPrat, "Walk"), Car(HotelBarcelona, ElPrat) })
            Assert.Equal(HttpStatusCode.BadRequest, (await bruno.PutAsJsonAsync(url, probe)).StatusCode);
        trip = await Read(await bruno.PutAsJsonAsync(url, Car(home, ElPrat, notes: "Passa dal casello")));
        leg = trip.Journeys[0].Legs[0];
        Assert.Equal(("Passa dal casello", "06:00", "America/New_York"), (leg.Notes, leg.Departure!.Time, leg.Departure.TimeZone));

        // Anna può; e dopo un trasloco l'ora scritta resta quella.
        trip = await Read(await anna.PutAsJsonAsync(url, Car(home, HotelBarcelona, "Taxi")));
        Assert.Equal("Hotel Gòtic", trip.Journeys[0].Legs[0].To.Name);
        await Read<UserDto>(await anna.PutAsJsonAsync("/api/me/home", new { name = "Casa", latitude = 45.07, longitude = 7.68 }));
        trip = await Read(await bruno.GetAsync($"/api/trips/{trip.Id}"));
        Assert.Equal("06:00", trip.Journeys[0].Legs[0].Departure!.Time);
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)] // elimina l'account
    public async Task LeavingTheTrip_RemovesThePersonFromTheJourneys(bool deleteAccount)
    {
        // R2-03 e R2-13: le tratte di chi usciva restavano, con la sua Casa attuale.
        var (anna, annaUser, bruno, brunoUser, trip) = await TripAsync();
        await Read<UserDto>(await bruno.PutAsJsonAsync("/api/me/home", new { name = "Casa", latitude = 41.45, longitude = 2.2 }));
        var home = new { homeUserId = brunoUser.Id };
        trip = await Read(await Create(bruno, trip,
            new { kind = "Car", from = home, to = ElPrat, passengerIds = new[] { brunoUser.Id } },
            new { kind = "Car", from = home, to = ElPrat, driverId = brunoUser.Id },
            Flight()));
        trip = await Read(await Create(bruno, trip, new { kind = "Car", from = home, to = ElPrat, passengerIds = new[] { brunoUser.Id }, departureDate = "2027-04-10", departureTime = "08:00" }));
        Assert.Equal(2, trip.Journeys.Count);

        var left = deleteAccount
            ? await bruno.PostAsJsonAsync("/api/me/delete", new { confirmation = brunoUser.DisplayName })
            : await bruno.DeleteAsync($"/api/trips/{trip.Id}/members/{brunoUser.Id}");
        Assert.True(left.IsSuccessStatusCode, await left.Content.ReadAsStringAsync());

        trip = await Read(await anna.GetAsync($"/api/trips/{trip.Id}"));
        var journey = Assert.Single(trip.Journeys);
        Assert.Equal(2, journey.Legs.Count);
        var shared = journey.Legs[0];
        Assert.Equal((0, (Guid?)null, JourneyPlanner.UnknownLegMinutes), (shared.PassengerIds.Count, shared.DriverId, shared.ScheduledMinutes));
        Assert.DoesNotContain(trip.Journeys.SelectMany(j => j.Legs), l => l.PassengerIds.Contains(brunoUser.Id));
        // Ora la può sistemare chi resta.
        trip = await Read(await anna.PutAsJsonAsync($"/api/trips/{trip.Id}/journeys/{journey.Id}/legs/{shared.Id}", Taxi));
        Assert.Equal("Hotel Gòtic", trip.Journeys[0].Legs[0].From.Name);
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
    public async Task CarTripIntoTheNextDay_IsTheSame_WhenOnlyThatDayIsRecalculated()
    {
        var (owner, _, _, _, trip) = await TripAsync();
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[0].Id}/stops",
            new { name = "Sagrada Família", latitude = 41.4036, longitude = 2.1744, durationMinutes = 180, fixedTime = "20:00" }));
        await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/days/{trip.Days[1].Id}/stops", new { name = "Museo del Prado", latitude = 40.4138, longitude = -3.6921 }));
        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/journeys", new
        {
            date = "2027-04-10",
            legs = new[] { new { kind = "Car", from = new { name = "Sagrada Família", latitude = 41.4036, longitude = 2.1744 }, to = HotelMadrid } },
        }));
        var journey = trip.Journeys[0];
        Assert.False(journey.Anchored);
        // In auto dopo la visita delle 20: si arriva a Madrid nella notte e la giornata dopo comincia lì.
        var full = trip.Days[1];
        Assert.True(Assert.Single(full.Journeys!).Inbound);
        Assert.Equal(journey.Id, full.Start!.JourneyId);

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

    private static readonly object ParkingDrop = new
    {
        kind = "ParkingDrop", from = new { name = "Parcheggio P3", latitude = 41.3000, longitude = 2.0800 }, shuttle = true, shuttleMinutes = 10,
        bookingCode = "PK-889", rate = "12 € al giorno", openingHours = "24 ore", parkingLevel = "-2", parkingSpot = "B14", parkingTicket = "0042",
        parkingNote = "Vicino all'ascensore blu",
    };

    [Fact]
    public async Task ParkingAndRental_KeepTheDetails_AndThePickupPointsToWhereTheCarWasLeft()
    {
        var (owner, _, _, _, trip) = await TripAsync();
        trip = await Read(await Create(owner, trip, new { kind = "Car", from = HotelBarcelona, to = new { name = "Parcheggio P3", latitude = 41.3000, longitude = 2.0800 } },
            ParkingDrop, Flight(), new { kind = "RentalPickup", from = Barajas, rate = "35 € al giorno", openingHours = "7–23", bookingCode = "AV-1" }));
        var outbound = trip.Journeys[0];
        var (drop, rental) = (outbound.Legs[1], outbound.Legs[3]);
        Assert.Equal(("12 € al giorno", "24 ore", "-2", "B14", "0042", "Vicino all'ascensore blu"),
            (drop.Rate, drop.OpeningHours, drop.ParkingLevel, drop.ParkingSpot, drop.ParkingTicket, drop.ParkingNote));
        Assert.Equal(("35 € al giorno", "7–23", (string?)null), (rental.Rate, rental.OpeningHours, rental.ParkingLevel));
        // Tariffa e "dove ho lasciato l'auto" valgono solo dove servono: su un volo non restano.
        Assert.Null(outbound.Legs[2].Rate);

        // Al ritorno si riprende l'auto e si riconsegna quella a noleggio, rimandando alle soste dell'andata.
        var back = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/journeys", new
        {
            id = Guid.NewGuid(),
            date = "2027-04-12",
            legs = new object[]
            {
                new { kind = "RentalReturn", from = Barajas, pairedLegId = rental.Id },
                new { kind = "ParkingPickup", from = new { name = "Parcheggio P3", latitude = 41.3000, longitude = 2.0800 }, pairedLegId = drop.Id, parkingLevel = "-1" },
            },
        }));
        var inbound = back.Journeys.Single(j => j.Id != outbound.Id);
        Assert.Equal((rental.Id, drop.Id), (inbound.Legs[0].PairedLegId, inbound.Legs[1].PairedLegId));
        Assert.Null(inbound.Legs[1].ParkingLevel);

        // Una sosta di ritorno rimanda solo a una sosta del tipo giusto dello stesso viaggio.
        var url = $"/api/trips/{trip.Id}/journeys/{inbound.Id}/legs";
        Assert.Equal(HttpStatusCode.BadRequest, (await owner.PostAsJsonAsync(url, new { kind = "ParkingPickup", from = Barajas, pairedLegId = rental.Id })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await owner.PostAsJsonAsync(url, new { kind = "ParkingPickup", from = Barajas, pairedLegId = Guid.NewGuid() })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await owner.PostAsJsonAsync(url, new { kind = "ParkingDrop", from = Barajas, rate = new string('x', 201) })).StatusCode);

        // Nella copia del viaggio il ritiro rimanda alla copia del parcheggio.
        var copy = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/copy", new { name = "Ancora Spagna", startDate = "2028-04-10" }));
        var copiedDrop = copy.Journeys.SelectMany(j => j.Legs).Single(l => l.Kind == JourneyLegKind.ParkingDrop);
        Assert.Equal(copiedDrop.Id, copy.Journeys.SelectMany(j => j.Legs).Single(l => l.Kind == JourneyLegKind.ParkingPickup).PairedLegId);
        Assert.Equal(("12 € al giorno", (string?)null), (copiedDrop.Rate, copiedDrop.ParkingSpot));

        // Nel calendario il parcheggio ha tariffa e posto dell'auto.
        var link = await owner.PostAsync($"/api/trips/{trip.Id}/export/ics/link", null);
        var ics = (await factory.CreateClient().GetStringAsync((await link.Content.ReadFromJsonAsync<ExportLinkDto>(ApiJson.Options))!.Url)).Replace("\r\n ", "");
        Assert.Contains("Tariffa: 12 € al giorno", ics);
        Assert.Contains("Auto: piano -2\\, posto B14\\, ticket 0042", ics);

        // Eliminato l'andata, le soste del ritorno non rimandano più a niente.
        trip = await Read(await owner.DeleteAsync($"/api/trips/{trip.Id}/journeys/{outbound.Id}"));
        Assert.All(Assert.Single(trip.Journeys).Legs, l => Assert.Null(l.PairedLegId));
    }

    [Fact]
    public async Task Reverse_CreatesTheReturnDraft_ToCompleteInTheEditor()
    {
        var (owner, ownerUser, _, otherUser, trip) = await TripAsync();
        await Read<UserDto>(await owner.PutAsJsonAsync("/api/me/home", new { name = "Casa", latitude = 41.39, longitude = 2.15 }));
        trip = await Read(await Create(owner, trip,
            new { kind = "Car", from = new { homeUserId = ownerUser.Id }, to = new { name = "Parcheggio P3", latitude = 41.3000, longitude = 2.0800 }, passengerIds = new[] { ownerUser.Id }, driverId = ownerUser.Id },
            new { kind = "Taxi", from = HotelBarcelona, to = ElPrat, passengerIds = new[] { otherUser.Id } },
            ParkingDrop,
            new { kind = "Security", from = ElPrat, durationMinutes = 20 },
            Flight(),
            new { kind = "BaggageClaim", from = Barajas },
            Transit));
        var outbound = trip.Journeys[0];

        var id = Guid.NewGuid();
        var url = $"/api/trips/{trip.Id}/journeys/{outbound.Id}/reverse";
        trip = await Read(await owner.PostAsJsonAsync(url, new { id }));
        // Ripetere la richiesta non crea un secondo ritorno.
        trip = await Read(await owner.PostAsJsonAsync(url, new { id }));
        Assert.Equal(2, trip.Journeys.Count);
        var back = trip.Journeys.Single(j => j.Id == id);
        Assert.Equal(new DateOnly(2027, 4, 12), back.Date);
        Assert.Equal(
            [JourneyLegKind.Transit, JourneyLegKind.Security, JourneyLegKind.Flight, JourneyLegKind.BaggageClaim, JourneyLegKind.ParkingPickup, JourneyLegKind.Taxi, JourneyLegKind.Car],
            back.Legs.Select(l => l.Kind));
        var (transit, flight, pickup, taxi, car) = (back.Legs[0], back.Legs[2], back.Legs[4], back.Legs[5], back.Legs[6]);
        Assert.Equal(("Hotel Prado", "Madrid Barajas"), (transit.From.Name, transit.To.Name));
        // Il volo resta da completare: niente orari, numero né prenotazione, durata stimata dalla distanza.
        Assert.Equal((true, "Madrid Barajas", "Barcellona El Prat", "Iberia"), (flight.NeedsTimes, flight.From.Name, flight.To.Name, flight.Carrier));
        Assert.Equal(((string?)null, (string?)null, (string?)null, (DateOnly?)null), (flight.Number, flight.BookingCode, flight.Seats, flight.DepartureDate));
        Assert.InRange(flight.ScheduledMinutes, 60, 120);
        Assert.False(back.Anchored);
        // Si riprende l'auto dove la si era lasciata; la Casa dell'andata diventa la destinazione, chi viaggia resta.
        Assert.Equal((outbound.Legs[2].Id, "12 € al giorno", true, (string?)null), (pickup.PairedLegId, pickup.Rate, pickup.Shuttle, pickup.ParkingSpot));
        Assert.Equal((ownerUser.Id, (Guid?)ownerUser.Id), (car.To.HomeUserId, car.DriverId));
        Assert.Equal([ownerUser.Id], car.PassengerIds);
        Assert.Equal(("Barcellona El Prat", "Hotel Gòtic"), (taxi.From.Name, taxi.To.Name));
        Assert.Equal([otherUser.Id], taxi.PassengerIds);

        // Il ritardo si indica solo su un biglietto con gli orari.
        var legUrl = $"/api/trips/{trip.Id}/journeys/{id}/legs/{flight.Id}";
        Assert.Equal(HttpStatusCode.BadRequest, (await owner.PutAsJsonAsync($"{legUrl}/delay", new { minutes = 20 })).StatusCode);

        // Completato il volo, il ritorno ha i suoi orari.
        trip = await Read(await owner.PutAsJsonAsync(legUrl, new { kind = "Flight", from = Barajas, to = ElPrat, departureDate = "2027-04-12", departureTime = "19:00",
            arrivalDate = "2027-04-12", arrivalTime = "20:20", carrier = "Iberia", number = "IB 1235" }));
        back = trip.Journeys.Single(j => j.Id == id);
        Assert.Equal((false, true, "19:00"), (back.Legs[2].NeedsTimes, back.Anchored, back.Legs[2].Departure!.Time));

        // Con un biglietto solo, orari e numero si danno già creando il ritorno: niente da completare.
        trip = await Read(await Create(owner, trip, Taxi, Flight()));
        var single = trip.Journeys.Single(j => j.Legs.Count == 2);
        var singleUrl = $"/api/trips/{trip.Id}/journeys/{single.Id}/reverse";
        var timedId = Guid.NewGuid();
        trip = await Read(await owner.PostAsJsonAsync(singleUrl, new { id = timedId, date = "2027-04-12", departureTime = "21:10", arrivalDate = "2027-04-12", arrivalTime = "22:30", number = "IB 1237" }));
        var timed = trip.Journeys.Single(j => j.Id == timedId);
        var ticket = timed.Legs.Single(l => l.Kind == JourneyLegKind.Flight);
        Assert.Equal((false, "21:10", "22:30", "IB 1237", true), (ticket.NeedsTimes, ticket.Departure!.Time, ticket.Arrival!.Time, ticket.Number, timed.Anchored));
        // Una sola ora, l'arrivo prima della partenza o più biglietti: si completano nella tratta.
        Assert.Equal(HttpStatusCode.BadRequest, (await owner.PostAsJsonAsync(singleUrl, new { id = Guid.NewGuid(), date = "2027-04-12", departureTime = "21:10" })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await owner.PostAsJsonAsync(singleUrl, new { id = Guid.NewGuid(), date = "2027-04-12", departureTime = "21:10", arrivalTime = "20:00" })).StatusCode);
        trip = await Read(await Create(owner, trip,
            new { kind = "Train", from = new { name = "Barcelona Sants", latitude = 41.3793, longitude = 2.1404 }, to = ElPrat, departureDate = "2027-04-11", departureTime = "11:00",
                arrivalDate = "2027-04-11", arrivalTime = "11:30" },
            Flight()));
        var twoTickets = trip.Journeys.Single(j => j.Legs.Count(l => l.Family == JourneyLegFamily.Ticketed) == 2);
        Assert.Equal(HttpStatusCode.BadRequest, (await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/journeys/{twoTickets.Id}/reverse",
            new { id = Guid.NewGuid(), date = "2027-04-12", number = "IB 1" })).StatusCode);

        // Un viaggio con un altro spostamento non rovesciabile: richiesta senza tratte, data fuori dal viaggio, sola lettura.
        Assert.Equal(HttpStatusCode.BadRequest, (await owner.PostAsJsonAsync(url, new { id = Guid.NewGuid(), date = "2027-05-01" })).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/journeys/{Guid.NewGuid()}/reverse", new { id = Guid.NewGuid() })).StatusCode);
    }

    [Fact]
    public async Task Delay_NotifiesWhoTakesTheLeg_WithTheirArrival_InsteadOfTheTripChange()
    {
        var (anna, annaUser, bruno, brunoUser, trip) = await TripAsync();
        var (carlo, carloUser) = await factory.CreateUserAsync();
        await Read(await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/members", new { email = carloUser.Email, role = "Viewer" }));
        var sants = new { name = "Barcelona Sants", latitude = 41.3793, longitude = 2.1404 };
        trip = await Read(await Create(anna, trip,
            new { kind = "Train", from = sants, to = ElPrat, departureDate = "2027-04-11", departureTime = "11:00", arrivalDate = "2027-04-11", arrivalTime = "11:30",
                number = "R2 Nord", passengerIds = new[] { brunoUser.Id } },
            Flight(), Transit));
        var journey = trip.Journeys[0];
        var (train, flight) = (journey.Legs[0], journey.Legs[1]);
        async Task<List<NotificationDto>> Delays(HttpClient client) =>
            (await client.GetFromJsonAsync<NotificationsPageDto>("/api/notifications", ApiJson.Options))!.Items
                .Where(n => n.TripId == trip.Id && !n.Read && n.Kind is NotificationKind.JourneyDelayed or NotificationKind.TripChanged).ToList();
        Task ReadAll(HttpClient client) => client.PostAsJsonAsync("/api/notifications/read", new { tripId = trip.Id });
        await ReadAll(bruno);
        await ReadAll(carlo);

        var url = $"/api/trips/{trip.Id}/journeys/{journey.Id}/legs";
        trip = await Read(await anna.PutAsJsonAsync($"{url}/{flight.Id}/delay", new { minutes = 50 }));
        var delayed = trip.Journeys[0];
        Assert.Equal(("15:50", 50), (delayed.Legs[1].Departure!.Time, delayed.Legs[1].DelayMinutes));
        Assert.Equal(delayed.Arrival!.Time, delayed.Legs[2].Arrival!.Time);

        // Tutti fanno il volo: ognuno ha l'ora d'arrivo all'hotel, senza "ha modificato il programma".
        var forCarlo = Assert.Single(await Delays(carlo));
        Assert.Equal((NotificationKind.JourneyDelayed, "IB 1234", 50m, delayed.Arrival.Time, "Hotel Prado"),
            (forCarlo.Kind, forCarlo.Subject, forCarlo.Amount, forCarlo.Detail, forCarlo.Place));
        Assert.Single(await Delays(bruno));
        Assert.Empty(await Delays(anna));

        // Un nuovo ritardo sostituisce l'avviso non ancora letto.
        await Read(await anna.PutAsJsonAsync($"{url}/{flight.Id}/delay", new { minutes = 70 }));
        Assert.Equal(70m, Assert.Single(await Delays(carlo)).Amount);

        // Il treno lo fa solo Bruno: l'avviso arriva solo a lui.
        await ReadAll(bruno);
        await ReadAll(carlo);
        await Read(await anna.PutAsJsonAsync($"{url}/{train.Id}/delay", new { minutes = 15 }));
        var forBruno = Assert.Single(await Delays(bruno));
        Assert.Equal(("R2 Nord", 15m), (forBruno.Subject, forBruno.Amount));
        Assert.Empty(await Delays(carlo));

        // Solo chi può modificare; niente ritardi sulle tratte libere né fuori misura.
        Assert.Equal(HttpStatusCode.Forbidden, (await carlo.PutAsJsonAsync($"{url}/{flight.Id}/delay", new { minutes = 10 })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await anna.PutAsJsonAsync($"{url}/{journey.Legs[2].Id}/delay", new { minutes = 10 })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await anna.PutAsJsonAsync($"{url}/{flight.Id}/delay", new { minutes = 2000 })).StatusCode);

        // Di nuovo in orario.
        trip = await Read(await anna.PutAsJsonAsync($"{url}/{flight.Id}/delay", new { minutes = 0 }));
        Assert.Equal("15:00", trip.Journeys[0].Legs[1].Departure!.Time);
        Assert.Equal(0m, Assert.Single(await Delays(carlo)).Amount);

        Assert.Equal("IB 1234 in ritardo di 1 h 10: arrivo a Hotel Prado alle 18:05", PushTexts.Body(new Notification
        {
            Kind = NotificationKind.JourneyDelayed, TripId = trip.Id, TripName = "Spagna", ActorName = "Anna", Subject = "IB 1234", Amount = 70, Detail = "18:05",
            Place = "Hotel Prado",
        }, "it"));
        Assert.Equal("Back on time: arriving at 16:55", PushTexts.Body(new Notification
        {
            Kind = NotificationKind.JourneyDelayed, TripId = trip.Id, TripName = "Spagna", ActorName = "Anna", Amount = 0, Detail = "16:55",
        }, "en"));
    }

    [Fact]
    public async Task Expense_FromALeg_StaysWhenTheJourneyGoes()
    {
        var (owner, ownerUser, other, otherUser, trip) = await TripAsync();
        trip = await Read(await Create(owner, trip, ParkingDrop, Flight()));
        var parking = trip.Journeys[0].Legs[0];

        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses", new
        {
            id = Guid.NewGuid(), description = "Parcheggio P3", category = "Transport", amount = 36m, paidByUserId = ownerUser.Id,
            splitBetween = new[] { ownerUser.Id, otherUser.Id }, date = "2027-04-11", journeyLegId = parking.Id,
        }));
        Assert.Equal(parking.Id, Assert.Single(trip.Expenses).JourneyLegId);

        // Una tratta di un altro viaggio non si collega.
        var elsewhere = await Read(await other.PostAsJsonAsync("/api/trips", new { name = "Altro", startDate = "2027-04-10", endDate = "2027-04-12", timeZone = "Europe/Madrid" }));
        elsewhere = await Read(await Create(other, elsewhere, Flight()));
        var wrong = await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/expenses", new
        {
            description = "Volo", category = "Transport", amount = 80m, paidByUserId = ownerUser.Id, journeyLegId = elsewhere.Journeys[0].Legs[0].Id,
        });
        Assert.Equal(HttpStatusCode.BadRequest, wrong.StatusCode);

        trip = await Read(await owner.DeleteAsync($"/api/trips/{trip.Id}/journeys/{trip.Journeys[0].Id}"));
        var expense = Assert.Single(trip.Expenses);
        Assert.Equal((36m, (Guid?)null), (expense.Amount, expense.JourneyLegId));
    }

    [Fact]
    public async Task Progress_EachMarksTheirOwnSteps_WithoutTheTripChange()
    {
        var (anna, annaUser, bruno, brunoUser, trip) = await TripAsync("Viewer");
        trip = await Read(await Create(anna, trip, new { kind = "Taxi", from = HotelBarcelona, to = ElPrat, passengerIds = new[] { annaUser.Id } }, Flight()));
        var journey = trip.Journeys[0];
        var (taxi, flight) = (journey.Legs[0], journey.Legs[1]);
        await bruno.PostAsJsonAsync("/api/notifications/read", new { tripId = trip.Id });
        var url = $"/api/trips/{trip.Id}/journeys/{journey.Id}/legs";

        trip = await Read(await anna.PutAsJsonAsync($"{url}/{taxi.Id}/progress", new { done = true }));
        // Bruno può solo vedere, ma il volo lo fa anche lui; segnato senza rete un'ora fa.
        var earlier = DateTimeOffset.UtcNow.AddHours(-1);
        trip = await Read(await bruno.PutAsJsonAsync($"{url}/{flight.Id}/progress", new { done = true, at = earlier }));
        var legs = trip.Journeys[0].Legs;
        Assert.Equal([annaUser.Id], legs[0].DoneBy!.Keys);
        Assert.Equal(earlier.ToUnixTimeSeconds(), legs[1].DoneBy![brunoUser.Id].ToUnixTimeSeconds());
        // Il taxi è solo di Anna: Bruno non lo segna. Un orario nel futuro vale adesso.
        Assert.Equal(HttpStatusCode.BadRequest, (await bruno.PutAsJsonAsync($"{url}/{taxi.Id}/progress", new { done = true })).StatusCode);
        trip = await Read(await anna.PutAsJsonAsync($"{url}/{flight.Id}/progress", new { done = true, at = DateTimeOffset.UtcNow.AddDays(1) }));
        Assert.True(trip.Journeys[0].Legs[1].DoneBy![annaUser.Id] <= DateTimeOffset.UtcNow);

        // Tolto il segno, resta quello degli altri; nessuna notifica di modifica del programma.
        trip = await Read(await bruno.PutAsJsonAsync($"{url}/{flight.Id}/progress", new { done = false }));
        Assert.Equal([annaUser.Id], trip.Journeys[0].Legs[1].DoneBy!.Keys);
        var page = (await bruno.GetFromJsonAsync<NotificationsPageDto>("/api/notifications", ApiJson.Options))!;
        Assert.DoesNotContain(page.Items, n => n.TripId == trip.Id && !n.Read);
        // Si vede in tempo reale come modifica dello spostamento, e non si copia.
        var changes = await Read<TripChangesDto>(await anna.GetAsync($"/api/trips/{trip.Id}/changes"));
        Assert.Contains(changes.Changes, c => c.Entity == "journey" && c.EntityId == journey.Id);
        var copy = await Read(await anna.PostAsJsonAsync($"/api/trips/{trip.Id}/copy", new { name = "Di nuovo", startDate = "2028-04-10" }));
        Assert.Empty(copy.Journeys.Single().Legs.Single().DoneBy!);
    }

    [Fact]
    public async Task CheckInAndBaggage_OnTickets_AndCountriesForTheDocuments()
    {
        var (owner, ownerUser, _, _, trip) = await TripAsync();
        await Read<UserDto>(await owner.PutAsJsonAsync("/api/me/home", new { name = "Casa", latitude = 45.07, longitude = 7.68 }));
        var heathrow = new { name = "London Heathrow", latitude = 51.4700, longitude = -0.4543 };
        trip = await Read(await Create(owner, trip,
            new { kind = "Car", from = new { homeUserId = ownerUser.Id }, to = ElPrat, passengerIds = new[] { ownerUser.Id } },
            new
            {
                kind = "Flight", from = ElPrat, to = heathrow, departureDate = "2027-04-11", departureTime = "15:00", arrivalDate = "2027-04-11", arrivalTime = "16:20",
                checkInHours = 24, checkInUrl = "https://www.iberia.com/checkin", baggageAllowance = "1 bagaglio a mano 10 kg",
            },
            new { kind = "Taxi", from = heathrow, to = new { name = "Hotel Strand", latitude = 51.5101, longitude = -0.1200 }, checkInHours = 3, baggageAllowance = "no" }));
        var legs = trip.Journeys[0].Legs;
        Assert.Equal((24, "https://www.iberia.com/checkin", "1 bagaglio a mano 10 kg"), (legs[1].CheckInHours, legs[1].CheckInUrl, legs[1].BaggageAllowance));
        Assert.Equal(((int?)null, (string?)null), (legs[2].CheckInHours, legs[2].BaggageAllowance));
        // Paesi del viaggio con un luogo per ciascuno; la Casa non conta.
        Assert.Equal([("ES", "Barcellona El Prat"), ("GB", "London Heathrow")], trip.Countries!.Select(c => (c.Code, c.Place)));

        var url = $"/api/trips/{trip.Id}/journeys/{trip.Journeys[0].Id}/legs/{legs[1].Id}";
        Assert.Equal(HttpStatusCode.BadRequest, (await owner.PutAsJsonAsync(url, new { kind = "Flight", from = ElPrat, to = heathrow, departureDate = "2027-04-11",
            departureTime = "15:00", arrivalDate = "2027-04-11", arrivalTime = "16:20", checkInUrl = "javascript:alert(1)" })).StatusCode);
        // Il ritorno tiene check-in e franchigia della compagnia.
        trip = await Read(await owner.PostAsJsonAsync($"/api/trips/{trip.Id}/journeys/{trip.Journeys[0].Id}/reverse", new { id = Guid.NewGuid() }));
        var back = trip.Journeys.Single(j => j.Legs.Any(l => l.NeedsTimes)).Legs.Single(l => l.Kind == JourneyLegKind.Flight);
        Assert.Equal((24, "1 bagaglio a mano 10 kg"), (back.CheckInHours, back.BaggageAllowance));
    }

    [Fact]
    public async Task TravelDocuments_ArePersonal_WithoutNumbers()
    {
        var (anna, _, bruno, _, _) = await TripAsync();
        var me = await Read<UserDto>(await anna.PutAsJsonAsync("/api/me/documents", new object[]
        {
            new { kind = "Passport", country = "it", expiresOn = "2031-05-20" },
            new { kind = "IdCard", country = "IT", expiresOn = "2027-04-11" },
        }));
        // In ordine di scadenza, con il paese in maiuscolo.
        Assert.Equal([(TravelPlanner.Domain.Users.TravelDocumentKind.IdCard, "IT", new DateOnly(2027, 4, 11)), (TravelPlanner.Domain.Users.TravelDocumentKind.Passport, "IT", new DateOnly(2031, 5, 20))],
            me.Documents!.Select(d => (d.Kind, d.Country, d.ExpiresOn)));
        Assert.Empty((await Read<UserDto>(await bruno.GetAsync("/api/me"))).Documents!);
        Assert.Equal(2, (await Read<UserDto>(await anna.GetAsync("/api/me"))).Documents!.Count);

        Assert.Equal(HttpStatusCode.BadRequest, (await anna.PutAsJsonAsync("/api/me/documents", new object[] { new { kind = "Passport", country = "Italia", expiresOn = "2031-05-20" } })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await anna.PutAsJsonAsync("/api/me/documents", new object[] { new { kind = "Passport", country = "IT" } })).StatusCode);
        Assert.Empty((await Read<UserDto>(await anna.PutAsJsonAsync("/api/me/documents", Array.Empty<object>()))).Documents!);
    }
}
