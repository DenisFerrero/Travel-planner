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

        group.MapPost("/", async (CreateUserRequest body, UserAdminService admin, CancellationToken ct) =>
            ToResult(await admin.CreateAsync(body, ct), created: true));

        group.MapPatch("/{id:guid}", async (Guid id, UpdateUserRequest body, ClaimsPrincipal principal, UserAdminService admin, CancellationToken ct) =>
            ToResult(await admin.UpdateAsync(principal.GetUserId(), id, body, ct), created: false));

        return app;
    }

    private static IResult ToResult(AdminResult result, bool created)
    {
        if (result.ValidationErrors is not null)
            return Results.ValidationProblem(result.ValidationErrors);

        return result.Error switch
        {
            AdminError.NotFound => Results.NotFound(),
            AdminError.EmailAlreadyExists => Results.Problem(
                title: "Esiste già un account con questa email.", statusCode: StatusCodes.Status409Conflict),
            AdminError.CannotChangeOwnAccess => Results.Problem(
                title: "Non puoi disattivare o togliere i permessi di amministratore al tuo account.",
                statusCode: StatusCodes.Status409Conflict),
            _ when created => Results.Created($"/api/admin/users/{result.User!.Id}", result.User),
            _ => Results.Ok(result.User),
        };
    }
}
