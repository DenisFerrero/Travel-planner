using System.Globalization;
using System.IdentityModel.Tokens.Jwt;
using System.Threading.RateLimiting;
using Microsoft.AspNetCore.RateLimiting;

namespace TravelPlanner.Api;

/// <summary>
/// Limiti sulle richieste. Accesso: per indirizzo IP. Il resto per utente, sulle richieste che costano: ottimizzazione
/// dell'ordine (secondi di CPU), ricerca dei luoghi (l'istanza pubblica di Photon può bloccare l'indirizzo del
/// server) e caricamenti di file. Sopra il limite: 429 con Retry-After; l'app riprova più tardi (coda offline).
/// </summary>
public static class RateLimitPolicies
{
    public const string Auth = "auth";

    public const string Optimize = "optimize";

    public const string Geocoding = "geocoding";

    public const string Upload = "upload";

    public static IServiceCollection AddTravelPlannerRateLimiting(this IServiceCollection services, IConfiguration configuration)
    {
        var authPermitPerMinute = configuration.GetValue("RateLimiting:AuthPermitPerMinute", 20);
        var perUser = new Dictionary<string, int>
        {
            [Optimize] = configuration.GetValue("RateLimiting:OptimizePerMinute", 20),
            [Geocoding] = configuration.GetValue("RateLimiting:GeocodingPerMinute", 60),
            // Un album intero scelto in una volta; oltre, l'app mette in coda e riparte dopo Retry-After.
            [Upload] = configuration.GetValue("RateLimiting:UploadsPerMinute", 120),
        };

        return services.AddRateLimiter(options =>
        {
            options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
            // Con il motivo (tradotto come gli altri messaggi) e quando riprovare.
            options.OnRejected = async (context, ct) =>
            {
                if (context.Lease.TryGetMetadata(MetadataName.RetryAfter, out var retryAfter))
                    context.HttpContext.Response.Headers.RetryAfter = ((int)Math.Ceiling(retryAfter.TotalSeconds)).ToString(CultureInfo.InvariantCulture);
                await Results.Problem(title: "Troppe richieste: riprova tra poco.", statusCode: StatusCodes.Status429TooManyRequests)
                    .ExecuteAsync(context.HttpContext);
            };
            // Limite per IP sugli endpoint di auth; il limite per email è applicato in AuthService.
            options.AddPolicy(Auth, http => RateLimitPartition.GetFixedWindowLimiter(
                http.Connection.RemoteIpAddress?.ToString() ?? "unknown",
                _ => new FixedWindowRateLimiterOptions
                {
                    PermitLimit = authPermitPerMinute,
                    Window = TimeSpan.FromMinutes(1),
                }));
            foreach (var (policy, permitPerMinute) in perUser)
                options.AddPolicy(policy, http => RateLimitPartition.GetFixedWindowLimiter(
                    // Endpoint con accesso: l'utente; per sicurezza, senza utente l'indirizzo IP.
                    http.User.FindFirst(JwtRegisteredClaimNames.Sub)?.Value ?? "ip:" + http.Connection.RemoteIpAddress,
                    _ => new FixedWindowRateLimiterOptions
                    {
                        PermitLimit = permitPerMinute,
                        Window = TimeSpan.FromMinutes(1),
                    }));
        });
    }
}
