using System.Security.Claims;
using TravelPlanner.Api.Auth;
using TravelPlanner.Application.Notifications;

namespace TravelPlanner.Api.Endpoints;

/// <summary>Notifiche nell'app dell'utente corrente.</summary>
public static class NotificationEndpoints
{
    public static IEndpointRouteBuilder MapNotificationEndpoints(this IEndpointRouteBuilder app)
    {
        var notifications = app.MapGroup("/api/notifications").WithTags("Notifiche").RequireAuthorization();

        // Dalla più recente; "before" e "beforeId" = data e id dell'ultima ricevuta, per la pagina successiva.
        notifications.MapGet("/", async (DateTimeOffset? before, Guid? beforeId, int? limit, ClaimsPrincipal user, NotificationService service, CancellationToken ct) =>
            Results.Ok(await service.ListAsync(user.GetUserId(), before, beforeId, limit, ct)));

        notifications.MapGet("/unread", async (ClaimsPrincipal user, NotificationService service, CancellationToken ct) =>
            Results.Ok(await service.UnreadAsync(user.GetUserId(), ct)));

        notifications.MapPost("/read", async (MarkReadInput body, ClaimsPrincipal user, NotificationService service, CancellationToken ct) =>
            Results.Ok(await service.MarkReadAsync(user.GetUserId(), body, ct)));

        return app;
    }
}
