using System.Collections.Concurrent;
using TravelPlanner.Application.ExchangeRates;

namespace TravelPlanner.Tests.Infrastructure;

/// <summary>
/// Cambi BCE inventati nei giorni feriali fino a oggi (orologio dei test): 1 € = 0,94 CHF e 1,05 + giorno/1000 USD.
/// </summary>
public class FakeEcbRatesSource(TimeProvider clock) : IEcbRatesSource
{
    public ConcurrentQueue<EcbPeriod> Calls { get; } = new();

    /// <summary>Se vero, simula la BCE che non risponde.</summary>
    public bool Fail { get; set; }

    public static decimal Usd(DateOnly date) => 1.05m + date.Day / 1000m;

    public Task<IReadOnlyList<EcbDay>> FetchAsync(EcbPeriod period, CancellationToken ct = default)
    {
        Calls.Enqueue(period);
        if (Fail)
            throw new HttpRequestException("BCE non raggiungibile");
        var today = DateOnly.FromDateTime(clock.GetUtcNow().UtcDateTime);
        var from = period switch
        {
            EcbPeriod.Latest => today.AddDays(-4),
            EcbPeriod.Last90Days => today.AddDays(-90),
            _ => today.AddYears(-3),
        };
        var days = new List<EcbDay>();
        for (var d = today; d >= from; d = d.AddDays(-1))
        {
            if (d.DayOfWeek is DayOfWeek.Saturday or DayOfWeek.Sunday)
                continue;
            days.Add(new EcbDay(d, new Dictionary<string, decimal> { ["CHF"] = 0.94m, ["USD"] = Usd(d) }));
            if (period == EcbPeriod.Latest)
                break;
        }
        return Task.FromResult<IReadOnlyList<EcbDay>>(days);
    }
}
