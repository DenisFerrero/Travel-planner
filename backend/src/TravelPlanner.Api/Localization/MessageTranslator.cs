using System.Text.Json;
using System.Text.RegularExpressions;

namespace TravelPlanner.Api.Localization;

/// <summary>
/// Traduce i messaggi del server, scritti in italiano, nelle altre lingue: il testo italiano fa da chiave, come in
/// gettext. Così i servizi restano senza risorse da gestire e la traduzione avviene solo al confine HTTP.
/// I modelli con {0}, {1}… coprono i messaggi con valori; anche i valori vengono tradotti se sono messaggi noti
/// (es. "questa tappa" dentro il messaggio di conflitto).
/// </summary>
public sealed partial class MessageTranslator
{
    private readonly Dictionary<string, Dictionary<string, string>> _exact = new(StringComparer.Ordinal);
    private readonly Dictionary<string, List<(Regex Pattern, string Translation)>> _templates = new(StringComparer.Ordinal);

    /// <param name="dictionaries">Per ogni lingua ("en", "es"…), il dizionario dal testo italiano alla traduzione.</param>
    public MessageTranslator(IReadOnlyDictionary<string, IReadOnlyDictionary<string, string>> dictionaries)
    {
        foreach (var (language, dictionary) in dictionaries)
        {
            var exact = _exact[language] = new(StringComparer.Ordinal);
            var templates = _templates[language] = [];
            foreach (var (italian, translation) in dictionary)
            {
                if (!Placeholder().IsMatch(italian))
                {
                    exact[italian] = translation;
                    continue;
                }
                // Regex.Escape trasforma "{0}" in "\{0}": lo si sostituisce con un gruppo che cattura il valore.
                var pattern = EscapedPlaceholder().Replace(Regex.Escape(italian), m => $"(?<p{m.Groups[1].Value}>.+?)");
                templates.Add((new Regex($"^{pattern}$", RegexOptions.Singleline | RegexOptions.CultureInvariant), translation));
            }
        }
    }

    /// <summary>Lingue con un dizionario incluso nell'assembly (Localization/messages.{lingua}.json).</summary>
    public static readonly string[] Languages = ["en", "es"];

    /// <summary>Dizionari inclusi nell'assembly.</summary>
    public static MessageTranslator LoadEmbedded() => new(Languages.ToDictionary(l => l, IReadOnlyDictionary<string, string> (l) =>
    {
        using var stream = typeof(MessageTranslator).Assembly.GetManifestResourceStream($"TravelPlanner.Api.Localization.messages.{l}.json")
            ?? throw new InvalidOperationException($"Dizionario dei messaggi ({l}) non incluso nell'assembly.");
        return JsonSerializer.Deserialize<Dictionary<string, string>>(stream)!;
    }));

    /// <summary>Il messaggio nella lingua richiesta; in italiano, o se manca la traduzione, resta com'è.</summary>
    public string Translate(string message, string language) =>
        !string.IsNullOrEmpty(message) && _exact.ContainsKey(language) ? Translate(message, _exact[language], _templates[language]) : message;

    private static string Translate(string message, Dictionary<string, string> exact, List<(Regex Pattern, string Translation)> templates)
    {
        if (exact.TryGetValue(message, out var translation))
            return translation;
        foreach (var (pattern, template) in templates)
        {
            var match = pattern.Match(message);
            if (match.Success)
                return Placeholder().Replace(template, p => Translate(match.Groups["p" + p.Groups[1].Value].Value, exact, templates));
        }
        return message;
    }

    [GeneratedRegex(@"\{(\d)\}")]
    private static partial Regex Placeholder();

    [GeneratedRegex(@"\\\{(\d)\}")]
    private static partial Regex EscapedPlaceholder();
}
