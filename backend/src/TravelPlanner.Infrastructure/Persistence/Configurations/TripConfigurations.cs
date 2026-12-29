using System.Text.Json;
using System.Text.Json.Serialization;
using Microsoft.EntityFrameworkCore.ChangeTracking;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using TravelPlanner.Domain.Currencies;
using TravelPlanner.Domain.Notifications;
using TravelPlanner.Domain.Places;
using TravelPlanner.Domain.Routing;
using TravelPlanner.Domain.Trips;
using TravelPlanner.Domain.Users;

namespace TravelPlanner.Infrastructure.Persistence.Configurations;

public class TripConfiguration : IEntityTypeConfiguration<Trip>
{
    private static readonly JsonSerializerOptions BudgetJson = new(JsonSerializerDefaults.Web) { Converters = { new JsonStringEnumConverter() } };

    /// <summary>Sequenza dei numeri dei viaggi (<see cref="Trip.Number"/>).</summary>
    public const string NumberSequence = "trip_numbers";

    public void Configure(EntityTypeBuilder<Trip> builder)
    {
        builder.Property(t => t.Name).HasMaxLength(120);
        builder.Property(t => t.Number).HasDefaultValueSql($"nextval('{NumberSequence}')");
        builder.HasIndex(t => t.Number).IsUnique();
        builder.Property(t => t.PhotoAlbumName).HasMaxLength(200);
        builder.Property(t => t.Description).HasMaxLength(4000);
        builder.Property(t => t.TimeZone).HasMaxLength(64);
        builder.Property(t => t.Currency).HasMaxLength(3);
        builder.Property(t => t.PhotoAlbumId).HasMaxLength(64);
        builder.Property(t => t.BudgetAlert).HasConversion<string>().HasMaxLength(10).HasDefaultValue(BudgetAlert.None).HasSentinel(BudgetAlert.None);
        builder.Property(t => t.Budget)
            .HasColumnType("jsonb")
            .HasConversion(
                v => JsonSerializer.Serialize(v, BudgetJson),
                v => JsonSerializer.Deserialize<TripBudget>(v, BudgetJson),
                new ValueComparer<TripBudget?>(
                    (a, b) => JsonSerializer.Serialize(a, BudgetJson) == JsonSerializer.Serialize(b, BudgetJson),
                    v => JsonSerializer.Serialize(v, BudgetJson).GetHashCode(),
                    v => v == null ? null : JsonSerializer.Deserialize<TripBudget>(JsonSerializer.Serialize(v, BudgetJson), BudgetJson)));
        builder.HasMany(t => t.Members).WithOne().HasForeignKey(m => m.TripId).OnDelete(DeleteBehavior.Cascade);
        builder.HasMany(t => t.Days).WithOne().HasForeignKey(d => d.TripId).OnDelete(DeleteBehavior.Cascade);
        builder.HasMany(t => t.Lodgings).WithOne().HasForeignKey(l => l.TripId).OnDelete(DeleteBehavior.Cascade);
        builder.HasMany(t => t.Journeys).WithOne().HasForeignKey(j => j.TripId).OnDelete(DeleteBehavior.Cascade);
        builder.Property(t => t.JourneyDefaults)
            .HasColumnType("jsonb")
            .HasConversion(
                v => JsonSerializer.Serialize(v, BudgetJson),
                v => JsonSerializer.Deserialize<JourneyDefaults>(v, BudgetJson),
                new ValueComparer<JourneyDefaults?>((a, b) => a == b, v => v == null ? 0 : v.GetHashCode(), v => v));
    }
}

public class TripMemberConfiguration : IEntityTypeConfiguration<TripMember>
{
    public void Configure(EntityTypeBuilder<TripMember> builder)
    {
        builder.HasKey(m => new { m.TripId, m.UserId });
        builder.HasIndex(m => m.UserId);
        builder.Property(m => m.Role).HasConversion<string>().HasMaxLength(20);
        builder.HasOne(m => m.User).WithMany().HasForeignKey(m => m.UserId).OnDelete(DeleteBehavior.Cascade);
    }
}

public class TripDayConfiguration : IEntityTypeConfiguration<TripDay>
{
    private static readonly JsonSerializerOptions AnchorJson = new(JsonSerializerDefaults.Web) { Converters = { new System.Text.Json.Serialization.JsonStringEnumConverter() } };

    public void Configure(EntityTypeBuilder<TripDay> builder)
    {
        // Non univoco: spostando le date del viaggio le giornate cambiano data in blocco.
        builder.HasIndex(d => new { d.TripId, d.Date });
        builder.Property(d => d.Title).HasMaxLength(100);
        builder.Property(d => d.Notes).HasMaxLength(4000);
        builder.Property(d => d.DefaultMode).HasConversion<string>().HasMaxLength(20);
        foreach (var anchor in new[] { builder.Property(d => d.StartAnchor), builder.Property(d => d.EndAnchor) })
            anchor
                .HasColumnType("jsonb")
                .HasConversion(
                    v => JsonSerializer.Serialize(v, AnchorJson),
                    v => JsonSerializer.Deserialize<DayAnchor>(v, AnchorJson) ?? DayAnchor.Auto)
                .HasDefaultValueSql("'{\"kind\":\"Auto\"}'::jsonb");
        builder.HasMany(d => d.Stops).WithOne().HasForeignKey(s => s.DayId).OnDelete(DeleteBehavior.Cascade);
    }
}

public class StopConfiguration : IEntityTypeConfiguration<Stop>
{
    private static readonly JsonSerializerOptions JsonOptions = new(JsonSerializerDefaults.Web);

    public void Configure(EntityTypeBuilder<Stop> builder)
    {
        builder.HasIndex(s => new { s.DayId, s.SortOrder });
        builder.Property(s => s.Name).HasMaxLength(200);
        builder.Property(s => s.Location).HasColumnType("geography (point, 4326)");
        builder.Property(s => s.Address).HasMaxLength(300);
        builder.Property(s => s.Category).HasConversion<string>().HasMaxLength(30);
        builder.Property(s => s.OpeningHours).HasMaxLength(255);
        builder.Property(s => s.ArrivalMode).HasConversion<string>().HasMaxLength(20);
        builder.Property(s => s.Via)
            .HasColumnType("jsonb")
            .HasConversion(
                v => JsonSerializer.Serialize(v, JsonOptions),
                v => JsonSerializer.Deserialize<List<Waypoint>>(v, JsonOptions) ?? new List<Waypoint>(),
                new ValueComparer<List<Waypoint>>((a, b) => a!.SequenceEqual(b!), v => v.Aggregate(0, (h, w) => HashCode.Combine(h, w)), v => v.ToList()))
            .HasDefaultValueSql("'[]'::jsonb");
        builder.Property(s => s.Notes).HasMaxLength(4000);
        // Il luogo d'origine può sparire: la tappa conserva la sua copia dei dati.
        builder.HasOne<Place>().WithMany().HasForeignKey(s => s.PlaceId).OnDelete(DeleteBehavior.SetNull);
        builder.HasOne<User>().WithMany().HasForeignKey(s => s.VisitedByUserId).OnDelete(DeleteBehavior.SetNull);
    }
}

public class StopReviewConfiguration : IEntityTypeConfiguration<StopReview>
{
    public void Configure(EntityTypeBuilder<StopReview> builder)
    {
        builder.HasKey(r => new { r.StopId, r.UserId });
        builder.HasIndex(r => r.TripId);
        builder.Property(r => r.Comment).HasMaxLength(StopReview.MaxCommentLength);
        builder.HasOne<Trip>().WithMany(t => t.Reviews).HasForeignKey(r => r.TripId).OnDelete(DeleteBehavior.Cascade);
        builder.HasOne<Stop>().WithMany().HasForeignKey(r => r.StopId).OnDelete(DeleteBehavior.Cascade);
        // Il voto resta anche se l'autore non partecipa più (si vede come ex partecipante).
        builder.HasOne<User>().WithMany().HasForeignKey(r => r.UserId).OnDelete(DeleteBehavior.Cascade);
    }
}

public class DiaryEntryConfiguration : IEntityTypeConfiguration<DiaryEntry>
{
    public void Configure(EntityTypeBuilder<DiaryEntry> builder)
    {
        builder.HasIndex(e => new { e.TripId, e.DayId, e.CreatedAt });
        builder.Property(e => e.Text).HasMaxLength(DiaryEntry.MaxTextLength);
        builder.HasOne<Trip>().WithMany(t => t.Diary).HasForeignKey(e => e.TripId).OnDelete(DeleteBehavior.Cascade);
        builder.HasOne<TripDay>().WithMany().HasForeignKey(e => e.DayId).OnDelete(DeleteBehavior.Cascade);
        builder.HasOne<User>().WithMany().HasForeignKey(e => e.UserId).OnDelete(DeleteBehavior.Cascade);
    }
}

public class LodgingConfiguration : IEntityTypeConfiguration<Lodging>
{
    public void Configure(EntityTypeBuilder<Lodging> builder)
    {
        builder.HasIndex(l => new { l.TripId, l.CheckIn });
        builder.Property(l => l.Name).HasMaxLength(200);
        builder.Property(l => l.Location).HasColumnType("geography (point, 4326)");
        builder.Property(l => l.Address).HasMaxLength(300);
        builder.Property(l => l.Notes).HasMaxLength(4000);
        builder.HasOne<Place>().WithMany().HasForeignKey(l => l.PlaceId).OnDelete(DeleteBehavior.SetNull);
    }
}

public class JourneyConfiguration : IEntityTypeConfiguration<Journey>
{
    public void Configure(EntityTypeBuilder<Journey> builder)
    {
        builder.HasIndex(j => new { j.TripId, j.Date });
        builder.Property(j => j.Title).HasMaxLength(120);
        builder.Property(j => j.Notes).HasMaxLength(4000);
        builder.Property(j => j.MeetingNote).HasMaxLength(300);
        builder.OwnsOne(j => j.Placement, p =>
        {
            p.Property(x => x.DayId).HasColumnName("placement_day_id");
            p.Property(x => x.AfterStopId).HasColumnName("placement_after_stop_id");
        });
        builder.HasMany(j => j.Legs).WithOne().HasForeignKey(l => l.JourneyId).OnDelete(DeleteBehavior.Cascade);
    }
}

public class JourneyLegConfiguration : IEntityTypeConfiguration<JourneyLeg>
{
    public void Configure(EntityTypeBuilder<JourneyLeg> builder)
    {
        builder.HasIndex(l => new { l.JourneyId, l.SortOrder });
        builder.Property(l => l.Kind).HasConversion<string>().HasMaxLength(20);
        builder.Property(l => l.FromName).HasMaxLength(200);
        builder.Property(l => l.FromLocation).HasColumnType("geography (point, 4326)");
        builder.Property(l => l.FromAddress).HasMaxLength(300);
        builder.Property(l => l.FromTimeZone).HasMaxLength(64);
        builder.Property(l => l.ToName).HasMaxLength(200);
        builder.Property(l => l.ToLocation).HasColumnType("geography (point, 4326)");
        builder.Property(l => l.ToAddress).HasMaxLength(300);
        builder.Property(l => l.ToTimeZone).HasMaxLength(64);
        builder.Property(l => l.Carrier).HasMaxLength(100);
        builder.Property(l => l.Number).HasMaxLength(30);
        builder.Property(l => l.BookingCode).HasMaxLength(50);
        builder.Property(l => l.Seats).HasMaxLength(100);
        builder.Property(l => l.Terminal).HasMaxLength(50);
        builder.Property(l => l.Notes).HasMaxLength(4000);
        builder.Property(l => l.Rate).HasMaxLength(200);
        builder.Property(l => l.OpeningHours).HasMaxLength(200);
        builder.Property(l => l.ParkingLevel).HasMaxLength(30);
        builder.Property(l => l.ParkingSpot).HasMaxLength(30);
        builder.Property(l => l.ParkingTicket).HasMaxLength(50);
        builder.Property(l => l.ParkingNote).HasMaxLength(500);
        builder.Property(l => l.CheckInUrl).HasMaxLength(500);
        builder.Property(l => l.BaggageAllowance).HasMaxLength(200);
        builder.HasMany(l => l.Progress).WithOne().HasForeignKey(p => p.LegId).OnDelete(DeleteBehavior.Cascade);
        // I passi fatti servono ovunque si mostra lo spostamento (programma, Oggi, export): sempre con la tratta.
        builder.Navigation(l => l.Progress).AutoInclude();
        builder.Ignore(l => l.Family);
        builder.Ignore(l => l.IsTicketed);
        builder.Ignore(l => l.NeedsTimes);
        builder.Ignore(l => l.FixedDeparture);
        builder.Ignore(l => l.FixedArrival);
    }
}

public class JourneyLegProgressConfiguration : IEntityTypeConfiguration<JourneyLegProgress>
{
    public void Configure(EntityTypeBuilder<JourneyLegProgress> builder)
    {
        builder.ToTable("journey_leg_progress");
        builder.HasKey(p => new { p.LegId, p.UserId });
        builder.HasOne<User>().WithMany().HasForeignKey(p => p.UserId).OnDelete(DeleteBehavior.Cascade);
        builder.HasIndex(p => p.UserId);
    }
}

public class ExpenseConfiguration : IEntityTypeConfiguration<Expense>
{
    public void Configure(EntityTypeBuilder<Expense> builder)
    {
        builder.HasIndex(e => e.TripId);
        builder.Property(e => e.Description).HasMaxLength(200);
        builder.Property(e => e.Category).HasConversion<string>().HasMaxLength(20);
        builder.Property(e => e.Amount).HasPrecision(12, 2);
        builder.Property(e => e.Currency).HasMaxLength(3);
        builder.Property(e => e.ExchangeRate).HasPrecision(20, Expense.RateDecimals);
        builder.Property(e => e.SplitMode).HasConversion<string>().HasMaxLength(10).HasDefaultValue(SplitMode.Equal).HasSentinel(SplitMode.Equal);
        builder.Property(e => e.Notes).HasMaxLength(2000);
        builder.Ignore(e => e.AmountInTripCurrency);
        builder.HasOne<Trip>().WithMany(t => t.Expenses).HasForeignKey(e => e.TripId).OnDelete(DeleteBehavior.Cascade);
        builder.HasOne(e => e.PaidBy).WithMany().HasForeignKey(e => e.PaidByUserId).OnDelete(DeleteBehavior.Restrict);
        builder.HasOne<User>().WithMany().HasForeignKey(e => e.CreatedByUserId).OnDelete(DeleteBehavior.Restrict);
        // Se la giornata o la tappa spariscono la spesa resta, senza collegamento.
        builder.HasOne<TripDay>().WithMany().HasForeignKey(e => e.DayId).OnDelete(DeleteBehavior.SetNull);
        builder.HasOne<Stop>().WithMany().HasForeignKey(e => e.StopId).OnDelete(DeleteBehavior.SetNull);
        builder.HasOne<JourneyLeg>().WithMany().HasForeignKey(e => e.JourneyLegId).OnDelete(DeleteBehavior.SetNull);
    }
}

public class ChecklistItemConfiguration : IEntityTypeConfiguration<ChecklistItem>
{
    public void Configure(EntityTypeBuilder<ChecklistItem> builder)
    {
        builder.HasIndex(i => new { i.TripId, i.Kind, i.SortOrder });
        builder.Property(i => i.Kind).HasConversion<string>().HasMaxLength(10);
        builder.Property(i => i.Text).HasMaxLength(ChecklistItem.MaxTextLength);
        builder.Property(i => i.Notes).HasMaxLength(ChecklistItem.MaxNotesLength);
        builder.HasOne<Trip>().WithMany(t => t.Checklist).HasForeignKey(i => i.TripId).OnDelete(DeleteBehavior.Cascade);
        builder.HasOne<User>().WithMany().HasForeignKey(i => i.CreatedByUserId).OnDelete(DeleteBehavior.Restrict);
        // Incaricato e chi ha spuntato restano anche se non partecipano più (si vedono come ex partecipanti).
        builder.HasOne<User>().WithMany().HasForeignKey(i => i.AssigneeUserId).OnDelete(DeleteBehavior.SetNull);
        builder.HasOne<User>().WithMany().HasForeignKey(i => i.DoneByUserId).OnDelete(DeleteBehavior.SetNull);
    }
}

public class ProposalConfiguration : IEntityTypeConfiguration<Proposal>
{
    public void Configure(EntityTypeBuilder<Proposal> builder)
    {
        builder.HasIndex(p => new { p.TripId, p.CreatedAt });
        builder.Property(p => p.Question).HasMaxLength(Proposal.MaxQuestionLength);
        builder.HasOne<Trip>().WithMany(t => t.Proposals).HasForeignKey(p => p.TripId).OnDelete(DeleteBehavior.Cascade);
        builder.HasOne<User>().WithMany().HasForeignKey(p => p.CreatedByUserId).OnDelete(DeleteBehavior.Restrict);
        builder.HasOne<User>().WithMany().HasForeignKey(p => p.ClosedByUserId).OnDelete(DeleteBehavior.SetNull);
        // Giornata eliminata o tappa tolta: la proposta resta, senza collegamento.
        builder.HasOne<TripDay>().WithMany().HasForeignKey(p => p.DayId).OnDelete(DeleteBehavior.SetNull);
        builder.HasOne<Stop>().WithMany().HasForeignKey(p => p.StopId).OnDelete(DeleteBehavior.SetNull);
        builder.HasMany(p => p.Options).WithOne().HasForeignKey(o => o.ProposalId).OnDelete(DeleteBehavior.Cascade);
    }
}

public class ProposalOptionConfiguration : IEntityTypeConfiguration<ProposalOption>
{
    public void Configure(EntityTypeBuilder<ProposalOption> builder)
    {
        builder.HasIndex(o => new { o.ProposalId, o.SortOrder });
        builder.Property(o => o.Text).HasMaxLength(ProposalOption.MaxTextLength);
        builder.Property(o => o.Note).HasMaxLength(ProposalOption.MaxNoteLength);
        builder.Property(o => o.Address).HasMaxLength(300);
        builder.Property(o => o.Category).HasConversion<string>().HasMaxLength(20);
        builder.HasOne<User>().WithMany().HasForeignKey(o => o.CreatedByUserId).OnDelete(DeleteBehavior.Restrict);
    }
}

public class AttachmentConfiguration : IEntityTypeConfiguration<Attachment>
{
    public void Configure(EntityTypeBuilder<Attachment> builder)
    {
        builder.HasIndex(a => a.TripId);
        builder.Property(a => a.FileName).HasMaxLength(255);
        builder.Property(a => a.ContentType).HasMaxLength(100);
        builder.Property(a => a.StorageKey).HasMaxLength(300);
        builder.HasOne<Trip>().WithMany(t => t.Attachments).HasForeignKey(a => a.TripId).OnDelete(DeleteBehavior.Cascade);
        builder.HasOne(a => a.UploadedBy).WithMany().HasForeignKey(a => a.UploadedByUserId).OnDelete(DeleteBehavior.Restrict);
        builder.HasOne<TripDay>().WithMany().HasForeignKey(a => a.DayId).OnDelete(DeleteBehavior.SetNull);
        builder.HasOne<Stop>().WithMany().HasForeignKey(a => a.StopId).OnDelete(DeleteBehavior.SetNull);
        builder.HasOne<Lodging>().WithMany().HasForeignKey(a => a.LodgingId).OnDelete(DeleteBehavior.SetNull);
        builder.HasOne<JourneyLeg>().WithMany().HasForeignKey(a => a.JourneyLegId).OnDelete(DeleteBehavior.SetNull);
        builder.HasOne<Expense>().WithMany().HasForeignKey(a => a.ExpenseId).OnDelete(DeleteBehavior.SetNull);
    }
}

public class DeletedStopConfiguration : IEntityTypeConfiguration<DeletedStop>
{
    private static readonly JsonSerializerOptions CopyJson = new(JsonSerializerDefaults.Web) { Converters = { new JsonStringEnumConverter() } };

    public void Configure(EntityTypeBuilder<DeletedStop> builder)
    {
        builder.HasKey(d => d.StopId);
        builder.Property(d => d.StopId).ValueGeneratedNever();
        builder.HasIndex(d => new { d.TripId, d.DeletedAt });
        builder.HasIndex(d => d.DeletedAt);
        builder.Property(d => d.Content)
            .HasColumnType("jsonb")
            .HasConversion(v => JsonSerializer.Serialize(v, CopyJson), v => JsonSerializer.Deserialize<StopCopy>(v, CopyJson)!);
        // La giornata non è una chiave esterna: eliminata quella, la tappa si recupera in un'altra.
        builder.HasOne<Trip>().WithMany().HasForeignKey(d => d.TripId).OnDelete(DeleteBehavior.Cascade);
        builder.HasOne<User>().WithMany().HasForeignKey(d => d.DeletedByUserId).OnDelete(DeleteBehavior.SetNull);
    }
}

public class TripChangeConfiguration : IEntityTypeConfiguration<TripChange>
{
    public void Configure(EntityTypeBuilder<TripChange> builder)
    {
        builder.HasIndex(c => new { c.TripId, c.Version });
        builder.HasIndex(c => new { c.TripId, c.RequestKey }).HasFilter("request_key IS NOT NULL");
        builder.Property(c => c.Entity).HasMaxLength(20);
        builder.Property(c => c.Op).HasMaxLength(10);
        builder.HasOne<Trip>().WithMany().HasForeignKey(c => c.TripId).OnDelete(DeleteBehavior.Cascade);
    }
}

public class RouteCacheEntryConfiguration : IEntityTypeConfiguration<RouteCacheEntry>
{
    public void Configure(EntityTypeBuilder<RouteCacheEntry> builder)
    {
        builder.ToTable("route_cache");
        builder.HasKey(e => e.Key);
        builder.Property(e => e.Key).HasMaxLength(200);
        builder.Property(e => e.Mode).HasConversion<string>().HasMaxLength(20);
        builder.Property(e => e.Provider).HasMaxLength(20);
        builder.Property(e => e.Options).HasColumnType("jsonb");
        builder.Property(e => e.UsedAt).HasDefaultValueSql("now()");
    }
}

public class ExchangeRateConfiguration : IEntityTypeConfiguration<ExchangeRate>
{
    public void Configure(EntityTypeBuilder<ExchangeRate> builder)
    {
        builder.ToTable("exchange_rates");
        builder.HasKey(r => new { r.Date, r.Currency });
        builder.Property(r => r.Currency).HasMaxLength(3);
        builder.Property(r => r.PerEuro).HasPrecision(18, 8);
    }
}

public class ChecklistTemplateConfiguration : IEntityTypeConfiguration<ChecklistTemplate>
{
    private static readonly JsonSerializerOptions ItemsJson = new(JsonSerializerDefaults.Web) { Converters = { new JsonStringEnumConverter() } };

    public void Configure(EntityTypeBuilder<ChecklistTemplate> builder)
    {
        builder.Property(t => t.Name).HasMaxLength(ChecklistTemplate.MaxNameLength);
        builder.HasIndex(t => t.OwnerId);
        builder.Property(t => t.Items)
            .HasColumnType("jsonb")
            .HasConversion(
                v => JsonSerializer.Serialize(v, ItemsJson),
                v => JsonSerializer.Deserialize<List<ChecklistTemplateItem>>(v, ItemsJson) ?? new List<ChecklistTemplateItem>(),
                new ValueComparer<List<ChecklistTemplateItem>>((a, b) => a!.SequenceEqual(b!), v => v.Aggregate(0, (h, i) => HashCode.Combine(h, i)), v => v.ToList()));
        builder.HasOne<User>().WithMany().HasForeignKey(t => t.OwnerId).OnDelete(DeleteBehavior.Cascade);
    }
}

public class RainAlertConfiguration : IEntityTypeConfiguration<RainAlert>
{
    public void Configure(EntityTypeBuilder<RainAlert> builder)
    {
        builder.HasKey(a => new { a.DayId, a.Date });
        builder.HasOne<TripDay>().WithMany().HasForeignKey(a => a.DayId).OnDelete(DeleteBehavior.Cascade);
        builder.HasOne<Trip>().WithMany().HasForeignKey(a => a.TripId).OnDelete(DeleteBehavior.Cascade);
    }
}

public class TripPhotoConfiguration : IEntityTypeConfiguration<TripPhoto>
{
    public void Configure(EntityTypeBuilder<TripPhoto> builder)
    {
        builder.HasIndex(p => new { p.TripId, p.AssetId }).IsUnique();
        builder.Property(p => p.AssetId).HasMaxLength(64);
        builder.Property(p => p.AppliedDescription).HasMaxLength(2000);
        builder.Property(p => p.AppliedTags).HasMaxLength(4000);
        builder.HasOne<Trip>().WithMany().HasForeignKey(p => p.TripId).OnDelete(DeleteBehavior.Cascade);
        builder.HasOne<User>().WithMany().HasForeignKey(p => p.UploadedByUserId).OnDelete(DeleteBehavior.SetNull);
        builder.HasOne<TripDay>().WithMany().HasForeignKey(p => p.DayId).OnDelete(DeleteBehavior.SetNull);
        builder.HasOne<Stop>().WithMany().HasForeignKey(p => p.StopId).OnDelete(DeleteBehavior.SetNull);
    }
}

public class NotificationConfiguration : IEntityTypeConfiguration<Notification>
{
    public void Configure(EntityTypeBuilder<Notification> builder)
    {
        builder.HasIndex(n => new { n.UserId, n.CreatedAt });
        builder.Property(n => n.Kind).HasConversion<string>().HasMaxLength(30);
        builder.Property(n => n.Role).HasConversion<string>().HasMaxLength(20);
        builder.Property(n => n.TripName).HasMaxLength(200);
        builder.Property(n => n.ActorName).HasMaxLength(200);
        builder.Property(n => n.Subject).HasMaxLength(Notification.SubjectMaxLength);
        builder.Property(n => n.Detail).HasMaxLength(Notification.SubjectMaxLength);
        builder.Property(n => n.Place).HasMaxLength(Notification.SubjectMaxLength);
        builder.Property(n => n.Currency).HasMaxLength(3);
        builder.Property(n => n.Amount).HasPrecision(18, 2);
        builder.HasOne<User>().WithMany().HasForeignKey(n => n.UserId).OnDelete(DeleteBehavior.Cascade);
        // Viaggio eliminato: la notifica resta, senza collegamento.
        builder.HasOne<Trip>().WithMany().HasForeignKey(n => n.TripId).OnDelete(DeleteBehavior.SetNull);
    }
}

public class PushTargetConfiguration : IEntityTypeConfiguration<PushTarget>
{
    public void Configure(EntityTypeBuilder<PushTarget> builder)
    {
        builder.HasIndex(t => t.Address).IsUnique();
        builder.HasIndex(t => t.UserId);
        builder.Property(t => t.Kind).HasConversion<string>().HasMaxLength(10);
        builder.Property(t => t.Address).HasMaxLength(PushTarget.AddressMaxLength);
        builder.Property(t => t.Language).HasMaxLength(5);
        builder.HasOne<User>().WithMany().HasForeignKey(t => t.UserId).OnDelete(DeleteBehavior.Cascade);
    }
}
