using System.Threading.RateLimiting;
using Microsoft.AspNetCore.RateLimiting;

namespace TravelPlanner.Api;

public static class RateLimitPolicies
{
    public const string Auth = "auth";

    public static IServiceCollection AddTravelPlannerRateLimiting(this IServiceCollection services, IConfiguration configuration)
    {
        var authPermitPerMinute = configuration.GetValue("RateLimiting:AuthPermitPerMinute", 20);

        return services.AddRateLimiter(options =>
        {
            options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
            // Limite per IP sugli endpoint di auth; il limite per email è applicato in AuthService.
            options.AddPolicy(Auth, http => RateLimitPartition.GetFixedWindowLimiter(
                http.Connection.RemoteIpAddress?.ToString() ?? "unknown",
                _ => new FixedWindowRateLimiterOptions
                {
                    PermitLimit = authPermitPerMinute,
                    Window = TimeSpan.FromMinutes(1),
                }));
        });
    }
}
