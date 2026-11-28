namespace TravelPlanner.Domain.Auth;

/// <summary>Codice monouso inviato via email. Si conserva solo l'hash.</summary>
public class OtpCode
{
    public Guid Id { get; set; } = Guid.CreateVersion7();

    public required string Email { get; set; }

    public required string CodeHash { get; set; }

    public DateTimeOffset CreatedAt { get; set; }

    public DateTimeOffset ExpiresAt { get; set; }

    public int Attempts { get; set; }

    public DateTimeOffset? ConsumedAt { get; set; }
}
