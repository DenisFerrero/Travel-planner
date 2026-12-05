using System.Security.Claims;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Options;
using TravelPlanner.Api.Auth;
using TravelPlanner.Application.Photos;
using TravelPlanner.Application.Trips;

namespace TravelPlanner.Api.Endpoints;

/// <summary>Foto del viaggio nell'album Immich.</summary>
public static class PhotoEndpoints
{
    public static IEndpointRouteBuilder MapPhotoEndpoints(this IEndpointRouteBuilder app)
    {
        app.MapGet("/api/trips/{id:guid}/photos", async (Guid id, ClaimsPrincipal user, PhotoService service, CancellationToken ct) =>
            (await service.ListAsync(user.GetUserId(), id, ct)).ToHttpResult())
            .WithTags("Foto")
            .RequireAuthorization();

        // Caricamento multipart: campo "file" e, facoltativa, la data del file sul telefono (modifiedAt, ISO 8601).
        // Solo qui la richiesta può superare i 30 MB predefiniti di Kestrel, fino al limite dei video più il margine del
        // modulo; il file sta su disco (ASPNETCORE_TEMP) mentre arriva, non in memoria.
        var uploadLimit = app.ServiceProvider.GetRequiredService<IOptions<PhotosOptions>>().Value.MaxUploadBytes + 1024 * 1024;
        app.MapPost("/api/trips/{id:guid}/photos", async (Guid id, IFormFile file, [FromForm] DateTimeOffset? modifiedAt, ClaimsPrincipal user,
                PhotoService service, CancellationToken ct) =>
            {
                await using var content = file.OpenReadStream();
                return (await service.UploadAsync(user.GetUserId(), id, content, file.FileName, file.Length, modifiedAt, ct)).ToHttpResult();
            })
            .WithTags("Foto")
            .RequireAuthorization()
            .RequireRateLimiting(RateLimitPolicies.Upload)
            .DisableAntiforgery()
            .WithMetadata(new RequestSizeLimitAttribute(uploadLimit))
            .WithFormOptions(multipartBodyLengthLimit: uploadLimit);

        // Galleria per persona o per giornata: impostazione del viaggio, la cambia chi può modificarlo.
        app.MapPut("/api/trips/{id:guid}/photo-grouping", async (Guid id, PhotoGroupingInput body, ClaimsPrincipal user, TripService service, CancellationToken ct) =>
                (await service.SetPhotoGroupingAsync(user.GetUserId(), id, body, ct)).ToHttpResult())
            .WithTags("Foto")
            .RequireAuthorization();

        // Link firmati restituiti dall'elenco: le immagini dell'app li aprono senza token. Il link porta chi l'ha
        // ricevuto ("user"), che deve partecipare ancora al viaggio.
        app.MapGet("/api/photos/{tripId:guid}/{photoId}/{size}", async (Guid tripId, string photoId, string size, Guid? user, long expires, string? signature,
                HttpContext http, PhotoService service, CancellationToken ct) =>
            {
                if (!Enum.TryParse<PhotoSize>(size, ignoreCase: true, out var parsed) || user is not { } userId)
                    return Results.NotFound();
                return (await service.OpenSignedAsync(tripId, photoId, parsed, userId, expires, signature, ct)).ToHttpResult(file =>
                {
                    http.Response.Headers.XContentTypeOptions = "nosniff";
                    http.Response.Headers.CacheControl = "private, max-age=86400";
                    return Results.Stream(file.Content, file.ContentType, enableRangeProcessing: parsed == PhotoSize.Original);
                });
            })
            .WithTags("Foto")
            .AllowAnonymous();

        return app;
    }
}
