using System.Globalization;
using TravelPlanner.Application.Trips;

namespace TravelPlanner.Api;

/// <summary>
/// Età della modifica, versione che la persona aveva davanti e identificativo della richiesta, dalle intestazioni della richiesta: valgono per tutte le
/// modifiche dei viaggi (vedi <see cref="TripMutator"/>).
/// </summary>
public static class EditContextMiddleware
{
    /// <summary>Oltre, una modifica in coda conta come vecchia di un anno: il registro non va più indietro.</summary>
    private const long MaxAgeSeconds = 366L * 24 * 3600;

    public static IApplicationBuilder UseEditContext(this IApplicationBuilder app) => app.Use((http, next) =>
    {
        if (HttpMethods.IsGet(http.Request.Method))
            return next(http);
        if (Read(http, EditContext.AgeHeader) is { } age)
            Context(http).Age = TimeSpan.FromSeconds(Math.Min(age, MaxAgeSeconds));
        if (Read(http, EditContext.BaseVersionHeader) is { } version)
            Context(http).BaseVersion = version;
        if (Guid.TryParse(http.Request.Headers[EditContext.RequestKeyHeader], out var key) && key != Guid.Empty)
            Context(http).RequestKey = key;
        return next(http);
    });

    private static EditContext Context(HttpContext http) => http.RequestServices.GetRequiredService<EditContext>();

    private static long? Read(HttpContext http, string header) =>
        long.TryParse(http.Request.Headers[header], NumberStyles.None, CultureInfo.InvariantCulture, out var value) ? value : null;
}
