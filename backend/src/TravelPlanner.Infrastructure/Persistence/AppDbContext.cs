using Microsoft.EntityFrameworkCore;
using TravelPlanner.Application.Abstractions;
using TravelPlanner.Domain.Auth;
using TravelPlanner.Domain.Currencies;
using TravelPlanner.Domain.Notifications;
using TravelPlanner.Domain.Places;
using TravelPlanner.Domain.Routing;
using TravelPlanner.Domain.Trips;
using TravelPlanner.Domain.Users;

namespace TravelPlanner.Infrastructure.Persistence;

public class AppDbContext(DbContextOptions<AppDbContext> options) : DbContext(options), IAppDbContext
{
    public DbSet<User> Users => Set<User>();

    public DbSet<LoginRequest> LoginRequests => Set<LoginRequest>();

    public DbSet<RefreshToken> RefreshTokens => Set<RefreshToken>();

    public DbSet<Place> Places => Set<Place>();

    public DbSet<Tag> Tags => Set<Tag>();

    public DbSet<Collection> Collections => Set<Collection>();

    public DbSet<Trip> Trips => Set<Trip>();

    public DbSet<TripMember> TripMembers => Set<TripMember>();

    public DbSet<TripDay> TripDays => Set<TripDay>();

    public DbSet<Stop> Stops => Set<Stop>();

    public DbSet<Lodging> Lodgings => Set<Lodging>();

    public DbSet<Journey> Journeys => Set<Journey>();

    public DbSet<JourneyLeg> JourneyLegs => Set<JourneyLeg>();
    public DbSet<JourneyLegProgress> JourneyLegProgress => Set<JourneyLegProgress>();
    public DbSet<TravelDocument> TravelDocuments => Set<TravelDocument>();

    public DbSet<Expense> Expenses => Set<Expense>();

    public DbSet<Attachment> Attachments => Set<Attachment>();

    public DbSet<ChecklistItem> ChecklistItems => Set<ChecklistItem>();

    public DbSet<ChecklistTemplate> ChecklistTemplates => Set<ChecklistTemplate>();
    public DbSet<StopReview> StopReviews => Set<StopReview>();
    public DbSet<DiaryEntry> DiaryEntries => Set<DiaryEntry>();
    public DbSet<Proposal> Proposals => Set<Proposal>();
    public DbSet<ProposalOption> ProposalOptions => Set<ProposalOption>();


    public DbSet<TripChange> TripChanges => Set<TripChange>();

    public DbSet<DeletedStop> DeletedStops => Set<DeletedStop>();

    public DbSet<RouteCacheEntry> RouteCache => Set<RouteCacheEntry>();

    public DbSet<Notification> Notifications => Set<Notification>();

    public DbSet<PushTarget> PushTargets => Set<PushTarget>();

    public DbSet<ExchangeRate> ExchangeRates => Set<ExchangeRate>();

    public DbSet<RainAlert> RainAlerts => Set<RainAlert>();

    public DbSet<TripPhoto> TripPhotos => Set<TripPhoto>();

    public async Task UpsertRouteCacheAsync(RouteCacheEntry entry, CancellationToken cancellationToken = default) =>
        await Database.ExecuteSqlAsync($"""
            INSERT INTO route_cache (key, mode, provider, options, created_at, used_at)
            VALUES ({entry.Key}, {entry.Mode.ToString()}, {entry.Provider}, CAST({entry.Options} AS jsonb), {entry.CreatedAt}, {entry.CreatedAt})
            ON CONFLICT (key) DO UPDATE SET provider = EXCLUDED.provider, options = EXCLUDED.options, created_at = EXCLUDED.created_at, used_at = EXCLUDED.used_at
            """, cancellationToken);

    public Task LockSessionAsync(Guid sessionId, CancellationToken cancellationToken = default) =>
        Database.ExecuteSqlAsync($"SELECT pg_advisory_xact_lock(hashtextextended({sessionId.ToString()}, 0))", cancellationToken);

    public async Task<long> IncrementTripVersionAsync(Guid tripId, DateTimeOffset now, CancellationToken cancellationToken = default)
    {
        var versions = await Database
            .SqlQuery<long>($"UPDATE trips SET version = version + 1, updated_at = {now} WHERE id = {tripId} RETURNING version AS \"Value\"")
            .ToListAsync(cancellationToken);
        // Viaggio eliminato mentre si aspettava il proprio turno: nessuna versione.
        return versions.SingleOrDefault();
    }

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        modelBuilder.HasPostgresExtension("postgis");
        modelBuilder.HasSequence<int>(Configurations.TripConfiguration.NumberSequence);
        modelBuilder.ApplyConfigurationsFromAssembly(typeof(AppDbContext).Assembly);
    }
}
