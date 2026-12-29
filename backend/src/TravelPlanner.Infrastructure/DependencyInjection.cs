using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Options;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Exports;
using TravelPlanner.Infrastructure.Exports;
using TravelPlanner.Infrastructure.Geocoding;
using TravelPlanner.Application.Routing;
using TravelPlanner.Application.Optimization;
using TravelPlanner.Infrastructure.Optimization;
using TravelPlanner.Infrastructure.Persistence;
using TravelPlanner.Infrastructure.Routing;
using TravelPlanner.Infrastructure.Security;
using TravelPlanner.Infrastructure.Storage;
using TravelPlanner.Application.Weather;
using TravelPlanner.Infrastructure.Weather;
using TravelPlanner.Application.Photos;
using TravelPlanner.Infrastructure.Photos;
using TravelPlanner.Application.ExchangeRates;
using TravelPlanner.Infrastructure.ExchangeRates;
using TravelPlanner.Application.Places;
using TravelPlanner.Infrastructure.Push;

namespace TravelPlanner.Infrastructure;

public static class DependencyInjection
{
    public static IServiceCollection AddInfrastructure(this IServiceCollection services, IConfiguration configuration)
    {
        var connectionString = configuration.GetConnectionString("Default")
            ?? throw new InvalidOperationException("Connection string 'Default' non configurata.");

        services.AddDbContext<AppDbContext>(options =>
            options
                .UseNpgsql(connectionString, npgsql => npgsql
                    .UseNetTopologySuite()
                    // Viaggi con partecipanti, giornate e tappe: query separate invece di un unico prodotto cartesiano.
                    .UseQuerySplittingBehavior(QuerySplittingBehavior.SplitQuery))
                .UseSnakeCaseNamingConvention());
        services.AddScoped<IAppDbContext>(sp => sp.GetRequiredService<AppDbContext>());

        services.Configure<SecurityOptions>(configuration.GetSection(SecurityOptions.SectionName));
        services.AddSingleton<ISecretHasher, HmacSecretHasher>();

        services.AddSingleton<ITourSolver, OrToolsTourSolver>();

        services.AddSingleton<ITripPdfRenderer, QuestPdfTripRenderer>();

        services.Configure<StorageOptions>(configuration.GetSection(StorageOptions.SectionName));
        services.AddSingleton<IFileStorage, LocalFileStorage>();

        // Valhalla e OpenTripPlanner sono facoltativi: i client si registrano sempre,
        // RoutingAvailability decide se chiamarli (Routing:*:Enabled) e li mette in pausa se non rispondono.
        services.AddHttpClient<IStreetRoutingProvider, ValhallaRoutingProvider>((sp, http) =>
        {
            var options = sp.GetRequiredService<IOptions<RoutingOptions>>().Value.Valhalla;
            http.BaseAddress = new Uri((string.IsNullOrWhiteSpace(options.BaseUrl) ? "http://localhost:8002" : options.BaseUrl).TrimEnd('/') + "/");
            http.Timeout = options.Timeout;
        });
        services.AddHttpClient<ITransitRoutingProvider, OtpTransitProvider>((sp, http) =>
        {
            var options = sp.GetRequiredService<IOptions<RoutingOptions>>().Value.Transit;
            http.BaseAddress = new Uri((string.IsNullOrWhiteSpace(options.BaseUrl) ? "http://localhost:8080" : options.BaseUrl).TrimEnd('/') + "/");
            http.Timeout = options.Timeout;
        });

        services.Configure<GeocodingOptions>(configuration.GetSection(GeocodingOptions.SectionName));
        services.AddHttpClient<IGeocodingService, PhotonGeocodingService>((sp, http) =>
        {
            var options = sp.GetRequiredService<IOptions<GeocodingOptions>>().Value;
            http.BaseAddress = new Uri(options.PhotonBaseUrl.TrimEnd('/') + "/");
            http.Timeout = options.Timeout;
            http.DefaultRequestHeaders.UserAgent.ParseAdd("TravelPlanner/1.0");
        });

        // Link brevi di Google Maps condivisi con l'app: niente log del client, che scriverebbe l'indirizzo.
        services.AddHttpClient<IShortLinkResolver, ShortLinkResolver>((sp, http) =>
            {
                http.Timeout = sp.GetRequiredService<IOptions<SharedLinkOptions>>().Value.ShortLinkTimeout;
                http.DefaultRequestHeaders.UserAgent.ParseAdd("TravelPlanner/1.0");
            })
            .ConfigurePrimaryHttpMessageHandler(() => new SocketsHttpHandler { AllowAutoRedirect = false, UseCookies = false })
            .RemoveAllLoggers();

        // Overpass (facoltativa, Nearby:OverpassUrl): luoghi vicini senza nome che Photon non conosce.
        services.AddHttpClient<INearbyPlacesSource, OverpassNearbySource>((sp, http) =>
        {
            var options = sp.GetRequiredService<IOptions<NearbyOptions>>().Value;
            http.BaseAddress = new Uri(string.IsNullOrWhiteSpace(options.OverpassUrl) ? "http://localhost/" : options.OverpassUrl);
            http.Timeout = options.Timeout;
            http.DefaultRequestHeaders.UserAgent.ParseAdd("TravelPlanner/1.0");
        });

        // Open-Meteo: l'istanza pubblica o una self-hosted (Weather:BaseUrl); Weather:Enabled=false lo spegne.
        services.AddHttpClient<IWeatherProvider, OpenMeteoWeatherProvider>((sp, http) =>
        {
            var options = sp.GetRequiredService<IOptions<WeatherOptions>>().Value;
            http.BaseAddress = new Uri(options.BaseUrl.TrimEnd('/') + "/");
            http.Timeout = options.Timeout;
            http.DefaultRequestHeaders.UserAgent.ParseAdd("TravelPlanner/1.0");
        });

        // Cambi di riferimento BCE (ExchangeRates:BaseUrl); ExchangeRates:Enabled=false li spegne.
        services.AddHttpClient<IEcbRatesSource, EcbRatesSource>((sp, http) =>
        {
            var options = sp.GetRequiredService<IOptions<ExchangeRateOptions>>().Value;
            http.BaseAddress = new Uri(options.BaseUrl.TrimEnd('/') + "/");
            http.Timeout = options.Timeout;
            http.DefaultRequestHeaders.UserAgent.ParseAdd("TravelPlanner/1.0");
        });

        // Immich (facoltativo, Photos:Enabled): l'utente di servizio possiede gli album dei viaggi.
        services.AddHttpClient<IPhotoLibrary, ImmichPhotoLibrary>((sp, http) =>
        {
            var options = sp.GetRequiredService<IOptions<PhotosOptions>>().Value;
            http.BaseAddress = new Uri((string.IsNullOrWhiteSpace(options.BaseUrl) ? "http://localhost:2283" : options.BaseUrl).TrimEnd('/') + "/api/");
            // Il limite di tempo lo mette ImmichPhotoLibrary a ogni chiamata (Photos:Timeout, più lungo per i caricamenti).
            http.Timeout = Timeout.InfiniteTimeSpan;
            if (!string.IsNullOrEmpty(options.ApiKey))
                http.DefaultRequestHeaders.Add("x-api-key", options.ApiKey);
        });
        services.AddSingleton<IMediaMetadataReader, MediaMetadataReader>();

        // Notifiche push: Firebase Cloud Messaging (Push:FcmServiceAccount e Push:FcmAppFile) e Web Push dei browser.
        services.AddHttpClient(PushTransport.HttpClientName, http => http.Timeout = TimeSpan.FromSeconds(10));
        services.AddSingleton<IPushTransport, PushTransport>();

        return services;
    }
}
