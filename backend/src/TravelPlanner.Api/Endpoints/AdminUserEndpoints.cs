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
