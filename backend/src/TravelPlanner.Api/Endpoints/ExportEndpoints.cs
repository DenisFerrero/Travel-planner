using System.Security.Claims;
using Microsoft.Net.Http.Headers;
using TravelPlanner.Api.Auth;
using TravelPlanner.Api.Localization;
using TravelPlanner.Application.Exports;

namespace TravelPlanner.Api.Endpoints;

/// <summary>Esportazione del viaggio: calendario (.ics), tracce (.gpx) e programma in PDF.</summary>
public static class ExportEndpoints
{
    public static IEndpointRouteBuilder MapExportEndpoints(this IEndpointRouteBuilder app)
    {
        // Il file è nella lingua di chi chiede il link.
        app.MapPost("/api/trips/{id:guid}/export/{format}/link", async (Guid id, string format, HttpContext http, ClaimsPrincipal user,
                TripExportService service, CancellationToken ct) =>
            (await service.CreateLinkAsync(user.GetUserId(), id, format, http.RequestLanguage(), ct)).ToHttpResult())
            .WithTags("Esportazione")
            .RequireAuthorization();

        // Link temporaneo firmato: si apre nel browser o nell'app del calendario senza token.
        app.MapGet("/api/trips/{id:guid}/export/{format}", async (Guid id, string format, string? lang, Guid? user, long expires, string? signature,
                HttpContext http, TripExportService service, CancellationToken ct) =>
            (await service.OpenSignedAsync(id, format, lang, user ?? Guid.Empty, expires, signature, ct)).ToHttpResult(file =>
            {
                var disposition = new ContentDispositionHeaderValue("attachment");
                disposition.SetHttpFileName(file.FileName);
                http.Response.Headers.ContentDisposition = disposition.ToString();
                http.Response.Headers.CacheControl = "private, no-store";
                return Results.File(file.Content, file.ContentType);
            }))
            .WithTags("Esportazione")
            .AllowAnonymous();

        return app;
    }
}
