using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using TravelPlanner.Application.Auth;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Exports;
using TravelPlanner.Application.Photos;
using TravelPlanner.Application.Weather;
using TravelPlanner.Application.Notifications;
using TravelPlanner.Application.Optimization;
using TravelPlanner.Application.Places;
using TravelPlanner.Application.Realtime;
using TravelPlanner.Application.Routing;
using TravelPlanner.Application.Trips;
using TravelPlanner.Application.Users;
using TravelPlanner.Application.ExchangeRates;

namespace TravelPlanner.Application;

public static class DependencyInjection
{
    public static IServiceCollection AddApplication(this IServiceCollection services, IConfiguration configuration)
    {
        services.Configure<AuthOptions>(configuration.GetSection(AuthOptions.SectionName));
        services.Configure<OidcOptions>(configuration.GetSection(OidcOptions.SectionName));
        services.AddSingleton(TimeProvider.System);
        services.AddSingleton<BackgroundJobMonitor>();
        services.AddScoped<AuthService>();
        services.AddScoped<UserProfileService>();
        services.AddScoped<UserAdminService>();
        services.AddScoped<AccountDeletionService>();
        services.AddScoped<AccountExportService>();
        services.AddScoped<PlaceService>();
        services.AddScoped<PlaceImportService>();
        services.AddScoped<NearbyService>();
        services.Configure<NearbyOptions>(configuration.GetSection(NearbyOptions.SectionName));
        services.AddScoped<SharedPlaceService>();
        services.Configure<SharedLinkOptions>(configuration.GetSection(SharedLinkOptions.SectionName));
        services.AddScoped<CollectionService>();
        services.Configure<RoutingOptions>(configuration.GetSection(RoutingOptions.SectionName));
        services.AddSingleton<RoutingAvailability>();
        services.AddScoped<LegPlanner>();
        services.AddScoped<TripDtoBuilder>();
        // L'API lo sostituisce con l'implementazione SignalR.
        services.TryAddSingleton<ITripNotifier, NullTripNotifier>();
        services.AddScoped<NotificationWriter>();
        services.AddScoped<NotificationService>();
        services.Configure<PushOptions>(configuration.GetSection(PushOptions.SectionName));
        services.AddSingleton<PushQueue>();
        services.AddScoped<PushService>();
        services.AddScoped<EditContext>();
        services.AddScoped<TripMutator>();
        services.AddScoped<TripService>();
        services.AddScoped<TripMemberService>();
        services.AddScoped<TripPlanService>();
        services.AddScoped<DeletedStopService>();
        services.AddScoped<TripHistoryService>();
        services.AddScoped<LodgingService>();
        services.AddScoped<JourneyService>();
        services.AddScoped<JourneyPlanner>();
        services.AddScoped<ExpenseService>();
        services.AddScoped<ChecklistService>();
        services.AddScoped<ChecklistTemplateService>();
        services.AddScoped<DiaryService>();
        services.AddScoped<PlaceVisitService>();
        services.AddScoped<ProposalService>();
        services.AddScoped<AttachmentService>();
        services.AddScoped<TripExportService>();
        services.AddScoped<CalendarFeedService>();
        services.AddScoped<TripCopyService>();
        services.Configure<PhotosOptions>(configuration.GetSection(PhotosOptions.SectionName));
        services.AddScoped<PhotoService>();
        services.AddSingleton<TripFolderQueue>();
        services.AddScoped<TripFolderService>();
        services.Configure<WeatherOptions>(configuration.GetSection(WeatherOptions.SectionName));
        services.AddMemoryCache();
        services.AddScoped<WeatherService>();
        services.AddScoped<RainAlertService>();
        services.AddScoped<DebtReminderService>();
        services.AddScoped<DataRetentionService>();
        services.Configure<ExchangeRateOptions>(configuration.GetSection(ExchangeRateOptions.SectionName));
        services.AddScoped<ExchangeRateService>();
        services.Configure<AttachmentOptions>(configuration.GetSection(AttachmentOptions.SectionName));
        services.Configure<OptimizationOptions>(configuration.GetSection(OptimizationOptions.SectionName));
        services.AddScoped<DayOptimizer>();
        return services;
    }
}
