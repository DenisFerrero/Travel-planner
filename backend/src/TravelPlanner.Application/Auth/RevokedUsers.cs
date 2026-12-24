using System.Collections.Concurrent;
using Microsoft.EntityFrameworkCore;
using TravelPlanner.Application.Abstractions;

namespace TravelPlanner.Application.Auth;

/// <summary>
/// Utenti bloccati o eliminati da poco: i loro access token, ancora validi per qualche minuto, vengono rifiutati
/// subito (i refresh token sono già revocati). Basta ricordarli per la durata di un access token. L'elenco sta in
/// memoria: all'avvio dell'API (es. dopo un aggiornamento) si ricarica dal database con <see cref="LoadAsync"/>.
/// </summary>
public class RevokedUsers(TimeProvider clock)
{
    /// <summary>
    /// Più lungo di qualunque access token (15 minuti, più la tolleranza sull'orologio): se la durata dei token è
    /// configurata più lunga, l'API allunga anche questo.
    /// </summary>
    public TimeSpan Memory { get; init; } = TimeSpan.FromHours(1);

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

    /// <summary>
    /// All'avvio: account bloccati, ed eliminati nell'ultima <see cref="Memory"/>. Un access token emesso prima del
    /// riavvio vale ancora qualche minuto, e senza questo elenco tornerebbe buono anche quello di chi è stato bloccato.
    /// </summary>
    public async Task LoadAsync(IAppDbContext db, CancellationToken ct = default)
    {
        var deletedSince = clock.GetUtcNow() - Memory;
        var ids = await db.Users.AsNoTracking()
            .Where(u => (!u.IsActive && u.DeletedAt == null) || u.DeletedAt > deletedSince)
            .Select(u => u.Id)
            .ToListAsync(ct);
        foreach (var id in ids)
            Revoke(id);
    }
}
