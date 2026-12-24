using TravelPlanner.Domain.Users;

namespace TravelPlanner.Domain.Auth;

/// <summary>Refresh token a rotazione: ogni uso lo revoca e ne emette uno nuovo (ReplacedByTokenId).</summary>
public class RefreshToken
{
    public Guid Id { get; set; } = Guid.CreateVersion7();

    public Guid UserId { get; set; }

    public User User { get; set; } = null!;

    public required string TokenHash { get; set; }

    public DateTimeOffset CreatedAt { get; set; }

    public DateTimeOffset ExpiresAt { get; set; }

    public DateTimeOffset? RevokedAt { get; set; }

    public Guid? ReplacedByTokenId { get; set; }

    public string? Device { get; set; }

    /// <summary>
    /// Accesso da cui discende: resta lo stesso a ogni rotazione, così si può chiudere una sessione sola (uscita, token
    /// riusato) senza toccare gli altri dispositivi.
    /// </summary>
    public Guid SessionId { get; set; }

    /// <summary>Sessione dell'app che ha chiesto questa per il lavoro in background: chiusa quella, si chiude anche questa.</summary>
    public Guid? ParentSessionId { get; set; }

    public bool IsActive(DateTimeOffset now) => RevokedAt is null && ExpiresAt > now;
}
