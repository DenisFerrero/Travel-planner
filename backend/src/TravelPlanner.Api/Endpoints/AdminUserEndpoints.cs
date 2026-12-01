using System.Security.Claims;
using TravelPlanner.Api.Auth;
using TravelPlanner.Application.Users;

namespace TravelPlanner.Api.Endpoints;

public static class AdminUserEndpoints
{
    public static IEndpointRouteBuilder MapAdminUserEndpoints(this IEndpointRouteBuilder app)
    {
        var group = app.MapGroup("/api/admin/users")
            .WithTags("Amministrazione")
            .RequireAuthorization(AuthPolicies.Admin);

        group.MapGet("/", async (UserAdminService admin, CancellationToken ct) => Results.Ok(await admin.ListAsync(ct)));

        group.MapPatch("/{id:guid}", async (Guid id, UpdateUserRequest body, ClaimsPrincipal principal, UserAdminService admin, CancellationToken ct) =>
            ToResult(await admin.UpdateAsync(principal.GetUserId(), id, body, ct)));

        // Eliminazione di un account da parte dell'amministratore (il proprio si elimina dalla pagina Account).
        group.MapGet("/{id:guid}/deletion", async (Guid id, AccountDeletionService deletion, CancellationToken ct) =>
            await deletion.PreviewAsync(id, ct) is { } preview ? Results.Ok(preview) : Results.NotFound());

        group.MapPost("/{id:guid}/delete", async (Guid id, AccountDeletionInput body, ClaimsPrincipal principal, AccountDeletionService deletion,
                CancellationToken ct) =>
            id == principal.GetUserId()
                ? Results.Problem(title: "Il tuo account si elimina dalla pagina Account.", statusCode: StatusCodes.Status409Conflict)
                : (await deletion.DeleteAsync(id, body, ct)).ToHttpResult(_ => Results.NoContent()));

        return app;
    }

    private static IResult ToResult(AdminResult result) => result.Error switch
    {
        AdminError.NotFound => Results.NotFound(),
        AdminError.CannotChangeOwnAccess => Results.Problem(
            title: "Non puoi bloccare il tuo account.", statusCode: StatusCodes.Status409Conflict),
        _ => Results.Ok(result.User),
    };
}
