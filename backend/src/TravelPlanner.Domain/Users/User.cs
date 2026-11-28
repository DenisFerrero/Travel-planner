namespace TravelPlanner.Domain.Users;

public class User
{
    public Guid Id { get; set; } = Guid.CreateVersion7();

    /// <summary>Email normalizzata (trim + minuscolo), univoca.</summary>
    public required string Email { get; set; }

    public required string DisplayName { get; set; }

    public string Locale { get; set; } = "it";

    public DateTimeOffset CreatedAt { get; set; }

    public DateTimeOffset? LastLoginAt { get; set; }
}
