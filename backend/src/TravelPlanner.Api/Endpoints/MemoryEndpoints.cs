using System.Security.Claims;
using System.Security.Cryptography;
using Microsoft.Extensions.Options;
using TravelPlanner.Api.Auth;
using TravelPlanner.Api.Localization;
using TravelPlanner.Application.Memories;

namespace TravelPlanner.Api.Endpoints;

/// <summary>Pagina ricordo del viaggio: gestione del link (chi può modificare il viaggio) e pagina pubblica.</summary>
public static class MemoryEndpoints
{
    /// <summary>Tile predefiniti, gli stessi dell'app quando il server non ne indica altri.</summary>
    public const string DefaultTiles = "https://tile.openstreetmap.org/{z}/{x}/{y}.png";

    public static IEndpointRouteBuilder MapMemoryEndpoints(this IEndpointRouteBuilder app)
    {
        app.MapGet("/api/trips/{id:guid}/memory", async (Guid id, ClaimsPrincipal user, MemoryService service, CancellationToken ct) =>
            (await service.GetAsync(user.GetUserId(), id, ct)).ToHttpResult())
            .WithTags("Pagina ricordo")
            .RequireAuthorization();

        app.MapPut("/api/trips/{id:guid}/memory", async (Guid id, MemoryInput input, ClaimsPrincipal user, MemoryService service, CancellationToken ct) =>
            (await service.SaveAsync(user.GetUserId(), id, input, ct)).ToHttpResult())
            .WithTags("Pagina ricordo")
            .RequireAuthorization();

        app.MapDelete("/api/trips/{id:guid}/memory", async (Guid id, ClaimsPrincipal user, MemoryService service, CancellationToken ct) =>
            (await service.DeleteAsync(user.GetUserId(), id, ct)).ToHttpResult())
            .WithTags("Pagina ricordo")
            .RequireAuthorization();

        // Pagina pubblica: basta il token. Fuori da /api perché è un indirizzo da condividere (Caddy inoltra /r/* all'API).
        app.MapGet("/r/{token}", async (string token, string? lang, HttpContext http, MemoryService service, IOptions<BasemapOptions> map,
                CancellationToken ct) =>
            {
                var nonce = Convert.ToBase64String(RandomNumberGenerator.GetBytes(16));
                var tiles = string.IsNullOrWhiteSpace(map.Value.TileUrl)
                    ? new MemoryMapTiles(DefaultTiles, "© OpenStreetMap")
                    : new MemoryMapTiles(map.Value.TileUrl, map.Value.TileAttribution);
                var page = await service.OpenAsync(token, lang, http.RequestLanguage(), tiles, nonce, ct);

                var headers = http.Response.Headers;
                headers.CacheControl = "private, no-store";
                headers["X-Robots-Tag"] = "noindex, nofollow";
                headers["Referrer-Policy"] = "no-referrer";
                headers.XContentTypeOptions = "nosniff";
                headers.XFrameOptions = "DENY";
                headers.ContentSecurityPolicy =
                    $"default-src 'none'; script-src 'nonce-{nonce}' https://cdnjs.cloudflare.com; style-src 'unsafe-inline' https://cdnjs.cloudflare.com; " +
                    "img-src * data:; font-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'";
                var status = page.Status switch
                {
                    MemoryPageStatus.Ok => StatusCodes.Status200OK,
                    MemoryPageStatus.Expired => StatusCodes.Status410Gone,
                    _ => StatusCodes.Status404NotFound,
                };
                return Results.Content(page.Html, "text/html; charset=utf-8", statusCode: status);
            })
            .WithTags("Pagina ricordo")
            .AllowAnonymous()
            .ExcludeFromDescription();

        return app;
    }
}
