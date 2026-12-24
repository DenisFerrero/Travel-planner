using System.Text;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Trips;

/// <summary>
/// Nomi delle cartelle di un viaggio: "12 - Roma in primavera" (numero del viaggio e nome) per l'archivio dei file di
/// Travel Planner e per l'album delle foto in Immich. Dentro l'archivio: <see cref="Receipts"/> per gli scontrini
/// (file collegati a una spesa) e <see cref="Documents"/> per gli altri.
/// </summary>
public static class TripFolders
{
    public const string Receipts = "Receipt";
    public const string Documents = "Documents";

    /// <summary>Lunghezza massima del nome del viaggio nella cartella (il numero la rende comunque unica).</summary>
    public const int MaxNameLength = 60;

    private const int MaxFileStemLength = 80;

    /// <summary>Caratteri non ammessi nei nomi di file su Windows, Linux o macOS (più i separatori dei tag di Immich).</summary>
    private static readonly HashSet<char> Invalid = ['<', '>', ':', '"', '/', '\\', '|', '?', '*'];

    /// <summary>
    /// Caratteri che il modello di archiviazione di Immich scrive come entità HTML nel percorso ("d'inverno" diventa
    /// "d&amp;#x27;inverno"): si sostituiscono con altri simili.
    /// </summary>
    private static readonly Dictionary<char, char> Replaced = new() { ['\''] = '’', ['`'] = '’', ['&'] = '+', ['='] = '-' };

    public static string FolderName(int number, string tripName)
    {
        var name = Clean(tripName, MaxNameLength);
        return name.Length == 0 ? number.ToString() : $"{number} - {name}";
    }

    public static string FolderName(Trip trip) => FolderName(trip.Number, trip.Name);

    /// <summary>
    /// Chiave del file nell'archivio: "12 - Roma in primavera/Receipt/scontrino (0193ab12...).jpg". L'id, tutto intero
    /// perché lo sceglie l'app, evita che un file prenda il posto di un altro e resta uguale quando il file si sposta.
    /// </summary>
    public static string AttachmentKey(string folder, Guid attachmentId, string fileName, bool isReceipt)
    {
        // Le estensioni ammesse sono poche e note (AttachmentService.AllowedTypes).
        var extension = Path.GetExtension(fileName).ToLowerInvariant();
        var stem = Clean(Path.GetFileNameWithoutExtension(fileName), MaxFileStemLength);
        var id = attachmentId.ToString("N");
        return $"{folder}/{(isReceipt ? Receipts : Documents)}/{(stem.Length == 0 ? id : $"{stem} ({id})")}{extension}";
    }

    public static string AttachmentKey(string folder, Attachment attachment) =>
        AttachmentKey(folder, attachment.Id, attachment.FileName, attachment.ExpenseId is not null);

    /// <summary>Nome di file sicuro (es. per l'archivio dei dati personali), con l'estensione com'era.</summary>
    public static string SafeFileName(string fileName)
    {
        var extension = new string([.. Path.GetExtension(fileName).Where(char.IsAsciiLetterOrDigit)]);
        var stem = Clean(Path.GetFileNameWithoutExtension(fileName), MaxFileStemLength);
        return (stem.Length == 0 ? "file" : stem) + (extension.Length is > 0 and <= 10 ? "." + extension : "");
    }

    /// <summary>Segmento di un tag gerarchico di Immich ("/" separa i livelli).</summary>
    public static string TagSegment(string text, int maxLength = 80) => Clean(text, maxLength);

    /// <summary>
    /// Senza caratteri di controllo o non ammessi nei nomi dei file, spazi compattati, senza punti o spazi alle estremità
    /// (Windows non li accetta in fondo, Immich toglie i punti dai nomi degli album).
    /// </summary>
    private static string Clean(string text, int maxLength)
    {
        var builder = new StringBuilder(text.Length);
        foreach (var c in text.Normalize(NormalizationForm.FormC))
        {
            if (char.IsControl(c) || Invalid.Contains(c))
                builder.Append(' ');
            else if (Replaced.TryGetValue(c, out var replacement))
                builder.Append(replacement);
            else
                builder.Append(c);
        }
        var clean = string.Join(' ', builder.ToString().Split(' ', StringSplitOptions.RemoveEmptyEntries)).Trim(' ', '.');
        if (clean.Length > maxLength)
            clean = clean[..maxLength].TrimEnd(' ', '.');
        // Un surrogato spezzato a metà non è un carattere valido.
        if (clean.Length > 0 && char.IsHighSurrogate(clean[^1]))
            clean = clean[..^1];
        return clean;
    }
}
