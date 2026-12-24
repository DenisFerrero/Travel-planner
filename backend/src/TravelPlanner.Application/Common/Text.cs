using System.Text;

namespace TravelPlanner.Application.Common;

public static class Text
{
    /// <summary>Senza spazi alle estremità né caratteri invisibili; null se non resta niente.</summary>
    public static string? Clean(string? value) => string.IsNullOrWhiteSpace(value) ? null : Printable(value).Trim() is { Length: > 0 } text ? text : null;

    /// <summary>
    /// Toglie i caratteri che PostgreSQL (NUL) o l'XML di GPX e XMP (gli altri di controllo, i surrogati spaiati) non
    /// accettano: arrivano incollando da un PDF o da un'altra app, non si vedono, e farebbero fallire esportazioni e foto.
    /// </summary>
    public static string Printable(string text)
    {
        var i = 0;
        while (i < text.Length && Allowed(text, i) is > 0 and var ok)
            i += ok;
        if (i == text.Length)
            return text;
        var builder = new StringBuilder(text.Length).Append(text, 0, i);
        while (i < text.Length)
        {
            var length = Allowed(text, i);
            if (length > 0)
                builder.Append(text, i, length);
            i += Math.Max(1, length);
        }
        return builder.ToString();
    }

    /// <summary>I primi <paramref name="max"/> caratteri, senza spezzare un'emoji a metà.</summary>
    public static string Truncate(string text, int max) => text.Length <= max
        ? text
        : text[..(max > 0 && char.IsHighSurrogate(text[max - 1]) ? max - 1 : max)].TrimEnd();

    /// <summary>Quanti char occupa il carattere ammesso che comincia in <paramref name="i"/>; 0 se non è ammesso.</summary>
    private static int Allowed(string text, int i) => text[i] switch
    {
        '\t' or '\n' or '\r' => 1,
        < ' ' or '\uFFFE' or '\uFFFF' => 0,
        var c when char.IsHighSurrogate(c) => i + 1 < text.Length && char.IsLowSurrogate(text[i + 1]) ? 2 : 0,
        var c when char.IsLowSurrogate(c) => 0,
        _ => 1,
    };
}
