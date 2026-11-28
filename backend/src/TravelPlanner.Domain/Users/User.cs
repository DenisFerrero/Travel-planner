namespace TravelPlanner.Domain.Users;

public enum UserRole
{
    User,
    Admin,
}

/// <summary>Account creato da un amministratore: solo gli utenti registrati e attivi possono ricevere il codice di accesso.</summary>
public class User
{
    public Guid Id { get; set; } = Guid.CreateVersion7();

    /// <summary>Email normalizzata (trim + minuscolo), univoca.</summary>
    public required string Email { get; set; }

    public required string DisplayName { get; set; }

    public string Locale { get; set; } = "it";

    public UserRole Role { get; set; } = UserRole.User;

    public bool IsActive { get; set; } = true;

    public DateTimeOffset CreatedAt { get; set; }

    public DateTimeOffset? LastLoginAt { get; set; }
}
