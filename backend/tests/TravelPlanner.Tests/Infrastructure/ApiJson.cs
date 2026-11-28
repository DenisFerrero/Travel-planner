using System.Text.Json;
using System.Text.Json.Serialization;

namespace TravelPlanner.Tests.Infrastructure;

/// <summary>Stesse opzioni JSON dell'API (enum come stringhe).</summary>
public static class ApiJson
{
    public static readonly JsonSerializerOptions Options = new(JsonSerializerDefaults.Web)
    {
        Converters = { new JsonStringEnumConverter() },
    };
}
