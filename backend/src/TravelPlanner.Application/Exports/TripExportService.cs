using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using Microsoft.Extensions.Options;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Trips;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Exports;

/// <summary>Programma del viaggio in PDF, stampabile (implementato con QuestPDF nell'infrastruttura).</summary>
public interface ITripPdfRenderer
{
    byte[] Render(TripDto trip, ExportTexts texts, DateTimeOffset now);
}

public record ExportLinkDto(string Url, DateTimeOffset ExpiresAt);

public record ExportFile(byte[] Content, string ContentType, string FileName);

/// <summary>
/// Esportazione del viaggio in calendario (.ics), tracce (.gpx) e PDF. Come per i documenti, l'app chiede un link
/// firmato e lo apre nel browser o nell'app di sistema, che scarica il file senza token.
/// </summary>
public partial class TripExportService(
    TripService trips,
    TripMutator mutator,
    TripDtoBuilder dtos,
    ITripPdfRenderer pdf,
    ISecretHasher signer,
    IOptions<AttachmentOptions> options,
    TimeProvider clock)
{
    public static readonly IReadOnlyDictionary<string, string> Formats = new Dictionary<string, string>
    {
        ["ics"] = "text/calendar; charset=utf-8",
        ["gpx"] = "application/gpx+xml",
        ["pdf"] = "application/pdf",
    };

    public async Task<ServiceResult<ExportLinkDto>> CreateLinkAsync(Guid userId, Guid tripId, string format, string language, CancellationToken ct = default)
    {
        if (await mutator.GetRoleAsync(tripId, userId, ct) is null)
            return ServiceResult<ExportLinkDto>.NotFound();
        if (!Formats.ContainsKey(format))
            return ServiceResult<ExportLinkDto>.Invalid(new() { ["format"] = ["Formato di esportazione non previsto."] });
        var lang = ExportTexts.For(language).Language;
        var unix = clock.GetUtcNow().Add(options.Value.LinkLifetime).ToUnixTimeSeconds();
        var url = $"/api/trips/{tripId}/export/{format}?lang={lang}&user={userId:N}&expires={unix}&signature={Uri.EscapeDataString(Sign(tripId, userId, format, lang, unix))}";
        return ServiceResult<ExportLinkDto>.Ok(new ExportLinkDto(url, DateTimeOffset.FromUnixTimeSeconds(unix)));
    }

    /// <summary>Il link porta chi l'ha chiesto: vale solo finché partecipa ancora al viaggio e ha l'account attivo.</summary>
    public async Task<ServiceResult<ExportFile>> OpenSignedAsync(Guid tripId, string format, string? language, Guid userId, long expires, string? signature,
        CancellationToken ct = default)
    {
        var lang = ExportTexts.For(language).Language;
        var valid = signature is not null
            && Formats.ContainsKey(format)
            && expires >= clock.GetUtcNow().ToUnixTimeSeconds()
            && CryptographicOperations.FixedTimeEquals(Encoding.UTF8.GetBytes(Sign(tripId, userId, format, lang, expires)), Encoding.UTF8.GetBytes(signature));
        if (!valid || !await mutator.StillMemberAsync(tripId, userId, ct))
            return ServiceResult<ExportFile>.Forbidden();
        if (await trips.LoadAsync(tripId, ct) is not { } trip)
            return ServiceResult<ExportFile>.NotFound();

        // Il ruolo non conta: l'esportazione contiene solo ciò che ogni partecipante vede.
        var dto = await dtos.BuildAsync(trip, TripRole.Viewer, callProviders: true, ct);
        var texts = ExportTexts.For(lang);
        var now = clock.GetUtcNow();
        var content = format switch
        {
            "ics" => IcsWriter.Write(dto, texts, now),
            "gpx" => GpxWriter.Write(dto, texts, now),
            _ => pdf.Render(dto, texts, now),
        };
        return ServiceResult<ExportFile>.Ok(new ExportFile(content, Formats[format], $"{FileName(trip.Name)}.{format}"));
    }

    private string Sign(Guid tripId, Guid userId, string format, string lang, long expires) => signer.Hash($"export:{tripId:N}:{userId:N}:{format}:{lang}:{expires}");

    /// <summary>Nome del file dal nome del viaggio: lettere, cifre e trattini.</summary>
    public static string FileName(string name)
    {
        var normalized = new string(name.Normalize(NormalizationForm.FormD).Where(c => char.GetUnicodeCategory(c) != System.Globalization.UnicodeCategory.NonSpacingMark).ToArray());
        var slug = NotAllowed().Replace(normalized.ToLowerInvariant(), "-").Trim('-');
        return slug.Length == 0 ? "viaggio" : slug[..Math.Min(slug.Length, 60)].TrimEnd('-');
    }

    [GeneratedRegex("[^a-z0-9]+")]
    private static partial Regex NotAllowed();
}
