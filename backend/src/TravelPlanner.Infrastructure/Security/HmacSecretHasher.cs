using System.Security.Cryptography;
using System.Text;
using Microsoft.Extensions.Options;
using TravelPlanner.Application.Abstractions;

namespace TravelPlanner.Infrastructure.Security;

public class SecurityOptions
{
    public const string SectionName = "Security";

    /// <summary>Segreto lato server usato come chiave HMAC: senza di esso gli hash nel DB non sono attaccabili offline.</summary>
    public string HashPepper { get; set; } = "";
}

public class HmacSecretHasher : ISecretHasher
{
    private readonly byte[] _key;

    public HmacSecretHasher(IOptions<SecurityOptions> options)
    {
        if (options.Value.HashPepper.Length < 32)
            throw new InvalidOperationException("Security:HashPepper deve essere lungo almeno 32 caratteri.");
        _key = Encoding.UTF8.GetBytes(options.Value.HashPepper);
    }

    public string Hash(string secret) => Convert.ToHexString(Compute(secret));

    public bool Verify(string secret, string hash)
    {
        byte[] expected;
        try
        {
            expected = Convert.FromHexString(hash);
        }
        catch (FormatException)
        {
            return false;
        }
        return CryptographicOperations.FixedTimeEquals(Compute(secret), expected);
    }

    private byte[] Compute(string secret) => HMACSHA256.HashData(_key, Encoding.UTF8.GetBytes(secret));
}
