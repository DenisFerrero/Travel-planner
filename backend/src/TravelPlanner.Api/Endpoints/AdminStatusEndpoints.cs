using TravelPlanner.Api.Auth;
using TravelPlanner.Api.Status;

namespace TravelPlanner.Api.Endpoints;

public static class AdminStatusEndpoints
{
    public static IEndpointRouteBuilder MapAdminStatusEndpoints(this IEndpointRouteBuilder app)
    {
        // "refresh=true" (pulsante Ricontrolla) rifà i controlli invece di riusare quelli degli ultimi secondi.
        app.MapGet("/api/admin/status", async (bool? refresh, SystemStatusService status, CancellationToken ct) =>
                Results.Ok(await status.GetAsync(refresh == true, ct)))
            .WithTags("Amministrazione")
            .RequireAuthorization(AuthPolicies.Admin);
        return app;
    }
}
