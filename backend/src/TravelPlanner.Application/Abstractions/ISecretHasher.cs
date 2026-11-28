namespace TravelPlanner.Application.Abstractions;

/// <summary>Hash deterministico (con pepper lato server) per OTP e refresh token.</summary>
public interface ISecretHasher
{
    string Hash(string secret);

    bool Verify(string secret, string hash);
}
