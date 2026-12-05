using System.Diagnostics;
using System.Text;
using System.Text.RegularExpressions;

namespace TravelPlanner.Api;

/// <summary>
/// Una riga di log per richiesta (metodo, percorso, stato, durata) al posto di quelle di ASP.NET
/// ("Request starting/finished"), che scrivono l'indirizzo completo. Negli indirizzi viaggiano segreti: l'access token
/// di SignalR (<c>access_token</c>), le firme dei link (<c>expires</c>, <c>signature</c>), state e codice di Authelia,
/// la chiave del calendario nel percorso. I log dei container li legge anche il proxy dell'API di Docker di
/// homelab-edge, quindi qui la query resta con i soli nomi dei parametri e la chiave del calendario è mascherata.
/// </summary>
public static partial class RequestLogging
{
    public const string Category = "TravelPlanner.Api.Requests";

    /// <summary>Al posto dei valori tolti dall'indirizzo.</summary>
    public const string Mask = "***";

    public static IApplicationBuilder UseRequestLogging(this IApplicationBuilder app)
    {
        var logger = app.ApplicationServices.GetRequiredService<ILoggerFactory>().CreateLogger(Category);
        return app.Use(async (context, next) =>
        {
            var started = Stopwatch.GetTimestamp();
            try
            {
                await next(context);
            }
            finally
            {
                var status = context.Response.StatusCode;
                // I controlli di salute del monitoraggio, quando vanno bene, riempirebbero il log senza dire niente.
                if (!(context.Request.Path.StartsWithSegments("/health") && status < 400))
                {
                    logger.LogInformation("{Method} {Path} {StatusCode} {ElapsedMs} ms",
                        context.Request.Method,
                        SafeTarget(context.Request.Path, context.Request.QueryString),
                        status,
                        Math.Round(Stopwatch.GetElapsedTime(started).TotalMilliseconds, 1));
                }
            }
        });
    }

    /// <summary>
    /// Percorso e query senza segreti: la chiave del calendario diventa <see cref="Mask"/>, della query restano i
    /// nomi dei parametri (tutti i valori mascherati: anche quelli innocui, perché un parametro nuovo con un segreto
    /// non finisca nei log per dimenticanza; anche le coordinate sono dati personali).
    /// </summary>
    public static string SafeTarget(PathString path, QueryString query)
    {
        var builder = new StringBuilder(CalendarKey().Replace(path.Value ?? "/", "${prefix}" + Mask + "${suffix}"));
        if (!query.HasValue || query.Value == "?")
            return builder.ToString();

        var separator = '?';
        foreach (var pair in query.Value![1..].Split('&', StringSplitOptions.RemoveEmptyEntries))
        {
            var equals = pair.IndexOf('=');
            var name = equals < 0 ? pair : pair[..equals];
            builder.Append(separator).Append(Uri.EscapeDataString(Uri.UnescapeDataString(name.Replace('+', ' '))));
            if (equals >= 0)
                builder.Append('=').Append(Mask);
            separator = '&';
        }
        return builder.ToString();
    }

    /// <summary>
    /// /api/calendar/{utente}/{chiave}.ics: la chiave nel percorso vale come password. Si maschera tutto ciò che segue
    /// l'utente, anche negli indirizzi sbagliati (barra in fondo, utente mancante).
    /// </summary>
    [GeneratedRegex(@"^(?<prefix>/api/calendar/(?:[^/]+/)?).+?(?<suffix>\.ics)?$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)]
    private static partial Regex CalendarKey();
}
