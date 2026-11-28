using System.Security.Claims;
using TravelPlanner.Api.Auth;
using TravelPlanner.Application.Users;

namespace TravelPlanner.Api.Endpoints;

public static class MeEndpoints
{
    public static IEndpointRouteBuilder MapMeEndpoints(this IEndpointRouteBuilder app)
    {
        var group = app.MapGroup("/api/me")
            .WithTags("Profilo")
            .RequireAuthorization();

        group.MapGet("/", async (ClaimsPrincipal principal, UserProfileService profiles, CancellationToken ct) =>
            await profiles.GetAsync(principal.GetUserId(), ct) is { } user ? Results.Ok(user) : Results.NotFound());

        group.MapPatch("/", async (UpdateProfileRequest body, ClaimsPrincipal principal, UserProfileService profiles, CancellationToken ct) =>
        {
            var (user, errors) = await profiles.UpdateAsync(principal.GetUserId(), body, ct);
            if (errors is not null)
                return Results.ValidationProblem(errors);
            return user is not null ? Results.Ok(user) : Results.NotFound();
        });

        return app;
    }
}
