using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.ChangeTracking;
using Microsoft.EntityFrameworkCore.Infrastructure;
using TravelPlanner.Domain.Auth;
using TravelPlanner.Domain.Currencies;
using TravelPlanner.Domain.Notifications;
using TravelPlanner.Domain.Places;
using TravelPlanner.Domain.Routing;
using TravelPlanner.Domain.Trips;
using TravelPlanner.Domain.Users;

namespace TravelPlanner.Application.Abstractions;

public interface IAppDbContext
{
    DbSet<User> Users { get; }

    DbSet<LoginRequest> LoginRequests { get; }

    DbSet<RefreshToken> RefreshTokens { get; }

    DbSet<Place> Places { get; }

    DbSet<Tag> Tags { get; }

    DbSet<Collection> Collections { get; }

    DbSet<Trip> Trips { get; }

    DbSet<TripMember> TripMembers { get; }

    DbSet<TripDay> TripDays { get; }

    DbSet<Stop> Stops { get; }

    DbSet<Lodging> Lodgings { get; }

    DbSet<Journey> Journeys { get; }

    DbSet<JourneyLeg> JourneyLegs { get; }

    DbSet<JourneyLegProgress> JourneyLegProgress { get; }

    DbSet<TravelDocument> TravelDocuments { get; }

    DbSet<Expense> Expenses { get; }

    DbSet<Attachment> Attachments { get; }

    DbSet<ChecklistItem> ChecklistItems { get; }

    DbSet<ChecklistTemplate> ChecklistTemplates { get; }

    DbSet<StopReview> StopReviews { get; }

    DbSet<DiaryEntry> DiaryEntries { get; }
    DbSet<Proposal> Proposals { get; }
    DbSet<ProposalOption> ProposalOptions { get; }


    DbSet<TripChange> TripChanges { get; }

    DbSet<DeletedStop> DeletedStops { get; }

    DbSet<RouteCacheEntry> RouteCache { get; }

    DbSet<Notification> Notifications { get; }

    DbSet<PushTarget> PushTargets { get; }

    DbSet<ExchangeRate> ExchangeRates { get; }

    DbSet<RainAlert> RainAlerts { get; }

    DbSet<TripPhoto> TripPhotos { get; }

    DatabaseFacade Database { get; }

    ChangeTracker ChangeTracker { get; }

    /// <summary>
    /// Mette in fila, fino alla fine della transazione, chi rinnova, apre o chiude la stessa sessione: chi la chiude trova
    /// così tutti i token già creati.
    /// </summary>
    Task LockSessionAsync(Guid sessionId, CancellationToken cancellationToken = default);

    /// <summary>
    /// Incrementa atomicamente la versione del viaggio (bloccandone la riga fino alla fine della transazione) e la
    /// restituisce; 0 se il viaggio non c'è più.
    /// </summary>
    Task<long> IncrementTripVersionAsync(Guid tripId, DateTimeOffset now, CancellationToken cancellationToken = default);

    /// <summary>Salva un percorso calcolato; se un'altra richiesta l'ha già salvato non fa nulla.</summary>
    Task UpsertRouteCacheAsync(RouteCacheEntry entry, CancellationToken cancellationToken = default);

    Task<int> SaveChangesAsync(CancellationToken cancellationToken = default);
}
