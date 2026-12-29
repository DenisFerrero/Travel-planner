using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using TravelPlanner.Application.Common;

namespace TravelPlanner.Application.Places;

public class SharedLinkOptions
{
    public const string SectionName = "Places";

    /// <summary>
    /// Apre i link brevi di Google Maps per sapere dove portano (Google vede l'indirizzo del server). Spento, resta la
    /// ricerca del nome scritto accanto al link.
    /// </summary>
    public bool ResolveShortLinks { get; set; } = true;

    public TimeSpan ShortLinkTimeout { get; set; } = TimeSpan.FromSeconds(5);
}

/// <summary>Dove porta un link breve, senza aprire la pagina di arrivo; null se non porta a Google Maps.</summary>
public interface IShortLinkResolver
{
    Task<Uri?> ResolveAsync(Uri link, CancellationToken ct);
}

public record SharedTextInput(string? Text);

/// <summary>Un testo o un link condiviso da un'altra app: che luogo è.</summary>
public class SharedPlaceService(IShortLinkResolver shortLinks, IOptions<SharedLinkOptions> options, ILogger<SharedPlaceService> logger)
{
    public async Task<ServiceResult<SharedPlace>> ResolveAsync(string? text, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(text) || text.Length > SharedLinkParser.MaxTextLength)
            return ServiceResult<SharedPlace>.Invalid(new() { ["text"] = ["Condividi un link o il nome di un luogo."] });

        var (link, lines) = SharedLinkParser.Split(text);
        var unavailable = false;
        if (link is not null && SharedLinkParser.IsShort(link) && options.Value.ResolveShortLinks)
            try
            {
                link = await shortLinks.ResolveAsync(link, ct);
            }
            catch (Exception e) when (ExternalCalls.IsFailure(e, ct))
            {
                // Senza il link: dice dove va la persona, e nei log non deve restare.
                logger.LogWarning("Link breve di Google Maps non aperto: {Error}", e.GetType().Name);
                (link, unavailable) = (null, true);
            }

        var place = SharedLinkParser.Parse(link, lines);
        if (!place.IsEmpty)
            return ServiceResult<SharedPlace>.Ok(place);
        return unavailable
            ? ServiceResult<SharedPlace>.Unavailable("Il link non si apre in questo momento: riprova tra poco o cerca il luogo per nome.")
            : ServiceResult<SharedPlace>.Invalid(new() { ["text"] = ["In questo link non c’è un luogo riconoscibile: cercalo per nome."] });
    }
}
