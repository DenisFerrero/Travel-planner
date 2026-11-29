using System.Text.Json;
using System.Text.Json.Serialization;
using Microsoft.EntityFrameworkCore;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Application.Common;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Trips;

/// <summary>Contesto di una modifica in corso: versione assegnata e voci da scrivere nel registro.</summary>
public class TripMutation(Guid tripId, long version, Guid userId, TripRole role, DateTimeOffset now, string timeZone)
{
    public static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web) { Converters = { new JsonStringEnumConverter() } };

    internal List<TripChange> Changes { get; } = [];

    public Guid TripId => tripId;

    public long Version => version;

    public Guid UserId => userId;

    public TripRole Role => role;

    public DateTimeOffset Now => now;

    public string TimeZone => timeZone;

    public void Upsert<T>(string entity, Guid entityId, T data) => Add(entity, entityId, "upsert", JsonSerializer.Serialize(data, Json));

    public void Delete(string entity, Guid entityId) => Add(entity, entityId, "delete", null);

    private void Add(string entity, Guid entityId, string op, string? data) => Changes.Add(new TripChange
    {
        TripId = tripId,
        Version = version,
        Entity = entity,
        EntityId = entityId,
        Op = op,
        Data = data,
        UserId = userId,
        CreatedAt = now,
    });
}

/// <summary>
/// Esegue le modifiche a un viaggio in modo serializzato: controlla il ruolo, incrementa la versione del viaggio
/// (il lock sulla riga mette in fila le modifiche concorrenti) e scrive il registro nella stessa transazione.
/// </summary>
public class TripMutator(IAppDbContext db, TimeProvider clock)
{
    public async Task<ServiceResult<T>> RunAsync<T>(
        Guid tripId,
        Guid userId,
        TripRole requiredRole,
        Func<TripMutation, Task<ServiceResult<T>>> action,
        CancellationToken ct = default)
    {
        await using var transaction = await db.Database.BeginTransactionAsync(ct);

        var member = await db.TripMembers
            .Where(m => m.TripId == tripId && m.UserId == userId)
            .Select(m => new { m.Role, db.Trips.First(t => t.Id == m.TripId).TimeZone })
            .FirstOrDefaultAsync(ct);
        if (member is null)
            return ServiceResult<T>.NotFound();
        if (member.Role < requiredRole)
            return ServiceResult<T>.Forbidden();

        var now = clock.GetUtcNow();
        var version = await db.IncrementTripVersionAsync(tripId, now, ct);
        var mutation = new TripMutation(tripId, version, userId, member.Role, now, member.TimeZone);

        var result = await action(mutation);
        if (result.Error is not null)
        {
            await transaction.RollbackAsync(ct);
            return result;
        }

        db.TripChanges.AddRange(mutation.Changes);
        await db.SaveChangesAsync(ct);
        await transaction.CommitAsync(ct);
        return result;
    }

    /// <summary>Ruolo dell'utente nel viaggio, null se non partecipa.</summary>
    public Task<TripRole?> GetRoleAsync(Guid tripId, Guid userId, CancellationToken ct = default) =>
        db.TripMembers
            .Where(m => m.TripId == tripId && m.UserId == userId)
            .Select(m => (TripRole?)m.Role)
            .FirstOrDefaultAsync(ct);
}
