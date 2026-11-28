using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using TravelPlanner.Domain.Places;
using TravelPlanner.Domain.Users;

namespace TravelPlanner.Infrastructure.Persistence.Configurations;

public class PlaceConfiguration : IEntityTypeConfiguration<Place>
{
    public void Configure(EntityTypeBuilder<Place> builder)
    {
        builder.Property(p => p.Name).HasMaxLength(200);
        // geography: distanze e raggi in metri direttamente in PostGIS.
        builder.Property(p => p.Location).HasColumnType("geography (point, 4326)");
        builder.HasIndex(p => p.Location).HasMethod("gist");
        builder.HasIndex(p => p.OwnerId);
        builder.Property(p => p.Address).HasMaxLength(300);
        builder.Property(p => p.Category).HasConversion<string>().HasMaxLength(30);
        builder.Property(p => p.OsmRef).HasMaxLength(50);
        builder.Property(p => p.OpeningHours).HasMaxLength(255);
        builder.Property(p => p.Website).HasMaxLength(500);
        builder.Property(p => p.Phone).HasMaxLength(40);
        builder.Property(p => p.Notes).HasMaxLength(4000);
        builder.HasOne(p => p.Owner).WithMany().HasForeignKey(p => p.OwnerId).OnDelete(DeleteBehavior.Cascade);

        builder.HasMany(p => p.Tags).WithMany(t => t.Places).UsingEntity("place_tags");
    }
}

public class TagConfiguration : IEntityTypeConfiguration<Tag>
{
    public void Configure(EntityTypeBuilder<Tag> builder)
    {
        builder.Property(t => t.Name).HasMaxLength(40);
        builder.HasIndex(t => new { t.OwnerId, t.Name }).IsUnique();
        builder.HasOne<User>().WithMany().HasForeignKey(t => t.OwnerId).OnDelete(DeleteBehavior.Cascade);
    }
}

public class CollectionConfiguration : IEntityTypeConfiguration<Collection>
{
    public void Configure(EntityTypeBuilder<Collection> builder)
    {
        builder.Property(c => c.Name).HasMaxLength(100);
        builder.Property(c => c.Description).HasMaxLength(1000);
        builder.Property(c => c.Color).HasMaxLength(7);
        builder.HasIndex(c => c.OwnerId);
        builder.HasOne<User>().WithMany().HasForeignKey(c => c.OwnerId).OnDelete(DeleteBehavior.Cascade);

        builder.HasMany(c => c.Places).WithMany(p => p.Collections).UsingEntity("collection_places");
    }
}
