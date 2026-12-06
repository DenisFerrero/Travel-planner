using System.Security.Claims;
using Microsoft.AspNetCore.Http.Features;
using TravelPlanner.Api.Auth;
using TravelPlanner.Application.Trips;
using TravelPlanner.Application.Users;

namespace TravelPlanner.Api.Endpoints;

public static class MeEndpoints
{
    public static IEndpointRouteBuilder MapMeEndpoints(this IEndpointRouteBuilder app)
    {
        var group = app.MapGroup("/api/me")
            .WithTags("Profilo")
            .RequireAuthorization();

        group.MapGet("/", async (ClaimsPrincipal principal, UserProfileService profiles, CancellationToken ct) =>
            await profiles.GetAsync(principal.GetUserId(), ct) is { } user ? Results.Ok(user) : Results.NotFound());

        group.MapPatch("/", async (UpdateProfileRequest body, ClaimsPrincipal principal, UserProfileService profiles, CancellationToken ct) =>
        {
            var (user, errors) = await profiles.UpdateAsync(principal.GetUserId(), body, ct);
            if (errors is not null)
                return Results.ValidationProblem(errors);
            return user is not null ? Results.Ok(user) : Results.NotFound();
        });

        // Casa: da dove si parte per il primo spostamento di un viaggio; la posizione resta alla persona.
        group.MapPut("/home", async (HomeInput body, ClaimsPrincipal principal, UserProfileService profiles, CancellationToken ct) =>
        {
            var (user, errors) = await profiles.SetHomeAsync(principal.GetUserId(), body, ct);
            if (errors is not null)
                return Results.ValidationProblem(errors);
            return user is not null ? Results.Ok(user) : Results.NotFound();
        });
        group.MapDelete("/home", async (ClaimsPrincipal principal, UserProfileService profiles, CancellationToken ct) =>
            await profiles.ClearHomeAsync(principal.GetUserId(), ct) is { } user ? Results.Ok(user) : Results.NotFound());

        // Documenti per viaggiare (tipo, paese, scadenza): l'elenco intero ogni volta.
        group.MapPut("/documents", async (List<TravelDocumentInput> body, ClaimsPrincipal principal, UserProfileService profiles, CancellationToken ct) =>
        {
            var (user, errors) = await profiles.SetDocumentsAsync(principal.GetUserId(), body, ct);
            if (errors is not null)
                return Results.ValidationProblem(errors);
            return user is not null ? Results.Ok(user) : Results.NotFound();
        });

        // Esporta i miei dati: un link firmato e breve, che si apre nel browser (archivio ZIP scritto mentre si scarica).
        group.MapPost("/export/link", async (ClaimsPrincipal principal, AccountExportService export, CancellationToken ct) =>
            await export.CreateLinkAsync(principal.GetUserId(), ct) is { } link ? Results.Ok(link) : Results.NotFound());

        app.MapGet("/api/me/export/{userId:guid}", async (Guid userId, long expires, string? signature, HttpContext http,
                AccountExportService export, CancellationToken ct) =>
            (await export.OpenSignedAsync(userId, expires, signature, ct)).ToHttpResult(archive =>
            {
                http.Response.Headers.CacheControl = "private, no-store";
                // Su un flusso che non si riavvolge ZipArchive scrive ancora qualche intestazione in modo sincrono.
                http.Features.Get<IHttpBodyControlFeature>()!.AllowSynchronousIO = true;
                return Results.Stream(stream => export.WriteAsync(archive.UserId, stream, http.RequestAborted), "application/zip", archive.FileName);
            }))
            .WithTags("Profilo")
            .AllowAnonymous();

        // Elimina l'account: prima cosa succede (viaggi, saldi, foto), poi l'eliminazione con il nome scritto per conferma.
        group.MapGet("/deletion", async (ClaimsPrincipal principal, AccountDeletionService deletion, CancellationToken ct) =>
            await deletion.PreviewAsync(principal.GetUserId(), ct) is { } preview ? Results.Ok(preview) : Results.NotFound());

        group.MapPost("/delete", async (AccountDeletionInput body, ClaimsPrincipal principal, AccountDeletionService deletion, CancellationToken ct) =>
            (await deletion.DeleteAsync(principal.GetUserId(), body, ct)).ToHttpResult(_ => Results.NoContent()));

        return app;
    }
}
