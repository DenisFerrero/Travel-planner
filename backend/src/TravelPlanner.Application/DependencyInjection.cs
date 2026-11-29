using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using TravelPlanner.Application.Auth;
using TravelPlanner.Application.Optimization;
using TravelPlanner.Application.Places;
using TravelPlanner.Application.Routing;
using TravelPlanner.Application.Trips;
using TravelPlanner.Application.Users;

namespace TravelPlanner.Application;

public static class DependencyInjection
{
    public static IServiceCollection AddApplication(this IServiceCollection services, IConfiguration configuration)
    {
        services.Configure<AuthOptions>(configuration.GetSection(AuthOptions.SectionName));
        services.AddSingleton(TimeProvider.System);
        services.AddScoped<AuthService>();
        services.AddScoped<UserProfileService>();
        services.AddScoped<UserAdminService>();
        services.AddScoped<PlaceService>();
        services.AddScoped<CollectionService>();
        services.Configure<RoutingOptions>(configuration.GetSection(RoutingOptions.SectionName));
        services.AddSingleton<RoutingAvailability>();
        services.AddScoped<LegPlanner>();
        services.AddScoped<TripDtoBuilder>();
        services.AddScoped<TripMutator>();
        services.AddScoped<TripService>();
        services.AddScoped<TripMemberService>();
        services.AddScoped<TripPlanService>();
        services.AddScoped<LodgingService>();
        services.Configure<OptimizationOptions>(configuration.GetSection(OptimizationOptions.SectionName));
        services.AddScoped<DayOptimizer>();
        return services;
    }
}
