using System.Diagnostics.CodeAnalysis;
using System.Net.Mail;

namespace TravelPlanner.Application.Auth;

public static class EmailAddress
{
    public static bool TryNormalize(string? input, [NotNullWhen(true)] out string? normalized)
    {
        normalized = null;
        var candidate = input?.Trim().ToLowerInvariant();
        if (string.IsNullOrEmpty(candidate) || candidate.Length > 254)
            return false;

        if (!MailAddress.TryCreate(candidate, out var address) || address.Address != candidate || !address.Host.Contains('.'))
            return false;

        normalized = candidate;
        return true;
    }
}
