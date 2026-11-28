using TravelPlanner.Domain.Users;

namespace TravelPlanner.Api.Auth;

public static class AuthPolicies
{
    public const string Admin = "admin";

    public const string RoleClaim = "role";

    public static IServiceCollection AddTravelPlannerAuthorization(this IServiceCollection services) =>
        services.AddAuthorizationBuilder()
            .AddPolicy(Admin, policy => policy.RequireClaim(RoleClaim, nameof(UserRole.Admin)))
            .Services;
}
