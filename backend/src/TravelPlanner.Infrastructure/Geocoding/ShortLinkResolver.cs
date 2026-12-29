using TravelPlanner.Application.Places;

namespace TravelPlanner.Infrastructure.Geocoding;

/// <summary>
/// Segue i reindirizzamenti di un link breve di Google Maps. Il client non li segue da solo: ogni passo va solo a un
/// indirizzo che <see cref="SharedLinkParser.IsShort"/> ammette, così un link non può far chiamare al server altro (la
/// rete interna, per esempio). Alla pagina di Google Maps ci si ferma prima: basta l'indirizzo.
/// </summary>
public class ShortLinkResolver(HttpClient http) : IShortLinkResolver
{
    public const int MaxSteps = 5;

    public async Task<Uri?> ResolveAsync(Uri link, CancellationToken ct)
    {
        for (var step = 0; step < MaxSteps; step++)
        {
            if (!SharedLinkParser.IsShort(link))
                return null;
            using var request = new HttpRequestMessage(HttpMethod.Get, link);
            // Solo le intestazioni: il contenuto non si legge.
            using var response = await http.SendAsync(request, HttpCompletionOption.ResponseHeadersRead, ct);
            if ((int)response.StatusCode >= 500)
                throw new HttpRequestException("Il servizio dei link brevi non risponde.", null, response.StatusCode);
            if ((int)response.StatusCode is < 300 or >= 400 || response.Headers.Location is not { } location)
                return null;
            link = location.IsAbsoluteUri ? location : new Uri(link, location);
            if (SharedLinkParser.IsGoogleMaps(link))
                return link;
        }
        return null;
    }
}
