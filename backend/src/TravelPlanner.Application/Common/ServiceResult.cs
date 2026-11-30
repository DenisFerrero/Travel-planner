namespace TravelPlanner.Application.Common;

public enum ServiceError
{
    NotFound,
    Conflict,
    Validation,
    Forbidden,

    /// <summary>Un servizio esterno necessario non risponde.</summary>
    Unavailable,
}

/// <summary>Esito di un'operazione applicativa: valore, oppure errore con eventuali messaggi per campo.</summary>
public record ServiceResult<T>(T? Value, ServiceError? Error = null, Dictionary<string, string[]>? ValidationErrors = null, string? Message = null)
{
    public static ServiceResult<T> Ok(T value) => new(value);

    public static ServiceResult<T> NotFound() => new(default, ServiceError.NotFound);

    public static ServiceResult<T> Forbidden() => new(default, ServiceError.Forbidden);

    public static ServiceResult<T> Unavailable(string message) => new(default, ServiceError.Unavailable, Message: message);

    public static ServiceResult<T> Conflict(string message) => new(default, ServiceError.Conflict, Message: message);

    public static ServiceResult<T> Invalid(Dictionary<string, string[]> errors) => new(default, ServiceError.Validation, errors);
}

/// <summary>Raccoglie gli errori di validazione per campo.</summary>
public class ValidationErrors
{
    private readonly Dictionary<string, List<string>> _errors = new();

    public bool Any => _errors.Count > 0;

    public void Add(string field, string message)
    {
        if (!_errors.TryGetValue(field, out var list))
            _errors[field] = list = [];
        list.Add(message);
    }

    public void Require(bool condition, string field, string message)
    {
        if (!condition)
            Add(field, message);
    }

    public Dictionary<string, string[]> ToDictionary() => _errors.ToDictionary(e => e.Key, e => e.Value.ToArray());
}
