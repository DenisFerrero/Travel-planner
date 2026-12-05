namespace TravelPlanner.Application.Common;

/// <summary>
/// File temporanei per i caricamenti: nella stessa cartella in cui ASP.NET tiene i file dei moduli
/// (<c>ASPNETCORE_TEMP</c>, in produzione un volume su disco), altrimenti in quella di sistema. Si cancellano alla
/// chiusura dello stream.
/// </summary>
public static class TempFile
{
    public static string Directory =>
        Environment.GetEnvironmentVariable("ASPNETCORE_TEMP") is { Length: > 0 } directory ? directory : Path.GetTempPath();

    public static FileStream Create() =>
        new(Path.Combine(Directory, $"travelplanner-{Guid.NewGuid():N}.tmp"), FileMode.CreateNew, FileAccess.ReadWrite, FileShare.None,
            81920, FileOptions.DeleteOnClose | FileOptions.Asynchronous);
}
