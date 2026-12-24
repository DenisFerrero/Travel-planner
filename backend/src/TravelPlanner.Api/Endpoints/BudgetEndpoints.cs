using System.Security.Claims;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Net.Http.Headers;
using TravelPlanner.Api.Auth;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Trips;

namespace TravelPlanner.Api.Endpoints;

/// <summary>Spese e documenti allegati del viaggio.</summary>
public static class BudgetEndpoints
{
    public static IEndpointRouteBuilder MapBudgetEndpoints(this IEndpointRouteBuilder app)
    {
        var trips = app.MapGroup("/api/trips/{id:guid}").WithTags("Spese e documenti").RequireAuthorization();

        trips.MapPut("/budget", async (Guid id, BudgetInput body, ClaimsPrincipal user, TripService service, CancellationToken ct) =>
            (await service.SetBudgetAsync(user.GetUserId(), id, body, ct)).ToHttpResult());

        trips.MapPost("/expenses", async (Guid id, ExpenseInput body, ClaimsPrincipal user, ExpenseService service, CancellationToken ct) =>
            (await service.CreateAsync(user.GetUserId(), id, body, ct)).ToHttpResult());

        trips.MapPut("/expenses/{expenseId:guid}", async (Guid id, Guid expenseId, ExpenseInput body, ClaimsPrincipal user, ExpenseService service, CancellationToken ct) =>
            (await service.UpdateAsync(user.GetUserId(), id, expenseId, body, ct)).ToHttpResult());

        trips.MapDelete("/expenses/{expenseId:guid}", async (Guid id, Guid expenseId, ClaimsPrincipal user, ExpenseService service, CancellationToken ct) =>
            (await service.DeleteAsync(user.GetUserId(), id, expenseId, ct)).ToHttpResult());

        // Caricamento multipart: campo "file" più collegamenti facoltativi (dayId, stopId, lodgingId, expenseId, journeyLegId)
        // e l'identificativo dato dall'app (attachmentId): lo stesso file inviato di nuovo dalla coda offline non si duplica.
        trips.MapPost("/attachments", async (Guid id, IFormFile file, [FromForm] Guid? attachmentId, [FromForm] Guid? dayId, [FromForm] Guid? stopId,
                [FromForm] Guid? lodgingId, [FromForm] Guid? expenseId, [FromForm] Guid? journeyLegId, ClaimsPrincipal user, AttachmentService service,
                CancellationToken ct) =>
            {
                await using var content = file.OpenReadStream();
                var links = new AttachmentLinks(dayId, stopId, lodgingId, expenseId, journeyLegId);
                return (await service.UploadAsync(user.GetUserId(), id, content, file.FileName, file.Length, links, ct, attachmentId))
                    .ToHttpResult();
            })
            .RequireRateLimiting(RateLimitPolicies.Upload)
            .DisableAntiforgery();

        trips.MapPut("/attachments/{attachmentId:guid}", async (Guid id, Guid attachmentId, AttachmentLinks body, ClaimsPrincipal user, AttachmentService service, CancellationToken ct) =>
            (await service.UpdateLinksAsync(user.GetUserId(), id, attachmentId, body, ct)).ToHttpResult());

        trips.MapDelete("/attachments/{attachmentId:guid}", async (Guid id, Guid attachmentId, ClaimsPrincipal user, AttachmentService service, CancellationToken ct) =>
            (await service.DeleteAsync(user.GetUserId(), id, attachmentId, ct)).ToHttpResult());

        trips.MapGet("/attachments/{attachmentId:guid}/content", async (Guid id, Guid attachmentId, bool? download, HttpContext http, ClaimsPrincipal user,
                AttachmentService service, CancellationToken ct) =>
            File(await service.OpenAsync(user.GetUserId(), id, attachmentId, ct), download == true, http));

        trips.MapPost("/attachments/{attachmentId:guid}/link", async (Guid id, Guid attachmentId, ClaimsPrincipal user, AttachmentService service, CancellationToken ct) =>
            (await service.CreateLinkAsync(user.GetUserId(), id, attachmentId, ct)).ToHttpResult());

        // Link temporaneo firmato: si apre nel browser senza token (scade dopo pochi minuti).
        app.MapGet("/api/attachments/{attachmentId:guid}/content", async (Guid attachmentId, Guid? user, long expires, string? signature, bool? download, HttpContext http,
                AttachmentService service, CancellationToken ct) =>
            File(await service.OpenSignedAsync(attachmentId, user ?? Guid.Empty, expires, signature, ct), download == true, http))
            .WithTags("Spese e documenti")
            .AllowAnonymous();

        return app;
    }

    private static IResult File(ServiceResult<AttachmentContent> result, bool download, HttpContext http) => result.ToHttpResult(file =>
    {
        // In linea i PDF e le immagini si aprono nel browser; con download=true si salvano col nome originale.
        var disposition = new ContentDispositionHeaderValue(download ? "attachment" : "inline");
        disposition.SetHttpFileName(file.FileName);
        http.Response.Headers.ContentDisposition = disposition.ToString();
        http.Response.Headers.XContentTypeOptions = "nosniff";
        http.Response.Headers.CacheControl = "private, no-store";
        return Results.Stream(file.Content, file.ContentType, enableRangeProcessing: true);
    });
}
