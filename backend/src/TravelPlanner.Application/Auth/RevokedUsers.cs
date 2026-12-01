using System.Collections.Concurrent;

namespace TravelPlanner.Application.Auth;

/// <summary>
/// Utenti bloccati o eliminati da poco: i loro access token, ancora validi per qualche minuto, vengono rifiutati
/// subito (i refresh token sono già revocati). Basta ricordarli per la durata di un access token.
/// </summary>
public class RevokedUsers(TimeProvider clock)
{
    /// <summary>Più lungo di qualunque access token (15 minuti, più la tolleranza sull'orologio).</summary>
    public static readonly TimeSpan Memory = TimeSpan.FromHours(1);

    private readonly ConcurrentDictionary<Guid, DateTimeOffset> _revoked = new();

    public void Revoke(Guid userId)
    {
        var now = clock.GetUtcNow();
        _revoked[userId] = now + Memory;
        foreach (var (id, until) in _revoked)
            if (until <= now)
                _revoked.TryRemove(id, out _);
    }

    /// <summary>Riattivato dalla pagina Utenti: i token nuovi devono valere subito.</summary>
    public void Restore(Guid userId) => _revoked.TryRemove(userId, out _);

    public bool IsRevoked(Guid userId) => _revoked.TryGetValue(userId, out var until) && until > clock.GetUtcNow();
}
