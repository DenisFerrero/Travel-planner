using System.Security.Claims;
using Microsoft.Net.Http.Headers;
using TravelPlanner.Api.Auth;
using TravelPlanner.Application.Exports;

namespace TravelPlanner.Api.Endpoints;

/// <summary>Calendario in abbonamento (webcal): il link personale e il file che i calendari riscaricano da soli.</summary>
public static class CalendarFeedEndpoints
{
    public static IEndpointRouteBuilder MapCalendarFeedEndpoints(this IEndpointRouteBuilder app)
    {
        var me = app.MapGroup("/api/me/calendar")
            .WithTags("Calendario in abbonamento")
            .RequireAuthorization();

        me.MapGet("/", async (ClaimsPrincipal user, CalendarFeedService service, CancellationToken ct) =>
            (await service.GetAsync(user.GetUserId(), ct)).ToHttpResult());

        // Crea il link o ne fa uno nuovo (quello di prima smette di funzionare).
        me.MapPost("/", async (ClaimsPrincipal user, CalendarFeedService service, CancellationToken ct) =>
            (await service.CreateAsync(user.GetUserId(), ct)).ToHttpResult());

        me.MapDelete("/", async (ClaimsPrincipal user, CalendarFeedService service, CancellationToken ct) =>
            (await service.RevokeAsync(user.GetUserId(), ct)).ToHttpResult());

        // Senza accesso: la chiave nel percorso vale come password. HEAD perché alcuni calendari controllano prima così.
        app.MapMethods("/api/calendar/{userId:guid}/{key}.ics", [HttpMethods.Get, HttpMethods.Head],
                async (Guid userId, string key, HttpContext http, CalendarFeedService service, CancellationToken ct) =>
            (await service.OpenAsync(userId, key, ct)).ToHttpResult(file =>
            {
                var headers = http.Response.Headers;
                headers.ETag = file.ETag;
                // Il calendario ricontrolla sempre, ma se nulla è cambiato riceve solo "304 Non modificato".
                headers.CacheControl = "private, no-cache";
                var disposition = new ContentDispositionHeaderValue("inline");
                disposition.SetHttpFileName("travel-planner.ics");
                headers.ContentDisposition = disposition.ToString();
                if (http.Request.Headers.IfNoneMatch.Any(value => value?.Split(',').Any(tag => tag.Trim() == file.ETag) == true))
                    return Results.StatusCode(StatusCodes.Status304NotModified);
                return Results.File(file.Content, "text/calendar; charset=utf-8");
            }))
            .WithTags("Calendario in abbonamento")
            .AllowAnonymous();

        return app;
    }
}
