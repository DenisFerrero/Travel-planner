using System.Text.Json;
using System.Text.Json.Serialization;
using TravelPlanner.Application.Common;

namespace TravelPlanner.Api;

/// <summary>
/// Testi in ingresso senza caratteri invisibili (<see cref="Text.Printable"/>), per tutte le richieste in un punto solo.
/// Un testo non decodificabile è una richiesta non valida (400), non un errore del server.
/// </summary>
public sealed class PrintableStringConverter : JsonConverter<string>
{
    public override string? Read(ref Utf8JsonReader reader, Type typeToConvert, JsonSerializerOptions options)
    {
        if (reader.TokenType != JsonTokenType.String)
            throw new JsonException();
        try
        {
            return reader.GetString() is { } text ? Text.Printable(text) : null;
        }
        catch (InvalidOperationException e)
        {
            throw new JsonException("Testo non valido.", e);
        }
    }

    public override void Write(Utf8JsonWriter writer, string value, JsonSerializerOptions options) => writer.WriteStringValue(value);

    // Le chiavi degli oggetti (es. le quote per persona) restano quelle predefinite.
    public override string ReadAsPropertyName(ref Utf8JsonReader reader, Type typeToConvert, JsonSerializerOptions options) => reader.GetString()!;

    public override void WriteAsPropertyName(Utf8JsonWriter writer, string value, JsonSerializerOptions options) => writer.WritePropertyName(value);
}
