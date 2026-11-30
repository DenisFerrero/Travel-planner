using System.Security.Claims;
using TravelPlanner.Api.Auth;
using TravelPlanner.Application.Trips;

namespace TravelPlanner.Api.Endpoints;

/// <summary>Proposte da votare. Ogni modifica restituisce il viaggio completo.</summary>
public static class ProposalEndpoints
{
    public static IEndpointRouteBuilder MapProposalEndpoints(this IEndpointRouteBuilder app)
    {
        var proposals = app.MapGroup("/api/trips/{id:guid}/proposals").WithTags("Proposte").RequireAuthorization();

        proposals.MapPost("", async (Guid id, ProposalInput body, ClaimsPrincipal user, ProposalService service, CancellationToken ct) =>
            (await service.CreateAsync(user.GetUserId(), id, body, ct)).ToHttpResult());

        proposals.MapPut("/{proposalId:guid}", async (Guid id, Guid proposalId, ProposalInput body, ClaimsPrincipal user, ProposalService service, CancellationToken ct) =>
            (await service.UpdateAsync(user.GetUserId(), id, proposalId, body, ct)).ToHttpResult());

        proposals.MapDelete("/{proposalId:guid}", async (Guid id, Guid proposalId, ClaimsPrincipal user, ProposalService service, CancellationToken ct) =>
            (await service.DeleteAsync(user.GetUserId(), id, proposalId, ct)).ToHttpResult());

        proposals.MapPost("/{proposalId:guid}/options", async (Guid id, Guid proposalId, ProposalOptionInput body, ClaimsPrincipal user, ProposalService service, CancellationToken ct) =>
            (await service.AddOptionAsync(user.GetUserId(), id, proposalId, body, ct)).ToHttpResult());

        proposals.MapDelete("/{proposalId:guid}/options/{optionId:guid}", async (Guid id, Guid proposalId, Guid optionId, ClaimsPrincipal user, ProposalService service, CancellationToken ct) =>
            (await service.DeleteOptionAsync(user.GetUserId(), id, proposalId, optionId, ct)).ToHttpResult());

        // I voti sono sempre di chi fa la richiesta: l'id nel percorso serve all'app per applicarli anche offline.
        proposals.MapPut("/{proposalId:guid}/votes/{userId:guid}", async (Guid id, Guid proposalId, Guid userId, ProposalVoteInput body, ClaimsPrincipal user, ProposalService service, CancellationToken ct) =>
            (await service.VoteAsync(user.GetUserId(), id, proposalId, userId, body, ct)).ToHttpResult());

        proposals.MapPut("/{proposalId:guid}/close", async (Guid id, Guid proposalId, ProposalCloseInput body, ClaimsPrincipal user, ProposalService service, CancellationToken ct) =>
            (await service.CloseAsync(user.GetUserId(), id, proposalId, body, ct)).ToHttpResult());

        proposals.MapDelete("/{proposalId:guid}/close", async (Guid id, Guid proposalId, ClaimsPrincipal user, ProposalService service, CancellationToken ct) =>
            (await service.ReopenAsync(user.GetUserId(), id, proposalId, ct)).ToHttpResult());

        proposals.MapPost("/{proposalId:guid}/stop", async (Guid id, Guid proposalId, ProposalStopInput body, ClaimsPrincipal user, ProposalService service, CancellationToken ct) =>
            (await service.AddStopAsync(user.GetUserId(), id, proposalId, body, ct)).ToHttpResult());

        return app;
    }
}
