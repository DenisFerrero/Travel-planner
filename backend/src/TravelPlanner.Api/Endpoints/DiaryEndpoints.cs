using System.Security.Claims;
using TravelPlanner.Api.Auth;
using TravelPlanner.Application.Trips;

namespace TravelPlanner.Api.Endpoints;

/// <summary>"Ci siamo stati", voti alle tappe e diario delle giornate. Ogni modifica restituisce il viaggio completo.</summary>
public static class DiaryEndpoints
{
    public static IEndpointRouteBuilder MapDiaryEndpoints(this IEndpointRouteBuilder app)
    {
        var trip = app.MapGroup("/api/trips/{id:guid}").WithTags("Diario").RequireAuthorization();

        trip.MapPut("/stops/{stopId:guid}/visit", async (Guid id, Guid stopId, ClaimsPrincipal user, DiaryService service, CancellationToken ct) =>
            (await service.SetVisitedAsync(user.GetUserId(), id, stopId, true, ct)).ToHttpResult());

        trip.MapDelete("/stops/{stopId:guid}/visit", async (Guid id, Guid stopId, ClaimsPrincipal user, DiaryService service, CancellationToken ct) =>
            (await service.SetVisitedAsync(user.GetUserId(), id, stopId, false, ct)).ToHttpResult());

        // Il voto è sempre di chi fa la richiesta: l'id nel percorso serve all'app per applicarlo anche offline.
        trip.MapPut("/stops/{stopId:guid}/reviews/{userId:guid}", async (Guid id, Guid stopId, Guid userId, StopReviewInput body, ClaimsPrincipal user,
                DiaryService service, CancellationToken ct) =>
            (await service.SetReviewAsync(user.GetUserId(), id, stopId, userId, body, ct)).ToHttpResult());

        trip.MapDelete("/stops/{stopId:guid}/reviews/{userId:guid}", async (Guid id, Guid stopId, Guid userId, ClaimsPrincipal user, DiaryService service,
                CancellationToken ct) =>
            (await service.DeleteReviewAsync(user.GetUserId(), id, stopId, userId, ct)).ToHttpResult());

        trip.MapPost("/diary", async (Guid id, DiaryEntryInput body, ClaimsPrincipal user, DiaryService service, CancellationToken ct) =>
            (await service.CreateEntryAsync(user.GetUserId(), id, body, ct)).ToHttpResult());

        trip.MapPut("/diary/{entryId:guid}", async (Guid id, Guid entryId, DiaryEntryInput body, ClaimsPrincipal user, DiaryService service, CancellationToken ct) =>
            (await service.UpdateEntryAsync(user.GetUserId(), id, entryId, body, ct)).ToHttpResult());

        trip.MapDelete("/diary/{entryId:guid}", async (Guid id, Guid entryId, ClaimsPrincipal user, DiaryService service, CancellationToken ct) =>
            (await service.DeleteEntryAsync(user.GetUserId(), id, entryId, ct)).ToHttpResult());

        return app;
    }
}
