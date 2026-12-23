using System.Reflection;

namespace TravelPlanner.Api;

/// <summary>
/// Versione e commit dell'API. Nelle immagini li imposta la pipeline dal tag (es. "1.0.0-rc.1"), altrimenti la
/// versione è quella di Directory.Build.props.
/// </summary>
public sealed record AppVersion(string Version, string? Commit)
{
    public static AppVersion Current { get; } = Parse(
        typeof(AppVersion).Assembly.GetCustomAttribute<AssemblyInformationalVersionAttribute>()?.InformationalVersion);

    /// <summary>Legge "versione+commit"; il commit può mancare.</summary>
    public static AppVersion Parse(string? informationalVersion)
    {
        var parts = (informationalVersion ?? "").Split('+', 2);
        return new(parts[0], parts.Length > 1 && parts[1].Length > 0 ? parts[1] : null);
    }
}
