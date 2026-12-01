using System.Security.Claims;
using Microsoft.AspNetCore.Mvc;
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
        app.MapPost("/api/trips/{id:guid}/photos", async (Guid id, IFormFile file, [FromForm] DateTimeOffset? modifiedAt, ClaimsPrincipal user,
                PhotoService service, CancellationToken ct) =>
            {
                await using var content = file.OpenReadStream();
                return (await service.UploadAsync(user.GetUserId(), id, content, file.FileName, file.Length, modifiedAt, ct)).ToHttpResult();
            })
            .WithTags("Foto")
            .RequireAuthorization()
            .DisableAntiforgery();

        // Galleria per persona o per giornata: impostazione del viaggio, la cambia chi può modificarlo.
        app.MapPut("/api/trips/{id:guid}/photo-grouping", async (Guid id, PhotoGroupingInput body, ClaimsPrincipal user, TripService service, CancellationToken ct) =>
                (await service.SetPhotoGroupingAsync(user.GetUserId(), id, body, ct)).ToHttpResult())
            .WithTags("Foto")
            .RequireAuthorization();

        // Link firmati restituiti dall'elenco: le immagini dell'app li aprono senza token.
        app.MapGet("/api/photos/{tripId:guid}/{photoId}/{size}", async (Guid tripId, string photoId, string size, long expires, string? signature,
                HttpContext http, PhotoService service, CancellationToken ct) =>
            {
                if (!Enum.TryParse<PhotoSize>(size, ignoreCase: true, out var parsed))
                    return Results.NotFound();
                return (await service.OpenSignedAsync(tripId, photoId, parsed, expires, signature, ct)).ToHttpResult(file =>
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
