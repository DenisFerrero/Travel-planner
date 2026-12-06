namespace TravelPlanner.Application.Abstractions;

/// <summary>Persona riconosciuta da Authelia: id_token verificato (firma, issuer, audience, scadenza e nonce).</summary>
public record OidcIdentity(string Subject, string? Email, bool EmailVerified, string? Name, IReadOnlyList<string> Groups, string? Username = null);

/// <summary>Authelia non ha accettato il codice o ha risposto con un id_token non valido.</summary>
public class OidcException(string message, Exception? inner = null) : Exception(message, inner);

/// <summary>Client OpenID Connect verso Authelia (flusso Authorization Code con PKCE).</summary>
public interface IOidcClient
{
    Task<string> BuildAuthorizationUrlAsync(string state, string nonce, string codeChallenge, CancellationToken ct = default);

    /// <exception cref="OidcException">Codice rifiutato, id_token non valido o nonce diverso.</exception>
    Task<OidcIdentity> RedeemCodeAsync(string code, string codeVerifier, string nonce, CancellationToken ct = default);
}
