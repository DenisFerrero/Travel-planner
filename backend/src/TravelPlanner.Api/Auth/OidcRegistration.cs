using System.Net.Security;
using System.Security.Cryptography.X509Certificates;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Auth;

namespace TravelPlanner.Api.Auth;

public static class OidcRegistration
{
    public static IServiceCollection AddOidcClient(this IServiceCollection services, IConfiguration configuration, string contentRoot)
    {
        // Percorsi relativi (sviluppo: kit/data/dev/secrets di homelab-edge, clonato accanto al repository) rispetto alla
        // cartella del progetto.
        services.PostConfigure<OidcOptions>(o =>
        {
            o.ClientSecretFile = Absolute(o.ClientSecretFile, contentRoot);
            o.BackchannelCertificatePath = Absolute(o.BackchannelCertificatePath, contentRoot);
        });
        var certificatePath = Absolute(configuration[$"{OidcOptions.SectionName}:{nameof(OidcOptions.BackchannelCertificatePath)}"], contentRoot);
        var http = services.AddHttpClient(OidcClient.HttpClientName, client => client.Timeout = TimeSpan.FromSeconds(15));
        if (!string.IsNullOrWhiteSpace(certificatePath))
        {
            // Solo sviluppo: Authelia con certificato autofirmato. Si accetta quel certificato e nessun altro.
            http.ConfigurePrimaryHttpMessageHandler(() =>
            {
                var pinned = X509CertificateLoader.LoadCertificateFromFile(certificatePath);
                return new HttpClientHandler
                {
                    ServerCertificateCustomValidationCallback = (_, certificate, _, errors) =>
                        errors == SslPolicyErrors.None || (certificate is not null && certificate.RawData.AsSpan().SequenceEqual(pinned.RawData)),
                };
            });
        }
        services.AddSingleton<IOidcClient, OidcClient>();
        return services;
    }

    private static string? Absolute(string? path, string root) =>
        string.IsNullOrWhiteSpace(path) || Path.IsPathRooted(path) ? path : Path.GetFullPath(Path.Combine(root, path));
}
