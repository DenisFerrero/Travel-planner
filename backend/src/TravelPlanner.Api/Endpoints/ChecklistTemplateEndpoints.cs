using System.Security.Claims;
using TravelPlanner.Api.Auth;
using TravelPlanner.Application.Trips;

namespace TravelPlanner.Api.Endpoints;

/// <summary>Liste modello personali: le vede e le usa solo chi le ha create.</summary>
public static class ChecklistTemplateEndpoints
{
    public static IEndpointRouteBuilder MapChecklistTemplateEndpoints(this IEndpointRouteBuilder app)
    {
        var templates = app.MapGroup("/api/checklist-templates").WithTags("Liste modello").RequireAuthorization();

        templates.MapGet("/", async (ClaimsPrincipal user, ChecklistTemplateService service, CancellationToken ct) =>
            Results.Ok(await service.ListAsync(user.GetUserId(), ct)));

        templates.MapPost("/", async (ChecklistTemplateInput body, ClaimsPrincipal user, ChecklistTemplateService service, CancellationToken ct) =>
            (await service.CreateAsync(user.GetUserId(), body, ct)).ToHttpResult(t => Results.Created($"/api/checklist-templates/{t.Id}", t)));

        templates.MapPut("/{id:guid}", async (Guid id, ChecklistTemplateInput body, ClaimsPrincipal user, ChecklistTemplateService service, CancellationToken ct) =>
            (await service.UpdateAsync(user.GetUserId(), id, body, ct)).ToHttpResult());

        templates.MapDelete("/{id:guid}", async (Guid id, ClaimsPrincipal user, ChecklistTemplateService service, CancellationToken ct) =>
            await service.DeleteAsync(user.GetUserId(), id, ct) ? Results.NoContent() : Results.NotFound());

        return app;
    }
}
