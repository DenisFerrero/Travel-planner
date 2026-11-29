using System.Text.Json;
using System.Text.RegularExpressions;

namespace TravelPlanner.Api.Localization;

/// <summary>
/// Traduce in inglese i messaggi del server, scritti in italiano: il testo italiano fa da chiave, come in gettext.
/// Così i servizi restano senza risorse da gestire e la traduzione avviene solo al confine HTTP.
/// I modelli con {0}, {1}… coprono i messaggi con valori; anche i valori vengono tradotti se sono messaggi noti
/// (es. "questa tappa" dentro il messaggio di conflitto).
/// </summary>
public sealed partial class MessageTranslator
{
    private readonly Dictionary<string, string> _exact = new(StringComparer.Ordinal);
    private readonly List<(Regex Pattern, string English)> _templates = [];

    public MessageTranslator(IReadOnlyDictionary<string, string> english)
    {
        foreach (var (italian, translation) in english)
        {
            if (!Placeholder().IsMatch(italian))
            {
                _exact[italian] = translation;
                continue;
            }
            // Regex.Escape trasforma "{0}" in "\{0}": lo si sostituisce con un gruppo che cattura il valore.
            var pattern = EscapedPlaceholder().Replace(Regex.Escape(italian), m => $"(?<p{m.Groups[1].Value}>.+?)");
            _templates.Add((new Regex($"^{pattern}$", RegexOptions.Singleline | RegexOptions.CultureInvariant), translation));
        }
    }

    /// <summary>Dizionario incluso nell'assembly (Localization/messages.en.json).</summary>
    public static MessageTranslator LoadEmbedded()
    {
        using var stream = typeof(MessageTranslator).Assembly.GetManifestResourceStream("TravelPlanner.Api.Localization.messages.en.json")
            ?? throw new InvalidOperationException("Dizionario dei messaggi non incluso nell'assembly.");
        return new MessageTranslator(JsonSerializer.Deserialize<Dictionary<string, string>>(stream)!);
    }

    /// <summary>Il messaggio nella lingua richiesta; in italiano, o se manca la traduzione, resta com'è.</summary>
    public string Translate(string message, string language) =>
        language == "en" && !string.IsNullOrEmpty(message) ? ToEnglish(message) : message;

    private string ToEnglish(string message)
    {
        if (_exact.TryGetValue(message, out var exact))
            return exact;
        foreach (var (pattern, english) in _templates)
        {
            var match = pattern.Match(message);
            if (match.Success)
                return Placeholder().Replace(english, p => ToEnglish(match.Groups["p" + p.Groups[1].Value].Value));
        }
        return message;
    }

    [GeneratedRegex(@"\{(\d)\}")]
    private static partial Regex Placeholder();

    [GeneratedRegex(@"\\\{(\d)\}")]
    private static partial Regex EscapedPlaceholder();
}
