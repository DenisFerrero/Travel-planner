using Microsoft.EntityFrameworkCore;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Photos;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Memories;

/// <summary>Link della pagina ricordo. <see cref="Url"/> è relativo al dominio dell'API (es. "/r/3f9c…").</summary>
public record MemoryLinkDto(
    string Url,
    string Language,
    DateTimeOffset ExpiresAt,
    bool IncludeMap,
    bool IncludePhotos,
    bool IncludeExpenses,
    bool IncludeParticipants,
    bool IncludeNotes,
    PersonDto CreatedBy,
    DateTimeOffset UpdatedAt,
    bool IncludeDiary = false);

/// <summary>Stato della pagina ricordo del viaggio: <see cref="Link"/> nullo se non c'è.</summary>
public record MemorySettingsDto(bool PhotosAvailable, int[] LifetimeDays, MemoryLinkDto? Link);

/// <summary>
/// Crea o aggiorna il link. <see cref="Days"/>: durata da adesso (7, 30 o 365 giorni). <see cref="Regenerate"/>: link
/// nuovo, quello di prima smette di funzionare. I campi assenti restano come sono (o ai valori iniziali).
/// </summary>
public record MemoryInput(
    int? Days,
    string? Language,
    bool? IncludeMap,
    bool? IncludePhotos,
    bool? IncludeExpenses,
    bool? IncludeParticipants,
    bool? IncludeNotes,
    bool? Regenerate,
    bool? IncludeDiary = null);

public enum MemoryPageStatus
{
    Ok,
    NotFound,
    Expired,
}

public record MemoryPageResult(MemoryPageStatus Status, string Html);

/// <summary>
/// Pagina ricordo: un link in sola lettura per mostrare il viaggio a chi non ha l'app. La gestisce chi può modificare
/// il viaggio; la pagina si apre senza accesso, solo con il token del link, e contiene il programma più ciò che è stato
/// scelto (mappa, foto, totale delle spese, nomi). Mai email, documenti, scontrini o conti tra le persone.
/// </summary>
public class MemoryService(IAppDbContext db, TripService trips, TripMutator mutator, TripDtoBuilder dtos, PhotoService photos, ISecretHasher signer, TimeProvider clock)
{
    public static readonly string[] Languages = ["it", "en", "es"];

    /// <summary>Lunghezza del token nel link: 32 caratteri esadecimali, 128 bit.</summary>
    private const int TokenLength = 32;

    public async Task<ServiceResult<MemorySettingsDto>> GetAsync(Guid userId, Guid tripId, CancellationToken ct = default)
    {
        if (await CheckRoleAsync(tripId, userId, ct) is { } denied)
            return denied;
        var memory = await db.TripMemories.AsNoTracking().FirstOrDefaultAsync(m => m.TripId == tripId, ct);
        return ServiceResult<MemorySettingsDto>.Ok(await DtoAsync(memory, ct));
    }

    public async Task<ServiceResult<MemorySettingsDto>> SaveAsync(Guid userId, Guid tripId, MemoryInput input, CancellationToken ct = default)
    {
        if (await CheckRoleAsync(tripId, userId, ct) is { } denied)
            return denied;
        var errors = new ValidationErrors();
        errors.Require(input.Days is null || TripMemory.LifetimeDays.Contains(input.Days.Value), "days",
            $"Scegli per quanti giorni vale il link: {string.Join(", ", TripMemory.LifetimeDays)}.");
        errors.Require(input.Language is null || Languages.Contains(input.Language), "language",
            $"Lingua non supportata. Valori ammessi: {string.Join(", ", Languages)}.");
        if (errors.Any)
            return ServiceResult<MemorySettingsDto>.Invalid(errors.ToDictionary());

        var now = clock.GetUtcNow();
        var memory = await db.TripMemories.FirstOrDefaultAsync(m => m.TripId == tripId, ct);
        if (memory is null)
        {
            memory = new TripMemory { TripId = tripId, TokenHash = "", Language = "it", CreatedByUserId = userId, CreatedAt = now, ExpiresAt = now.AddDays(30) };
            db.TripMemories.Add(memory);
            input = input with { Regenerate = true };
        }
        if (input.Regenerate == true)
        {
            // Nuovo seme = nuovo token: il link di prima non porta più a niente.
            memory.TokenSeed = Guid.NewGuid();
            memory.TokenHash = LookupHash(Token(memory.TokenSeed));
            memory.CreatedByUserId = userId;
            memory.CreatedAt = now;
        }
        if (input.Days is { } days)
            memory.ExpiresAt = now.AddDays(days);
        memory.Language = input.Language ?? memory.Language;
        memory.IncludeMap = input.IncludeMap ?? memory.IncludeMap;
        memory.IncludePhotos = input.IncludePhotos ?? memory.IncludePhotos;
        memory.IncludeExpenses = input.IncludeExpenses ?? memory.IncludeExpenses;
        memory.IncludeParticipants = input.IncludeParticipants ?? memory.IncludeParticipants;
        memory.IncludeNotes = input.IncludeNotes ?? memory.IncludeNotes;
        memory.IncludeDiary = input.IncludeDiary ?? memory.IncludeDiary;
        memory.UpdatedAt = now;
        await db.SaveChangesAsync(ct);
        return ServiceResult<MemorySettingsDto>.Ok(await DtoAsync(memory, ct));
    }

    public async Task<ServiceResult<MemorySettingsDto>> DeleteAsync(Guid userId, Guid tripId, CancellationToken ct = default)
    {
        if (await CheckRoleAsync(tripId, userId, ct) is { } denied)
            return denied;
        await db.TripMemories.Where(m => m.TripId == tripId).ExecuteDeleteAsync(ct);
        return ServiceResult<MemorySettingsDto>.Ok(await DtoAsync(null, ct));
    }

    /// <summary>
    /// Pagina pubblica dal token del link. <paramref name="language"/>: lingua scelta da chi guarda (altrimenti quella
    /// del link, o per i link sconosciuti <paramref name="fallbackLanguage"/>).
    /// </summary>
    public async Task<MemoryPageResult> OpenAsync(string token, string? language, string fallbackLanguage, MemoryMapTiles tiles, string nonce, CancellationToken ct = default)
    {
        var chosen = language is not null && Languages.Contains(language) ? language : null;
        var memory = token.Length == TokenLength && token.All(char.IsAsciiHexDigitLower)
            ? await db.TripMemories.AsNoTracking().FirstOrDefaultAsync(m => m.TokenHash == LookupHash(token), ct)
            : null;
        if (memory is null)
        {
            var t = MemoryTexts.For(chosen ?? fallbackLanguage);
            return new MemoryPageResult(MemoryPageStatus.NotFound, MemoryPage.Message(t, t.NotFoundTitle, t.NotFoundBody));
        }
        var texts = MemoryTexts.For(chosen ?? memory.Language);
        if (memory.ExpiresAt < clock.GetUtcNow())
            return new MemoryPageResult(MemoryPageStatus.Expired, MemoryPage.Message(texts, texts.ExpiredTitle, texts.ExpiredBody));
        if (await trips.LoadAsync(memory.TripId, ct) is not { } trip)
            return new MemoryPageResult(MemoryPageStatus.NotFound, MemoryPage.Message(texts, texts.NotFoundTitle, texts.NotFoundBody));

        // Come per l'esportazione, il ruolo non conta: la pagina sceglie da sé cosa mostrare.
        var dto = await dtos.BuildAsync(trip, TripRole.Viewer, callProviders: true, ct);
        var list = memory.IncludePhotos ? await photos.ListForMemoryAsync(memory.TripId, ct) : null;
        return new MemoryPageResult(MemoryPageStatus.Ok, MemoryPage.Render(dto, memory, list, texts, tiles, nonce));
    }

    private async Task<ServiceResult<MemorySettingsDto>?> CheckRoleAsync(Guid tripId, Guid userId, CancellationToken ct) =>
        await mutator.GetRoleAsync(tripId, userId, ct) switch
        {
            null => ServiceResult<MemorySettingsDto>.NotFound(),
            < TripRole.Editor => ServiceResult<MemorySettingsDto>.Forbidden(),
            _ => null,
        };

    private async Task<MemorySettingsDto> DtoAsync(TripMemory? memory, CancellationToken ct)
    {
        MemoryLinkDto? link = null;
        if (memory is not null)
        {
            var author = await db.Users.AsNoTracking().Where(u => u.Id == memory.CreatedByUserId).Select(u => u.DisplayName).FirstOrDefaultAsync(ct) ?? "";
            var isMember = await db.TripMembers.AnyAsync(m => m.TripId == memory.TripId && m.UserId == memory.CreatedByUserId, ct);
            link = new MemoryLinkDto($"/r/{Token(memory.TokenSeed)}", memory.Language, memory.ExpiresAt, memory.IncludeMap, memory.IncludePhotos,
                memory.IncludeExpenses, memory.IncludeParticipants, memory.IncludeNotes, new PersonDto(memory.CreatedByUserId, author, isMember), memory.UpdatedAt,
                memory.IncludeDiary);
        }
        return new MemorySettingsDto(photos.Enabled, TripMemory.LifetimeDays, link);
    }

    /// <summary>Token del link, ricavato dal seme con il segreto del server: senza il segreto, il database non basta a ricostruirlo.</summary>
    private string Token(Guid seed) => signer.Hash($"memory:{seed:N}")[..TokenLength].ToLowerInvariant();

    private string LookupHash(string token) => signer.Hash($"memory-token:{token}");
}
