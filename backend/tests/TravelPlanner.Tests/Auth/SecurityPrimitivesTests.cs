using Microsoft.Extensions.Options;
using TravelPlanner.Application.Auth;
using TravelPlanner.Infrastructure.Security;

namespace TravelPlanner.Tests.Auth;

public class SecurityPrimitivesTests
{
    [Theory]
    [InlineData("  Mario.Rossi@Example.COM ", "mario.rossi@example.com")]
    [InlineData("a@b.it", "a@b.it")]
    public void EmailAddress_NormalizesValidAddresses(string input, string expected)
    {
        Assert.True(EmailAddress.TryNormalize(input, out var normalized));
        Assert.Equal(expected, normalized);
    }

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("mario")]
    [InlineData("mario@localhost")]
    [InlineData("Mario Rossi <mario@example.com>")]
    public void EmailAddress_RejectsInvalidAddresses(string? input)
    {
        Assert.False(EmailAddress.TryNormalize(input, out _));
    }

    [Fact]
    public void HmacSecretHasher_VerifiesOnlyMatchingSecret()
    {
        var hasher = new HmacSecretHasher(Options.Create(new SecurityOptions { HashPepper = new string('p', 32) }));
        var hash = hasher.Hash("123456");

        Assert.True(hasher.Verify("123456", hash));
        Assert.False(hasher.Verify("654321", hash));
        Assert.False(hasher.Verify("123456", "non-esadecimale"));
    }

    [Fact]
    public void HmacSecretHasher_DependsOnPepper()
    {
        var a = new HmacSecretHasher(Options.Create(new SecurityOptions { HashPepper = new string('a', 32) }));
        var b = new HmacSecretHasher(Options.Create(new SecurityOptions { HashPepper = new string('b', 32) }));

        Assert.NotEqual(a.Hash("123456"), b.Hash("123456"));
    }

    [Fact]
    public void HmacSecretHasher_RejectsShortPepper()
    {
        Assert.Throws<InvalidOperationException>(() =>
            new HmacSecretHasher(Options.Create(new SecurityOptions { HashPepper = "corto" })));
    }
}
