using System.Buffers.Text;
using System.Security.Cryptography;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Users;
using TravelPlanner.Domain.Auth;
using TravelPlanner.Domain.Users;

namespace TravelPlanner.Application.Auth;

public class AuthService(
    IAppDbContext db,
    IEmailSender emailSender,
    ISecretHasher hasher,
    IAccessTokenIssuer accessTokenIssuer,
    IOptions<AuthOptions> options,
    TimeProvider clock,
    ILogger<AuthService> logger)
{
    private readonly AuthOptions _options = options.Value;

    /// <param name="language">Lingua dell'email ("it" o "en"): quella in cui l'utente sta usando l'app.</param>
    public async Task<OtpRequestResult> RequestOtpAsync(string? email, string language = "it", CancellationToken ct = default)
    {
        if (!EmailAddress.TryNormalize(email, out var normalized))
            return OtpRequestResult.InvalidEmail;

        // Solo gli account creati da un amministratore ricevono il codice. La risposta è la stessa
        // anche per email non registrate, per non rivelare quali indirizzi hanno un account.
        if (!await db.Users.AnyAsync(u => u.Email == normalized && u.IsActive, ct))
            return OtpRequestResult.Sent;

        var now = clock.GetUtcNow();
        var oneHourAgo = now.AddHours(-1);
        var recent = await db.OtpCodes
            .Where(c => c.Email == normalized && c.CreatedAt > oneHourAgo)
            .Select(c => c.CreatedAt)
            .ToListAsync(ct);

        if (recent.Count >= _options.OtpMaxPerHour || recent.Any(createdAt => createdAt > now - _options.OtpResendCooldown))
            return OtpRequestResult.Throttled;

        var code = GenerateCode(_options.OtpLength);
        var otp = new OtpCode
        {
            Email = normalized,
            CodeHash = hasher.Hash(code),
            CreatedAt = now,
            ExpiresAt = now + _options.OtpLifetime,
        };
        db.OtpCodes.Add(otp);
        await db.SaveChangesAsync(ct);

        var minutes = (int)_options.OtpLifetime.TotalMinutes;
        try
        {
            await emailSender.SendAsync(OtpEmail(normalized, code, minutes, language), ct);
        }
        catch (Exception e) when (e is not OperationCanceledException)
        {
            // Il codice mai arrivato non conta per i limiti: l'utente può riprovare appena la posta torna a funzionare.
            logger.LogError(e, "Invio del codice di accesso non riuscito");
            db.OtpCodes.Remove(otp);
            await db.SaveChangesAsync(CancellationToken.None);
            return OtpRequestResult.EmailFailed;
        }

        return OtpRequestResult.Sent;
    }

    public async Task<AuthResult> VerifyOtpAsync(string? email, string? code, string? device, CancellationToken ct = default)
    {
        if (!EmailAddress.TryNormalize(email, out var normalized))
            return AuthResult.Failure(AuthError.InvalidEmail);

        var now = clock.GetUtcNow();
        // Vale solo l'ultimo codice emesso: richiederne uno nuovo invalida i precedenti.
        var otp = await db.OtpCodes
            .Where(c => c.Email == normalized)
            .OrderByDescending(c => c.CreatedAt)
            .FirstOrDefaultAsync(ct);

        if (otp is null || otp.ConsumedAt is not null || otp.ExpiresAt <= now || otp.Attempts >= _options.OtpMaxAttempts)
            return AuthResult.Failure(AuthError.InvalidOrExpiredCode);

        otp.Attempts++;
        if (string.IsNullOrWhiteSpace(code) || !hasher.Verify(code.Trim(), otp.CodeHash))
        {
            await db.SaveChangesAsync(ct);
            return AuthResult.Failure(AuthError.InvalidOrExpiredCode);
        }

        otp.ConsumedAt = now;

        var user = await db.Users.FirstOrDefaultAsync(u => u.Email == normalized && u.IsActive, ct);
        if (user is null)
        {
            // Account disattivato dopo l'invio del codice.
            await db.SaveChangesAsync(ct);
            return AuthResult.Failure(AuthError.InvalidOrExpiredCode);
        }
        user.LastLoginAt = now;

        var tokens = IssueTokens(user, device, now, out _);
        await db.SaveChangesAsync(ct);
        return AuthResult.Success(tokens);
    }

    public async Task<AuthResult> RefreshAsync(string? refreshToken, string? device, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(refreshToken))
            return AuthResult.Failure(AuthError.InvalidRefreshToken);

        var now = clock.GetUtcNow();
        var hash = hasher.Hash(refreshToken);
        var current = await db.RefreshTokens
            .Include(t => t.User)
            .FirstOrDefaultAsync(t => t.TokenHash == hash, ct);

        if (current is null)
            return AuthResult.Failure(AuthError.InvalidRefreshToken);

        if (current.RevokedAt is not null && current.ReplacedByTokenId is not null)
        {
            // Riuso di un token già ruotato: possibile furto, si revocano tutte le sessioni dell'utente.
            await db.RefreshTokens
                .Where(t => t.UserId == current.UserId && t.RevokedAt == null)
                .ExecuteUpdateAsync(s => s.SetProperty(t => t.RevokedAt, now), ct);
            return AuthResult.Failure(AuthError.InvalidRefreshToken);
        }

        if (!current.IsActive(now) || !current.User.IsActive)
            return AuthResult.Failure(AuthError.InvalidRefreshToken);

        var tokens = IssueTokens(current.User, device ?? current.Device, now, out var replacement);
        current.RevokedAt = now;
        current.ReplacedByTokenId = replacement.Id;
        await db.SaveChangesAsync(ct);
        return AuthResult.Success(tokens);
    }

    public async Task LogoutAsync(string? refreshToken, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(refreshToken))
            return;

        var now = clock.GetUtcNow();
        var hash = hasher.Hash(refreshToken);
        await db.RefreshTokens
            .Where(t => t.TokenHash == hash && t.RevokedAt == null)
            .ExecuteUpdateAsync(s => s.SetProperty(t => t.RevokedAt, now), ct);
    }

    private AuthTokens IssueTokens(User user, string? device, DateTimeOffset now, out RefreshToken refresh)
    {
        var rawRefreshToken = Base64Url.EncodeToString(RandomNumberGenerator.GetBytes(32));
        refresh = new RefreshToken
        {
            User = user,
            TokenHash = hasher.Hash(rawRefreshToken),
            CreatedAt = now,
            ExpiresAt = now + _options.RefreshTokenLifetime,
            Device = device is { Length: > 200 } ? device[..200] : device,
        };
        db.RefreshTokens.Add(refresh);

        var access = accessTokenIssuer.Issue(user);
        return new AuthTokens(access.Token, access.ExpiresAt, rawRefreshToken, refresh.ExpiresAt, user.ToDto());
    }

    private static EmailMessage OtpEmail(string to, string code, int minutes, string language) => language == "en"
        ? new EmailMessage(to,
            $"Your sign-in code: {code}",
            $"Your Travel Planner sign-in code is {code}.\n\nIt expires in {minutes} minutes. If you didn't ask to sign in, ignore this email.")
        : new EmailMessage(to,
            $"Il tuo codice di accesso: {code}",
            $"Il tuo codice di accesso a Travel Planner è {code}.\n\nScade tra {minutes} minuti. Se non hai richiesto tu l'accesso, ignora questa email.");

    private static string GenerateCode(int length) =>
        RandomNumberGenerator.GetInt32(0, (int)Math.Pow(10, length)).ToString($"D{length}");
}
