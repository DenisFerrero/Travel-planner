using System.Text.Json;
using System.Xml;

namespace TravelPlanner.Application.Common;

/// <summary>Errori delle chiamate ai servizi esterni (percorsi, ricerca, meteo, cambi, foto).</summary>
public static class ExternalCalls
{
    /// <summary>
    /// Il servizio non ha risposto, o non come doveva. Non lo è chi ha chiamato e ha smesso di aspettare (app chiusa,
    /// richiesta scaduta): l'annullamento va rilanciato, altrimenti si segnerebbe guasto per tutti un servizio che funziona.
    /// </summary>
    public static bool IsFailure(Exception e, CancellationToken ct) => !ct.IsCancellationRequested
        && (e is HttpRequestException or IOException or JsonException or XmlException or FormatException or NotSupportedException or OperationCanceledException);
}
