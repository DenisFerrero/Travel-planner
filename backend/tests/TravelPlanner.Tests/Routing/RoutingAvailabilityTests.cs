using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Options;
using Microsoft.Extensions.Time.Testing;
using TravelPlanner.Application.Routing;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Tests.Routing;

public class RoutingAvailabilityTests
{
    private sealed class FakeTransit : ITransitRoutingProvider
    {
        public bool Reachable { get; set; }

        public int Probes { get; private set; }

        public Task<IReadOnlyList<RouteOption>> PlanAsync(GeoPoint from, GeoPoint to, DateOnly day, DateTime departure, string timeZone, CancellationToken ct = default,
            bool arriveBy = false) => throw new RoutingUnavailableException("non usata nel test");

        public Task<bool> ProbeAsync(CancellationToken ct = default)
        {
            Probes++;
            return Task.FromResult(Reachable);
        }
    }

    private static (RoutingAvailability, FakeTransit, FakeTimeProvider) Create()
    {
        var transit = new FakeTransit();
        var clock = new FakeTimeProvider(new DateTimeOffset(2027, 4, 10, 9, 0, 0, TimeSpan.Zero));
        var services = new ServiceCollection().AddSingleton<ITransitRoutingProvider>(transit).BuildServiceProvider();
        var options = new RoutingOptions { Transit = { Enabled = true, BaseUrl = "http://localhost:8090" }, RetryAfter = TimeSpan.FromMinutes(1) };
        var monitor = new OptionsMonitorStub(options);
        return (new RoutingAvailability(monitor, clock, services.GetRequiredService<IServiceScopeFactory>(), NullLogger<RoutingAvailability>.Instance), transit, clock);
    }

    private sealed class OptionsMonitorStub(RoutingOptions value) : IOptionsMonitor<RoutingOptions>
    {
        public RoutingOptions CurrentValue => value;

        public RoutingOptions Get(string? name) => value;

        public IDisposable? OnChange(Action<RoutingOptions, string?> listener) => null;
    }

    [Fact]
    public async Task AfterTheBreak_ABackgroundProbeChecksTheService_NotTheUsersRequest()
    {
        var (availability, transit, clock) = Create();
        Assert.True(availability.IsUsable(RoutingService.Transit));

        availability.ReportFailure(RoutingService.Transit);
        clock.Advance(TimeSpan.FromSeconds(30));
        Assert.False(availability.IsUsable(RoutingService.Transit));
        Assert.Null(availability.PendingProbe(RoutingService.Transit));

        // Finita la pausa la richiesta usa ancora la stima; la sonda trova il servizio ancora spento e riapre la pausa.
        clock.Advance(TimeSpan.FromSeconds(31));
        Assert.False(availability.IsUsable(RoutingService.Transit));
        await availability.PendingProbe(RoutingService.Transit)!;
        Assert.Equal(1, transit.Probes);
        clock.Advance(TimeSpan.FromSeconds(59));
        Assert.False(availability.IsUsable(RoutingService.Transit));
        Assert.Null(availability.PendingProbe(RoutingService.Transit));

        // Il servizio riparte: la sonda successiva lo rimette in uso.
        transit.Reachable = true;
        clock.Advance(TimeSpan.FromSeconds(2));
        Assert.False(availability.IsUsable(RoutingService.Transit));
        await availability.PendingProbe(RoutingService.Transit)!;
        Assert.Equal(2, transit.Probes);
        Assert.True(availability.IsUsable(RoutingService.Transit));
        Assert.Null(availability.GetStatus().Transit.LastFailureAt);
    }
}
