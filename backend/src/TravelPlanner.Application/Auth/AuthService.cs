using System.Buffers.Text;
using System.Security.Cryptography;
using System.Text;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using TravelPlanner.Application.Common;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Users;
using TravelPlanner.Domain.Auth;
using TravelPlanner.Domain.Users;

namespace TravelPlanner.Application.Auth;

/// <summary>
/// Accesso con Authelia e sessioni dell'app. Authelia verifica la persona (password, gruppi in lldap); l'API poi
/// emette i propri token come prima (access token JWT e refresh token a rotazione), così refresh, sessione in
/// background, SignalR e uso offline non cambiano.
/// </summary>
public class AuthService(
    IAppDbContext db,
    IOidcClient oidc,
    ISecretHasher hasher,
    IAccessTokenIssuer accessTokenIssuer,
    IOptions<AuthOptions> options,
    IOptions<OidcOptions> oidcOptions,
    TimeProvider clock,
    ILogger<AuthService> logger)
{
    /// <summary>
    /// Un token ruotato da meno di così e presentato di nuovo è una richiesta contemporanea (due schede, una
    /// risposta persa), non un furto: si risponde di riprovare invece di chiudere tutte le sessioni.
    /// </summary>
    public static readonly TimeSpan RotationGrace = TimeSpan.FromSeconds(10);

    private readonly AuthOptions _options = options.Value;
    private readonly OidcOptions _oidc = oidcOptions.Value;

    /// <summary>Prepara l'accesso: state, nonce e PKCE restano nel database, il browser va su Authelia.</summary>
    /// <param name="returnUrl">Pagina dell'app web a cui tornare, già controllata dall'endpoint (solo web).</param>
    /// <param name="appChallenge">
    /// SHA-256 in base64url del verificatore che l'app ha generato e tiene per sé (<see cref="IsValidAppChallenge"/>):
    /// serve per scambiare il codice monouso.
    /// </param>
    public async Task<string> StartLoginAsync(LoginTarget target, string? returnUrl, string appChallenge, CancellationToken ct = default)
    {
        var now = clock.GetUtcNow();
        // Accessi mai conclusi o già usati: dopo un giorno non servono più a niente.
        var stale = now.AddDays(-1);
        await db.LoginRequests.Where(r => r.ExpiresAt < stale).ExecuteDeleteAsync(ct);

        var state = RandomToken();
        var nonce = RandomToken();
        var verifier = RandomToken();
        db.LoginRequests.Add(new LoginRequest
        {
            StateHash = hasher.Hash(state),
            Nonce = nonce,
            CodeVerifier = verifier,
            AppChallenge = appChallenge,
            Target = target,
            ReturnUrl = target == LoginTarget.Web ? returnUrl : null,
            CreatedAt = now,
            ExpiresAt = now + _oidc.LoginLifetime,
        });
        await db.SaveChangesAsync(ct);

        var challenge = Base64Url.EncodeToString(SHA256.HashData(Encoding.ASCII.GetBytes(verifier)));
        try
        {
            return await oidc.BuildAuthorizationUrlAsync(state, nonce, challenge, ct);
        }
        catch (OidcException e)
        {
            // Authelia non risponde: si torna subito all'app, che lo dice invece di mostrare un errore del browser.
            logger.LogError(e, "Authelia non raggiungibile");
            return Redirect(target, returnUrl, error: LoginError.Unavailable);
        }
    }

    /// <summary>
    /// Ritorno da Authelia: verifica la risposta, collega o crea l'utente e prepara un codice monouso per l'app.
    /// Restituisce l'indirizzo dell'app (web o Android) con "login_code" o "login_error", oppure null se lo state
    /// non è riconosciuto (non si sa dove tornare).
    /// </summary>
    public async Task<string?> CompleteLoginAsync(string? state, string? code, string? error, CancellationToken ct = default)
    {
        if (string.IsNullOrEmpty(state))
            return null;
        var now = clock.GetUtcNow();
        var stateHash = hasher.Hash(state);
        var request = await db.LoginRequests.FirstOrDefaultAsync(r => r.StateHash == stateHash, ct);
        if (request is null)
            return null;

        // Lo state vale una volta sola, anche con due ritorni contemporanei (es. pagina ricaricata).
        var claimed = await db.LoginRequests
            .Where(r => r.Id == request.Id && r.CompletedAt == null && r.ExpiresAt > now)
            .ExecuteUpdateAsync(s => s.SetProperty(r => r.CompletedAt, now), ct);
        if (claimed == 0)
            return Redirect(request, error: LoginError.Expired);

        // "access_denied": Authelia non fa entrare chi non è nel gruppo del servizio (regola di accesso del kit). Il
        // consenso è implicito, quindi non c'è un "annulla" della persona che arrivi così.
        if (!string.IsNullOrEmpty(error))
            return Redirect(request, error: error == "access_denied" ? LoginError.Unauthorized : LoginError.Failed);
        if (string.IsNullOrEmpty(code))
            return Redirect(request, error: LoginError.Failed);

        OidcIdentity identity;
        try
        {
            identity = await oidc.RedeemCodeAsync(code, request.CodeVerifier, request.Nonce, ct);
        }
        catch (OidcException e)
        {
            logger.LogWarning(e, "Risposta di Authelia non valida");
            return Redirect(request, error: LoginError.Failed);
        }

        var isAdmin = identity.Groups.Contains(_oidc.AdminGroup, StringComparer.Ordinal);
        if (!isAdmin && !identity.Groups.Contains(_oidc.AccessGroup, StringComparer.Ordinal))
        {
            logger.LogInformation("Accesso negato: {Subject} non è nel gruppo {Group}", identity.Subject, _oidc.AccessGroup);
            return Redirect(request, error: LoginError.Unauthorized);
        }
        if (!EmailAddress.TryNormalize(identity.Email, out var email))
        {
            logger.LogWarning("Accesso senza email valida per {Subject}: impostarla in lldap", identity.Subject);
            return Redirect(request, error: LoginError.Failed);
        }

        var user = await FindOrCreateUserAsync(identity, email, now, ct);
        if (user is null)
            return Redirect(request, error: LoginError.Failed);
        if (!user.IsActive)
            return Redirect(request, error: LoginError.Disabled);

        user.Role = isAdmin ? UserRole.Admin : UserRole.User;
        user.IdentityCheckedAt = now;
        user.LastLoginAt = now;

        var exchangeCode = RandomToken();
        request.UserId = user.Id;
        request.ExchangeCodeHash = hasher.Hash(exchangeCode);
        request.ExpiresAt = now + _oidc.ExchangeCodeLifetime;
        request.CompletedAt = now;
        await db.SaveChangesAsync(ct);
        return Redirect(request, code: exchangeCode);
    }

    /// <summary>
    /// L'app consegna il codice monouso ricevuto al ritorno, con il verificatore della challenge mandata all'avvio, e
    /// ottiene i propri token. Con un verificatore sbagliato il codice resta valido: chi lo ha intercettato non può
    /// usarlo, e nemmeno bruciarlo all'app che ha avviato l'accesso.
    /// </summary>
    public async Task<AuthResult> ExchangeLoginCodeAsync(string? code, string? verifier, string? device, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(code) || string.IsNullOrEmpty(verifier) || verifier.Length > MaxAppVerifierLength)
            return AuthResult.Failure(AuthError.InvalidLoginCode);

        var now = clock.GetUtcNow();
        var hash = hasher.Hash(code.Trim());
        var request = await db.LoginRequests.FirstOrDefaultAsync(r => r.ExchangeCodeHash == hash, ct);
        if (request?.UserId is not { } userId)
            return AuthResult.Failure(AuthError.InvalidLoginCode);
        if (!MatchesAppChallenge(verifier, request.AppChallenge))
        {
            logger.LogWarning("Codice di accesso presentato senza il verificatore dell'app che ha avviato l'accesso");
            return AuthResult.Failure(AuthError.InvalidLoginCode);
        }

        var claimed = await db.LoginRequests
            .Where(r => r.Id == request.Id && r.ExchangedAt == null && r.ExpiresAt > now)
            .ExecuteUpdateAsync(s => s.SetProperty(r => r.ExchangedAt, now), ct);
        if (claimed == 0)
            return AuthResult.Failure(AuthError.InvalidLoginCode);

        var user = await db.Users.FirstOrDefaultAsync(u => u.Id == userId && u.IsActive, ct);
        if (user is null)
            return AuthResult.Failure(AuthError.InvalidLoginCode);

        var tokens = IssueTokens(user, device, now, Guid.CreateVersion7(), null, out _);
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

        if (current.RevokedAt is { } revokedAt && current.ReplacedByTokenId is not null)
        {
            // Ruotato un attimo fa da un'altra richiesta con lo stesso token: niente nuova sessione, ma nemmeno un
            // furto. Un token rubato non ne ottiene una sua: la rotazione l'ha già fatta l'altra richiesta.
            if (now - revokedAt < RotationGrace)
                return AuthResult.Failure(AuthError.RefreshInProgress);
            // Riuso di un token già ruotato: possibile furto, si chiude la sua sessione (anche in chi l'ha ruotato) e
            // quelle che ne dipendono. Gli altri dispositivi hanno token loro, che il furto non tocca.
            await RevokeSessionAsync(current, now, ct);
            return AuthResult.Failure(AuthError.InvalidRefreshToken);
        }

        if (!current.IsActive(now) || !current.User.IsActive || NeedsReauthentication(current.User, now))
            return AuthResult.Failure(AuthError.InvalidRefreshToken);

        // Il token si rivendica con un aggiornamento condizionale: di due richieste contemporanee con lo stesso token
        // ne passa una sola, l'altra non crea una seconda sessione valida.
        // Rivendicazione e token nuovo insieme: un errore a metà non deve lasciare la persona senza sessione.
        var tokens = IssueTokens(current.User, device ?? current.Device, now, current.SessionId, current.ParentSessionId, out var replacement);
        await using var transaction = await db.Database.BeginTransactionAsync(ct);
        await db.LockSessionAsync(current.ParentSessionId ?? current.SessionId, ct);
        var claimed = await db.RefreshTokens
            .Where(t => t.Id == current.Id && t.RevokedAt == null)
            .ExecuteUpdateAsync(s => s.SetProperty(t => t.RevokedAt, now).SetProperty(t => t.ReplacedByTokenId, replacement.Id), ct);
        if (claimed == 0)
        {
            // Ruotato da un'altra richiesta, oppure chiuso nel frattempo (uscita, blocco).
            var rotated = await db.RefreshTokens.AsNoTracking().AnyAsync(t => t.Id == current.Id && t.ReplacedByTokenId != null, ct);
            return AuthResult.Failure(rotated ? AuthError.RefreshInProgress : AuthError.InvalidRefreshToken);
        }
        await db.SaveChangesAsync(ct);
        await transaction.CommitAsync(ct);
        return AuthResult.Success(tokens);
    }

    /// <summary>
    /// Sessione in più per il lavoro in background dell'app Android (notifiche e promemoria): ha un suo refresh token,
    /// che ruota per conto suo, così il controllo periodico e l'app aperta non usano mai lo stesso token (il riuso di
    /// un token già ruotato la chiuderebbe). Dipende dalla sessione dell'app: serve che sia ancora aperta e si chiude con
    /// lei, altrimenti un access token preso prima dell'uscita ne aprirebbe una nuova. Eredita il limite dell'ultimo passaggio da Authelia
    /// (<see cref="AuthOptions.ReauthenticateAfter"/>) come la sessione dell'app: altrimenti chiederne una nuova con
    /// l'access token, prima che scada, terrebbe dentro per sempre anche chi è uscito dal gruppo in lldap.
    /// </summary>
    public async Task<AuthResult> IssueBackgroundSessionAsync(Guid userId, Guid? sessionId, string? device, CancellationToken ct = default)
    {
        if (sessionId is not { } session)
            return AuthResult.Failure(AuthError.InvalidRefreshToken);
        var now = clock.GetUtcNow();
        var user = await db.Users.FirstOrDefaultAsync(u => u.Id == userId && u.IsActive, ct);
        if (user is null || NeedsReauthentication(user, now))
            return AuthResult.Failure(AuthError.InvalidRefreshToken);
        await using var transaction = await db.Database.BeginTransactionAsync(ct);
        await db.LockSessionAsync(session, ct);
        if (!await db.RefreshTokens.AnyAsync(t => t.SessionId == session && t.UserId == userId && t.ParentSessionId == null && t.RevokedAt == null && t.ExpiresAt > now, ct))
            return AuthResult.Failure(AuthError.InvalidRefreshToken);
        var tokens = IssueTokens(user, device, now, Guid.CreateVersion7(), session, out _);
        await db.SaveChangesAsync(ct);
        await transaction.CommitAsync(ct);
        return AuthResult.Success(tokens);
    }

    /// <summary>
    /// Uscita: chiude la sessione del token e quelle in background che ne dipendono, anche se il token presentato è già
    /// stato ruotato (la risposta con quello nuovo può essersi persa).
    /// </summary>
    public async Task LogoutAsync(string? refreshToken, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(refreshToken))
            return;

        var now = clock.GetUtcNow();
        var hash = hasher.Hash(refreshToken);
        var token = await db.RefreshTokens.AsNoTracking().FirstOrDefaultAsync(t => t.TokenHash == hash, ct);
        if (token is not null)
            await RevokeSessionAsync(token, now, ct);
    }

    private async Task RevokeSessionAsync(RefreshToken token, DateTimeOffset now, CancellationToken ct)
    {
        var sessionId = token.SessionId;
        await using var transaction = await db.Database.BeginTransactionAsync(ct);
        await db.LockSessionAsync(token.ParentSessionId ?? sessionId, ct);
        await db.RefreshTokens
            .Where(t => (t.SessionId == sessionId || t.ParentSessionId == sessionId) && t.RevokedAt == null)
            .ExecuteUpdateAsync(s => s.SetProperty(t => t.RevokedAt, now), ct);
        await transaction.CommitAsync(ct);
    }

    /// <summary>
    /// Stesso utente di Authelia (claim "sub"); se Authelia ha perso i suoi identificativi, lo stesso nome utente di
    /// lldap (che non cambia); la prima volta, l'account con la stessa email (solo se Authelia la dà per verificata e
    /// l'account non è ancora legato a nessuno). Un account già legato a un altro utente non passa per email: chi si
    /// mette in lldap l'email di un altro non entra nel suo account.
    /// </summary>
    private async Task<User?> FindOrCreateUserAsync(OidcIdentity identity, string email, DateTimeOffset now, CancellationToken ct)
    {
        var username = identity.Username;
        var bySubject = await db.Users.FirstOrDefaultAsync(u => u.ExternalSubject == identity.Subject, ct);
        if (bySubject is null && username is not null
            && await db.Users.FirstOrDefaultAsync(u => u.ExternalUsername == username, ct) is { } byUsername)
        {
            // Database di Authelia perso o rifatto: identificativo nuovo, stesso utente di lldap. Un account eliminato
            // (e bloccato) resta com'è più sotto.
            logger.LogWarning("Account {Username} ricollegato al nuovo identificativo di Authelia {Subject}", username, identity.Subject);
            byUsername.ExternalSubject = identity.Subject;
            bySubject = byUsername;
        }
        var byEmail = bySubject?.Email == email ? bySubject : await db.Users.FirstOrDefaultAsync(u => u.Email == email, ct);

        if (bySubject is not null)
        {
            // Account bloccato e poi eliminato: resta com'è (anonimo e disattivato), l'accesso è rifiutato.
            if (bySubject.DeletedAt is not null)
                return bySubject;
            if (byEmail is not null && byEmail.Id != bySubject.Id)
            {
                logger.LogWarning("L'email {Email} di {Subject} è già di un altro account: accesso rifiutato", email, identity.Subject);
                return null;
            }
            // Email cambiata in lldap: si aggiorna anche qui.
            bySubject.Email = email;
            if (username is not null && bySubject.ExternalUsername != username
                && !await db.Users.AnyAsync(u => u.ExternalUsername == username && u.Id != bySubject.Id, ct))
                bySubject.ExternalUsername = username;
            return bySubject;
        }

        if (byEmail is not null)
        {
            if (!identity.EmailVerified)
            {
                logger.LogWarning("Email {Email} non verificata da Authelia per {Subject}: account non collegato, accesso rifiutato", email, identity.Subject);
                return null;
            }
            if (byEmail.ExternalSubject is not null)
            {
                logger.LogWarning("L'email {Email} di {Subject} è di un account legato a un altro utente di Authelia: accesso rifiutato",
                    email, identity.Subject);
                return null;
            }
            byEmail.ExternalSubject = identity.Subject;
            byEmail.ExternalUsername = username;
            return byEmail;
        }

        var name = Text.Clean(identity.Name);
        var user = new User
        {
            Email = email,
            DisplayName = Text.Truncate(name ?? email.Split('@')[0], 80),
            ExternalSubject = identity.Subject,
            ExternalUsername = username,
            CreatedAt = now,
        };
        db.Users.Add(user);
        return user;
    }

    private bool NeedsReauthentication(User user, DateTimeOffset now) =>
        user.IdentityCheckedAt is not { } checkedAt || checkedAt + _options.ReauthenticateAfter <= now;

    /// <summary>
    /// Scadenza di un refresh token nuovo: la sua durata, ma mai oltre il prossimo passaggio obbligato da Authelia
    /// (dopo, <see cref="RefreshAsync"/> lo rifiuterebbe comunque). Vale per tutte le sessioni, anche in background.
    /// </summary>
    private DateTimeOffset RefreshTokenExpiry(User user, DateTimeOffset now)
    {
        var expiry = now + _options.RefreshTokenLifetime;
        return user.IdentityCheckedAt is { } checkedAt && checkedAt + _options.ReauthenticateAfter < expiry
            ? checkedAt + _options.ReauthenticateAfter
            : expiry;
    }

    private string Redirect(LoginRequest request, string? code = null, LoginError? error = null) =>
        Redirect(request.Target, request.ReturnUrl, code, error);

    private string Redirect(LoginTarget app, string? returnUrl, string? code = null, LoginError? error = null)
    {
        var target = app == LoginTarget.Android
            ? _oidc.AndroidRedirectUri
            : returnUrl ?? _oidc.WebAppUrl ?? "/";
        var parameter = code is not null
            ? "login_code=" + Uri.EscapeDataString(code)
            : "login_error=" + error.ToString()!.ToLowerInvariant();
        // Il parametro va prima di un eventuale frammento (#/...), altrimenti finirebbe dentro il frammento.
        var hash = target.IndexOf('#');
        var (path, fragment) = hash < 0 ? (target, "") : (target[..hash], target[hash..]);
        return path + (path.Contains('?') ? "&" : "?") + parameter + fragment;
    }

    private AuthTokens IssueTokens(User user, string? device, DateTimeOffset now, Guid sessionId, Guid? parentSessionId, out RefreshToken refresh)
    {
        var rawRefreshToken = RandomToken();
        refresh = new RefreshToken
        {
            User = user,
            TokenHash = hasher.Hash(rawRefreshToken),
            CreatedAt = now,
            ExpiresAt = RefreshTokenExpiry(user, now),
            Device = Text.Clean(device) is { } name ? Text.Truncate(name, 200) : null,
            SessionId = sessionId,
            ParentSessionId = parentSessionId,
        };
        db.RefreshTokens.Add(refresh);

        var access = accessTokenIssuer.Issue(user, sessionId);
        return new AuthTokens(access.Token, access.ExpiresAt, rawRefreshToken, refresh.ExpiresAt, user.ToDto());
    }

    private static string RandomToken() => Base64Url.EncodeToString(RandomNumberGenerator.GetBytes(32));

    /// <summary>Verificatore dell'app: come in PKCE (RFC 7636) al più 128 caratteri; oltre si rifiuta senza calcoli.</summary>
    private const int MaxAppVerifierLength = 128;

    /// <summary>Challenge dell'app: SHA-256 in base64url senza "=" (43 caratteri), come <c>code_challenge</c> S256.</summary>
    public static bool IsValidAppChallenge(string? challenge) =>
        challenge is { Length: 43 } && challenge.All(c => char.IsAsciiLetterOrDigit(c) || c is '-' or '_');

    private static bool MatchesAppChallenge(string verifier, string challenge)
    {
        var expected = SHA256.HashData(Encoding.UTF8.GetBytes(verifier));
        var stored = new byte[SHA256.HashSizeInBytes];
        return Base64Url.TryDecodeFromChars(challenge, stored, out var written)
            && written == stored.Length
            && CryptographicOperations.FixedTimeEquals(expected, stored);
    }
}
