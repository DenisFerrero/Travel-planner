using System.Security.Claims;
using TravelPlanner.Api.Auth;
using TravelPlanner.Application.Notifications;

namespace TravelPlanner.Api.Endpoints;

/// <summary>Notifiche push del telefono o del browser dell'utente corrente (docs/notifiche-push.md).</summary>
public static class PushEndpoints
{
    public static IEndpointRouteBuilder MapPushEndpoints(this IEndpointRouteBuilder app)
    {
        var push = app.MapGroup("/api/push").WithTags("Notifiche").RequireAuthorization();

        // Firebase dell'app Android (null = niente push su Android) e chiave pubblica di Web Push.
        push.MapGet("/config", (PushService service) => Results.Ok(service.Config()));

        // Registrazione a ogni avvio dell'app e quando cambia la lingua: indirizzo, chiavi e lingua del dispositivo.
        push.MapPut("/", async (PushRegistrationInput body, ClaimsPrincipal user, PushService service, CancellationToken ct) =>
            (await service.RegisterAsync(user.GetUserId(), body, ct)).ToHttpResult(_ => Results.NoContent()));

        // Notifiche spente sul dispositivo o uscita dall'account: anche senza sessione, con la chiave del dispositivo.
        push.MapPost("/remove", async (PushRemovalInput body, PushService service, CancellationToken ct) =>
            await service.UnregisterAsync(body, ct) ? Results.NoContent() : Results.NotFound())
            .AllowAnonymous()
            .RequireRateLimiting(RateLimitPolicies.Auth);

        return app;
    }
}
