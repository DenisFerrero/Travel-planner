namespace TravelPlanner.Application.Auth;

public class AuthOptions
{
    public const string SectionName = "Auth";

    public int OtpLength { get; set; } = 6;

    public TimeSpan OtpLifetime { get; set; } = TimeSpan.FromMinutes(10);

    public int OtpMaxAttempts { get; set; } = 5;

    /// <summary>Intervallo minimo tra due richieste di codice per la stessa email.</summary>
    public TimeSpan OtpResendCooldown { get; set; } = TimeSpan.FromSeconds(60);

    public int OtpMaxPerHour { get; set; } = 5;

    public TimeSpan RefreshTokenLifetime { get; set; } = TimeSpan.FromDays(60);

    /// <summary>Email degli amministratori creati all'avvio se non esistono: servono a creare il primo accesso.</summary>
    public string[] BootstrapAdmins { get; set; } = [];
}
