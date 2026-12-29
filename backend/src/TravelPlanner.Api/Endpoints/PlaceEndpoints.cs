using System.Security.Claims;
using TravelPlanner.Api.Auth;
using TravelPlanner.Api.Localization;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Places;
using TravelPlanner.Domain.Places;

namespace TravelPlanner.Api.Endpoints;

public static class PlaceEndpoints
{
    public static IEndpointRouteBuilder MapPlaceEndpoints(this IEndpointRouteBuilder app)
    {
        var places = app.MapGroup("/api/places").WithTags("Luoghi").RequireAuthorization();

        places.MapGet("/", async (
            ClaimsPrincipal user,
            PlaceService service,
            CancellationToken ct,
            string? q,
            PlaceCategory? category,
            string? tag,
            Guid? collectionId,
            double? minLon,
            double? minLat,
            double? maxLon,
            double? maxLat,
            double? nearLat,
            double? nearLon,
            double? radiusKm,
            int? limit) =>
        {
            var query = new PlaceQuery(q, category, tag, collectionId, minLon, minLat, maxLon, maxLat, nearLat, nearLon, radiusKm, limit);
            return (await service.ListAsync(user.GetUserId(), query, ct)).ToHttpResult();
        });

        // Importazione da file in due passi: anteprima (multipart, campo "file") e salvataggio dei luoghi scelti.
        places.MapPost("/import/preview", async (IFormFile file, ClaimsPrincipal user, PlaceImportService service, HttpContext http, CancellationToken ct) =>
            {
                if (file.Length > PlaceFileReader.MaxFileBytes)
                    return Results.ValidationProblem(new Dictionary<string, string[]> { ["file"] = ["Il file è troppo grande (massimo 10 MB)."] });
                // Lo stream del modulo (oltre i 64 KB ASP.NET lo tiene su disco): niente copia in memoria.
                await using var content = file.OpenReadStream();
                return (await service.PreviewAsync(user.GetUserId(), content, file.FileName, http.RequestLanguage(), ct)).ToHttpResult();
            })
            .RequireRateLimiting(RateLimitPolicies.Upload)
            .DisableAntiforgery();

        places.MapPost("/import", async (PlaceImportInput body, ClaimsPrincipal user, PlaceImportService service, CancellationToken ct) =>
            (await service.ImportAsync(user.GetUserId(), body, ct)).ToHttpResult());

        // Un link o un testo condiviso da un'altra app (Google Maps, OpenStreetMap…): che luogo è.
        places.MapPost("/resolve-link", async (SharedTextInput body, SharedPlaceService service, CancellationToken ct) =>
                (await service.ResolveAsync(body.Text, ct)).ToHttpResult())
            .RequireRateLimiting(RateLimitPolicies.Geocoding);

        // Voti e viaggi dei luoghi salvati (dalle tappe visitate o votate dei viaggi a cui si partecipa).
        places.MapGet("/visits", async (ClaimsPrincipal user, PlaceVisitService service, CancellationToken ct) =>
            Results.Ok(await service.ListAsync(user.GetUserId(), ct)));

        places.MapGet("/{id:guid}", async (Guid id, ClaimsPrincipal user, PlaceService service, CancellationToken ct) =>
            await service.GetAsync(user.GetUserId(), id, ct) is { } place ? Results.Ok(place) : Results.NotFound());

        places.MapPost("/", async (PlaceInput body, ClaimsPrincipal user, PlaceService service, CancellationToken ct) =>
            (await service.CreateAsync(user.GetUserId(), body, ct)).ToHttpResult(p => Results.Created($"/api/places/{p.Id}", p)));

        places.MapPut("/{id:guid}", async (Guid id, PlaceInput body, ClaimsPrincipal user, PlaceService service, CancellationToken ct) =>
            (await service.UpdateAsync(user.GetUserId(), id, body, ct)).ToHttpResult());

        places.MapDelete("/{id:guid}", async (Guid id, ClaimsPrincipal user, PlaceService service, CancellationToken ct) =>
            await service.DeleteAsync(user.GetUserId(), id, ct) ? Results.NoContent() : Results.NotFound());

        var collections = app.MapGroup("/api/collections").WithTags("Collezioni").RequireAuthorization();

        collections.MapGet("/", async (ClaimsPrincipal user, CollectionService service, CancellationToken ct) =>
            Results.Ok(await service.ListAsync(user.GetUserId(), ct)));

        collections.MapPost("/", async (CollectionInput body, ClaimsPrincipal user, CollectionService service, CancellationToken ct) =>
            (await service.CreateAsync(user.GetUserId(), body, ct)).ToHttpResult(c => Results.Created($"/api/collections/{c.Id}", c)));

        collections.MapPut("/{id:guid}", async (Guid id, CollectionInput body, ClaimsPrincipal user, CollectionService service, CancellationToken ct) =>
            (await service.UpdateAsync(user.GetUserId(), id, body, ct)).ToHttpResult());

        collections.MapDelete("/{id:guid}", async (Guid id, ClaimsPrincipal user, CollectionService service, CancellationToken ct) =>
            await service.DeleteAsync(user.GetUserId(), id, ct) ? Results.NoContent() : Results.NotFound());

        collections.MapPut("/{id:guid}/places/{placeId:guid}", async (Guid id, Guid placeId, ClaimsPrincipal user, CollectionService service, CancellationToken ct) =>
            await service.AddPlaceAsync(user.GetUserId(), id, placeId, ct) ? Results.NoContent() : Results.NotFound());

        collections.MapDelete("/{id:guid}/places/{placeId:guid}", async (Guid id, Guid placeId, ClaimsPrincipal user, CollectionService service, CancellationToken ct) =>
            await service.RemovePlaceAsync(user.GetUserId(), id, placeId, ct) ? Results.NoContent() : Results.NotFound());

        var tags = app.MapGroup("/api/tags").WithTags("Tag").RequireAuthorization();

        tags.MapGet("/", async (ClaimsPrincipal user, CollectionService service, CancellationToken ct) =>
            Results.Ok(await service.ListTagsAsync(user.GetUserId(), ct)));

        tags.MapDelete("/{id:guid}", async (Guid id, ClaimsPrincipal user, CollectionService service, CancellationToken ct) =>
            await service.DeleteTagAsync(user.GetUserId(), id, ct) ? Results.NoContent() : Results.NotFound());

        // Per utente: senza limite un solo account potrebbe far bloccare l'indirizzo del server dall'istanza pubblica di Photon.
        var geocoding = app.MapGroup("/api/geocoding").WithTags("Ricerca luoghi").RequireAuthorization()
            .RequireRateLimiting(RateLimitPolicies.Geocoding);

        geocoding.MapGet("/search", async (string? q, double? lat, double? lon, int? limit, IGeocodingService geocoder, HttpContext http, CancellationToken ct) =>
        {
            if (string.IsNullOrWhiteSpace(q) || q.Trim().Length < 2)
                return Results.ValidationProblem(new Dictionary<string, string[]> { ["q"] = ["Scrivi almeno 2 caratteri da cercare."] });
            if ((lat is null) != (lon is null))
                return Results.ValidationProblem(new Dictionary<string, string[]> { ["near"] = ["Specifica sia lat sia lon."] });
            return await Geocode(async () => Results.Ok(await geocoder.SearchAsync(q.Trim(), lat, lon, Math.Clamp(limit ?? 10, 1, 25), http.RequestLanguage(), ct)));
        });

        geocoding.MapGet("/reverse", async (double lat, double lon, IGeocodingService geocoder, HttpContext http, CancellationToken ct) =>
        {
            if (lat is < -90 or > 90 || lon is < -180 or > 180)
                return Results.ValidationProblem(new Dictionary<string, string[]> { ["coordinates"] = ["Coordinate non valide."] });
            return await Geocode(async () => await geocoder.ReverseAsync(lat, lon, http.RequestLanguage(), ct) is { } result ? Results.Ok(result) : Results.NotFound());
        });

        // Cosa c'è qui vicino: categoria intorno a un punto; date e minute (ora locale) per sapere se è aperto.
        geocoding.MapGet("/nearby", async (double lat, double lon, string? category, int? radius, DateOnly? date, int? minute,
            NearbyService service, HttpContext http, CancellationToken ct) =>
        {
            if (!Enum.TryParse<NearbyCategory>(category, ignoreCase: true, out var parsed) || !Enum.IsDefined(parsed))
                return Results.ValidationProblem(new Dictionary<string, string[]> { ["category"] = ["Categoria non prevista."] });
            return await Geocode(async () =>
                (await service.SearchAsync(lat, lon, parsed, radius, date, minute, http.RequestLanguage(), ct)).ToHttpResult());
        });

        return app;
    }

    private static async Task<IResult> Geocode(Func<Task<IResult>> action)
    {
        try
        {
            return await action();
        }
        catch (GeocodingUnavailableException e)
        {
            return Results.Problem(title: e.Message, statusCode: StatusCodes.Status503ServiceUnavailable);
        }
    }
}
