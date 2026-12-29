using System.Security.Claims;
using TravelPlanner.Api.Auth;
using TravelPlanner.Application.Optimization;
using TravelPlanner.Application.Routing;
using TravelPlanner.Application.Trips;

namespace TravelPlanner.Api.Endpoints;

public static class TripEndpoints
{
    public static IEndpointRouteBuilder MapTripEndpoints(this IEndpointRouteBuilder app)
    {
        var trips = app.MapGroup("/api/trips").WithTags("Viaggi").RequireAuthorization();

        trips.MapGet("/", async (ClaimsPrincipal user, TripService service, CancellationToken ct) =>
            Results.Ok(await service.ListAsync(user.GetUserId(), ct)));

        trips.MapPost("/", async (TripInput body, ClaimsPrincipal user, TripService service, CancellationToken ct) =>
            (await service.CreateAsync(user.GetUserId(), body, ct)).ToHttpResult(t => Results.Created($"/api/trips/{t.Id}", t)));

        trips.MapGet("/{id:guid}", async (Guid id, ClaimsPrincipal user, TripService service, CancellationToken ct) =>
            await service.GetAsync(user.GetUserId(), id, ct) is { } trip ? Results.Ok(trip) : Results.NotFound());

        // Promemoria dei conti a viaggio finito: scelta personale, la può cambiare ogni partecipante.
        trips.MapPut("/{id:guid}/debt-reminders", async (Guid id, DebtRemindersInput body, ClaimsPrincipal user, TripService service, CancellationToken ct) =>
            (await service.SetDebtRemindersAsync(user.GetUserId(), id, body, ct)).ToHttpResult());

        trips.MapPut("/{id:guid}", async (Guid id, TripInput body, ClaimsPrincipal user, TripService service, CancellationToken ct) =>
            (await service.UpdateAsync(user.GetUserId(), id, body, ct)).ToHttpResult());

        trips.MapDelete("/{id:guid}", async (Guid id, ClaimsPrincipal user, TripService service, CancellationToken ct) =>
            (await service.DeleteAsync(user.GetUserId(), id, ct)).ToHttpResult(_ => Results.NoContent()));

        trips.MapPost("/{id:guid}/copy", async (Guid id, TripCopyInput body, ClaimsPrincipal user, TripCopyService service, CancellationToken ct) =>
            (await service.CopyTripAsync(user.GetUserId(), id, body, ct)).ToHttpResult(t => Results.Created($"/api/trips/{t.Id}", t)));

        // Restituisce il viaggio di destinazione.
        trips.MapPost("/{id:guid}/days/{dayId:guid}/copy", async (Guid id, Guid dayId, DayCopyInput body, ClaimsPrincipal user, TripCopyService service, CancellationToken ct) =>
            (await service.CopyDayAsync(user.GetUserId(), id, dayId, body, ct)).ToHttpResult());

        trips.MapGet("/{id:guid}/changes", async (Guid id, long? since, ClaimsPrincipal user, TripService service, CancellationToken ct) =>
            (await service.GetChangesAsync(user.GetUserId(), id, since ?? 0, ct)).ToHttpResult());

        // Chi ha cambiato che cosa e quando, dalla più recente; before = versione da cui continuare.
        trips.MapGet("/{id:guid}/history", async (Guid id, long? before, ClaimsPrincipal user, TripHistoryService service, CancellationToken ct) =>
            (await service.GetAsync(user.GetUserId(), id, before, ct)).ToHttpResult());

        trips.MapGet("/{id:guid}/deleted-stops", async (Guid id, ClaimsPrincipal user, DeletedStopService service, CancellationToken ct) =>
            (await service.ListAsync(user.GetUserId(), id, ct)).ToHttpResult());

        trips.MapPost("/{id:guid}/stops/{stopId:guid}/restore", async (Guid id, Guid stopId, StopRestoreInput body, ClaimsPrincipal user, DeletedStopService service, CancellationToken ct) =>
            (await service.RestoreAsync(user.GetUserId(), id, stopId, body, ct)).ToHttpResult());

        trips.MapPost("/{id:guid}/members", async (Guid id, MemberInput body, ClaimsPrincipal user, TripMemberService service, CancellationToken ct) =>
            (await service.AddAsync(user.GetUserId(), id, body, ct)).ToHttpResult());

        trips.MapPatch("/{id:guid}/members/{userId:guid}", async (Guid id, Guid userId, MemberRoleInput body, ClaimsPrincipal user, TripMemberService service, CancellationToken ct) =>
            (await service.ChangeRoleAsync(user.GetUserId(), id, userId, body, ct)).ToHttpResult());

        trips.MapDelete("/{id:guid}/members/{userId:guid}", async (Guid id, Guid userId, ClaimsPrincipal user, TripMemberService service, CancellationToken ct) =>
            (await service.RemoveAsync(user.GetUserId(), id, userId, ct)).ToHttpResult(_ => Results.NoContent()));

        // Spostamenti porta a porta: spostamento, tratte, posizione nella giornata e anticipi del viaggio.
        trips.MapPost("/{id:guid}/journeys", async (Guid id, JourneyInput body, ClaimsPrincipal user, JourneyService service, CancellationToken ct) =>
            (await service.CreateAsync(user.GetUserId(), id, body, ct)).ToHttpResult());
        trips.MapPut("/{id:guid}/journeys/{journeyId:guid}", async (Guid id, Guid journeyId, JourneyInput body, ClaimsPrincipal user, JourneyService service, CancellationToken ct) =>
            (await service.UpdateAsync(user.GetUserId(), id, journeyId, body, ct)).ToHttpResult());
        trips.MapDelete("/{id:guid}/journeys/{journeyId:guid}", async (Guid id, Guid journeyId, ClaimsPrincipal user, JourneyService service, CancellationToken ct) =>
            (await service.DeleteAsync(user.GetUserId(), id, journeyId, ct)).ToHttpResult());
        trips.MapPut("/{id:guid}/journeys/{journeyId:guid}/placement", async (Guid id, Guid journeyId, JourneyPlacementInput body, ClaimsPrincipal user,
                JourneyService service, CancellationToken ct) =>
            (await service.PlaceAsync(user.GetUserId(), id, journeyId, body, ct)).ToHttpResult());
        trips.MapPost("/{id:guid}/journeys/{journeyId:guid}/legs", async (Guid id, Guid journeyId, JourneyLegInput body, ClaimsPrincipal user, JourneyService service,
                CancellationToken ct) =>
            (await service.AddLegAsync(user.GetUserId(), id, journeyId, body, ct)).ToHttpResult());
        trips.MapPut("/{id:guid}/journeys/{journeyId:guid}/legs/{legId:guid}", async (Guid id, Guid journeyId, Guid legId, JourneyLegInput body, ClaimsPrincipal user,
                JourneyService service, CancellationToken ct) =>
            (await service.UpdateLegAsync(user.GetUserId(), id, journeyId, legId, body, ct)).ToHttpResult());
        trips.MapPost("/{id:guid}/journeys/{journeyId:guid}/legs/{legId:guid}/move", async (Guid id, Guid journeyId, Guid legId, JourneyLegMoveInput body,
                ClaimsPrincipal user, JourneyService service, CancellationToken ct) =>
            (await service.MoveLegAsync(user.GetUserId(), id, journeyId, legId, body, ct)).ToHttpResult());
        trips.MapDelete("/{id:guid}/journeys/{journeyId:guid}/legs/{legId:guid}", async (Guid id, Guid journeyId, Guid legId, ClaimsPrincipal user,
                JourneyService service, CancellationToken ct) =>
            (await service.DeleteLegAsync(user.GetUserId(), id, journeyId, legId, ct)).ToHttpResult());
        trips.MapPut("/{id:guid}/journeys/{journeyId:guid}/legs/{legId:guid}/delay", async (Guid id, Guid journeyId, Guid legId, LegDelayInput body,
                ClaimsPrincipal user, JourneyService service, CancellationToken ct) =>
            (await service.SetDelayAsync(user.GetUserId(), id, journeyId, legId, body, ct)).ToHttpResult());
        // Passo fatto in Oggi: personale, anche per chi può solo vedere.
        trips.MapPut("/{id:guid}/journeys/{journeyId:guid}/legs/{legId:guid}/progress", async (Guid id, Guid journeyId, Guid legId, LegProgressInput body,
                ClaimsPrincipal user, JourneyService service, CancellationToken ct) =>
            (await service.SetProgressAsync(user.GetUserId(), id, journeyId, legId, body, ct)).ToHttpResult());
        // Bozza del ritorno, da completare nell'editor.
        trips.MapPost("/{id:guid}/journeys/{journeyId:guid}/reverse", async (Guid id, Guid journeyId, JourneyReverseInput body, ClaimsPrincipal user,
                JourneyService service, CancellationToken ct) =>
            (await service.ReverseAsync(user.GetUserId(), id, journeyId, body, ct)).ToHttpResult());
        trips.MapPut("/{id:guid}/journey-defaults", async (Guid id, JourneyDefaultsInput body, ClaimsPrincipal user, JourneyService service, CancellationToken ct) =>
            (await service.SetDefaultsAsync(user.GetUserId(), id, body, ct)).ToHttpResult());

        trips.MapPost("/{id:guid}/lodgings", async (Guid id, LodgingInput body, ClaimsPrincipal user, LodgingService service, CancellationToken ct) =>
            (await service.CreateAsync(user.GetUserId(), id, body, ct)).ToHttpResult());

        trips.MapPut("/{id:guid}/lodgings/{lodgingId:guid}", async (Guid id, Guid lodgingId, LodgingInput body, ClaimsPrincipal user, LodgingService service, CancellationToken ct) =>
            (await service.UpdateAsync(user.GetUserId(), id, lodgingId, body, ct)).ToHttpResult());

        trips.MapDelete("/{id:guid}/lodgings/{lodgingId:guid}", async (Guid id, Guid lodgingId, ClaimsPrincipal user, LodgingService service, CancellationToken ct) =>
            (await service.DeleteAsync(user.GetUserId(), id, lodgingId, ct)).ToHttpResult());

        trips.MapPatch("/{id:guid}/days/{dayId:guid}", async (Guid id, Guid dayId, DayInput body, ClaimsPrincipal user, TripPlanService service, CancellationToken ct) =>
            (await service.UpdateDayAsync(user.GetUserId(), id, dayId, body, ct)).ToHttpResult());

        trips.MapPut("/{id:guid}/days/{dayId:guid}/delay", async (Guid id, Guid dayId, DayDelayInput body, ClaimsPrincipal user, TripPlanService service, CancellationToken ct) =>
            (await service.SetDelayAsync(user.GetUserId(), id, dayId, body, ct)).ToHttpResult());

        trips.MapDelete("/{id:guid}/days/{dayId:guid}/delay", async (Guid id, Guid dayId, ClaimsPrincipal user, TripPlanService service, CancellationToken ct) =>
            (await service.SetDelayAsync(user.GetUserId(), id, dayId, new DayDelayInput(null, 0), ct)).ToHttpResult());

        // Scambio del programma di due giornate (es. per evitare la pioggia).
        trips.MapPost("/{id:guid}/days/{dayId:guid}/swap", async (Guid id, Guid dayId, DaySwapInput body, ClaimsPrincipal user, TripPlanService service, CancellationToken ct) =>
            (await service.SwapDaysAsync(user.GetUserId(), id, dayId, body, ct)).ToHttpResult());

        trips.MapPost("/{id:guid}/days/{dayId:guid}/stops", async (Guid id, Guid dayId, StopCreateInput body, ClaimsPrincipal user, TripPlanService service, CancellationToken ct) =>
            (await service.AddStopAsync(user.GetUserId(), id, dayId, body, ct)).ToHttpResult());

        trips.MapPut("/{id:guid}/stops/{stopId:guid}", async (Guid id, Guid stopId, StopUpdateInput body, ClaimsPrincipal user, TripPlanService service, CancellationToken ct) =>
            (await service.UpdateStopAsync(user.GetUserId(), id, stopId, body, ct)).ToHttpResult());

        trips.MapPost("/{id:guid}/days/{dayId:guid}/optimize", async (Guid id, Guid dayId, OptimizeInput body, ClaimsPrincipal user, DayOptimizer optimizer, CancellationToken ct) =>
            (await optimizer.OptimizeAsync(user.GetUserId(), id, dayId, body, ct)).ToHttpResult())
            .RequireRateLimiting(RateLimitPolicies.Optimize);

        trips.MapPut("/{id:guid}/days/{dayId:guid}/order", async (Guid id, Guid dayId, DayOrderInput body, ClaimsPrincipal user, TripPlanService service, CancellationToken ct) =>
            (await service.ReorderDayAsync(user.GetUserId(), id, dayId, body, ct)).ToHttpResult());

        trips.MapPost("/{id:guid}/stops/{stopId:guid}/move", async (Guid id, Guid stopId, StopMoveInput body, ClaimsPrincipal user, TripPlanService service, CancellationToken ct) =>
            (await service.MoveStopAsync(user.GetUserId(), id, stopId, body, ct)).ToHttpResult());

        trips.MapPut("/{id:guid}/stops/{stopId:guid}/leg", async (Guid id, Guid stopId, LegInput body, ClaimsPrincipal user, TripPlanService service, CancellationToken ct) =>
            (await service.UpdateLegAsync(user.GetUserId(), id, stopId, body, ct)).ToHttpResult());

        trips.MapDelete("/{id:guid}/stops/{stopId:guid}", async (Guid id, Guid stopId, ClaimsPrincipal user, TripPlanService service, CancellationToken ct) =>
            (await service.DeleteStopAsync(user.GetUserId(), id, stopId, ct)).ToHttpResult());

        app.MapGet("/api/routing/status", (RoutingAvailability availability) => Results.Ok(availability.GetStatus()))
            .WithTags("Percorsi")
            .RequireAuthorization();

        return app;
    }
}
