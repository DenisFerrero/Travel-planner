using System.Collections;
using System.Text.Json;
using System.Text.Json.Serialization.Metadata;

namespace TravelPlanner.Api;

/// <summary>
/// Elenchi di oggetti nelle richieste: un elemento null (<c>"legs": [null]</c>) è una richiesta sbagliata, 400, non un
/// riferimento nullo da controllare in ogni servizio.
/// </summary>
public static class JsonLists
{
    public static IJsonTypeInfoResolver RejectNullElements(IJsonTypeInfoResolver? resolver) =>
        (resolver ?? new DefaultJsonTypeInfoResolver()).WithAddedModifier(type =>
        {
            if (type.Kind != JsonTypeInfoKind.Object)
                return;
            // Sull'oggetto finito: i record ricevono i valori dal costruttore, non proprietà per proprietà.
            var lists = type.Type.GetProperties().Where(p => p.CanRead && p.GetIndexParameters().Length == 0 && IsListOfOurs(p.PropertyType)).ToList();
            if (lists.Count == 0)
                return;
            var next = type.OnDeserialized;
            type.OnDeserialized = o =>
            {
                next?.Invoke(o);
                foreach (var list in lists)
                    Check(list.Name, list.GetValue(o));
            };
        });

    private static bool IsListOfOurs(Type type) =>
        type != typeof(string) && typeof(IEnumerable).IsAssignableFrom(type) && type.IsGenericType
        && type.GetGenericArguments() is [{ IsValueType: false } item] && item.Namespace?.StartsWith("TravelPlanner.", StringComparison.Ordinal) == true;

    private static void Check(string name, object? value)
    {
        if (value is IEnumerable items && items.Cast<object?>().Any(item => item is null))
            throw new JsonException($"Elemento vuoto nell'elenco {name}.");
    }
}
