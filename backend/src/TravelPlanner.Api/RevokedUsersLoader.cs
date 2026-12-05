using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Auth;

namespace TravelPlanner.Api;

/// <summary>
/// All'avvio ricarica dal database gli account bloccati o appena eliminati (<see cref="RevokedUsers.LoadAsync"/>),
/// prima che l'API accetti richieste: dopo un riavvio i loro access token ancora in giro non tornano validi. Se il
/// database non risponde si riprova in background finché quei token non sono comunque scaduti.
/// </summary>
public class RevokedUsersLoader(IServiceScopeFactory scopes, RevokedUsers revoked, ILogger<RevokedUsersLoader> logger) : BackgroundService
{
    private static readonly TimeSpan RetryDelay = TimeSpan.FromSeconds(5);

    private bool _loaded;

    public override async Task StartAsync(CancellationToken cancellationToken)
    {
        // I servizi in background partono prima del server web: chi arriva subito trova già l'elenco.
        _loaded = await TryLoadAsync(cancellationToken);
        await base.StartAsync(cancellationToken);
    }

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        var until = DateTimeOffset.UtcNow + RevokedUsers.Memory;
        while (!_loaded && DateTimeOffset.UtcNow < until)
        {
            await Task.Delay(RetryDelay, stoppingToken);
            _loaded = await TryLoadAsync(stoppingToken);
        }
    }

    private async Task<bool> TryLoadAsync(CancellationToken ct)
    {
        try
        {
            using var scope = scopes.CreateScope();
            await revoked.LoadAsync(scope.ServiceProvider.GetRequiredService<IAppDbContext>(), ct);
            return true;
        }
        catch (Exception e) when (e is not OperationCanceledException)
        {
            logger.LogWarning(e, "Account bloccati non ricaricati dal database: si riprova");
            return false;
        }
    }
}
