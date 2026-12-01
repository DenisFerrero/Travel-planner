using System.Security.Claims;
using TravelPlanner.Api.Auth;
using TravelPlanner.Application.Trips;

namespace TravelPlanner.Api.Endpoints;

/// <summary>Liste condivise del viaggio (da fare e bagagli). Ogni modifica restituisce il viaggio completo.</summary>
public static class ChecklistEndpoints
{
    public static IEndpointRouteBuilder MapChecklistEndpoints(this IEndpointRouteBuilder app)
    {
        var lists = app.MapGroup("/api/trips/{id:guid}/checklist").WithTags("Liste").RequireAuthorization();

        lists.MapPost("", async (Guid id, ChecklistItemInput body, ClaimsPrincipal user, ChecklistService service, CancellationToken ct) =>
            (await service.CreateAsync(user.GetUserId(), id, body, ct)).ToHttpResult());

        // Più voci insieme, per esempio da una lista modello: quelle già presenti si saltano.
        lists.MapPost("/batch", async (Guid id, ChecklistBatchInput body, ClaimsPrincipal user, ChecklistService service, CancellationToken ct) =>
            (await service.CreateManyAsync(user.GetUserId(), id, body, ct)).ToHttpResult());

        lists.MapPut("/order", async (Guid id, ChecklistOrderInput body, ClaimsPrincipal user, ChecklistService service, CancellationToken ct) =>
            (await service.ReorderAsync(user.GetUserId(), id, body, ct)).ToHttpResult());

        lists.MapPut("/{itemId:guid}", async (Guid id, Guid itemId, ChecklistItemInput body, ClaimsPrincipal user, ChecklistService service, CancellationToken ct) =>
            (await service.UpdateAsync(user.GetUserId(), id, itemId, body, ct)).ToHttpResult());

        lists.MapDelete("/{itemId:guid}", async (Guid id, Guid itemId, ClaimsPrincipal user, ChecklistService service, CancellationToken ct) =>
            (await service.DeleteAsync(user.GetUserId(), id, itemId, ct)).ToHttpResult());

        // La spunta è sempre di chi fa la richiesta: l'id nel percorso serve all'app per applicarla anche offline.
        lists.MapPut("/{itemId:guid}/done/{userId:guid}", async (Guid id, Guid itemId, Guid userId, ClaimsPrincipal user, ChecklistService service, CancellationToken ct) =>
            (await service.SetDoneAsync(user.GetUserId(), id, itemId, userId, true, ct)).ToHttpResult());

        lists.MapDelete("/{itemId:guid}/done/{userId:guid}", async (Guid id, Guid itemId, Guid userId, ClaimsPrincipal user, ChecklistService service, CancellationToken ct) =>
            (await service.SetDoneAsync(user.GetUserId(), id, itemId, userId, false, ct)).ToHttpResult());

        return app;
    }
}
