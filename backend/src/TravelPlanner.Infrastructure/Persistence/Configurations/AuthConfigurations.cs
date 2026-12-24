using System.Text.Json;
using Microsoft.EntityFrameworkCore.ChangeTracking;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using TravelPlanner.Domain.Auth;
using TravelPlanner.Domain.Users;

namespace TravelPlanner.Infrastructure.Persistence.Configurations;

public class UserConfiguration : IEntityTypeConfiguration<User>
{
    public void Configure(EntityTypeBuilder<User> builder)
    {
        builder.Property(u => u.Email).HasMaxLength(254);
        builder.HasIndex(u => u.Email).IsUnique();
        builder.Property(u => u.DisplayName).HasMaxLength(80);
        builder.Property(u => u.Locale).HasMaxLength(10);
        builder.Property(u => u.ExternalSubject).HasMaxLength(255);
        builder.HasIndex(u => u.ExternalSubject).IsUnique();
        builder.Property(u => u.ExternalUsername).HasMaxLength(255);
        builder.HasIndex(u => u.ExternalUsername).IsUnique();
        builder.Property(u => u.Home)
            .HasColumnType("jsonb")
            .HasConversion(
                v => JsonSerializer.Serialize(v, HomeJson),
                v => JsonSerializer.Deserialize<UserHome>(v, HomeJson),
                new ValueComparer<UserHome?>((a, b) => a == b, v => v == null ? 0 : v.GetHashCode(), v => v));
    }

    private static readonly JsonSerializerOptions HomeJson = new(JsonSerializerDefaults.Web);
}

public class TravelDocumentConfiguration : IEntityTypeConfiguration<TravelDocument>
{
    public void Configure(EntityTypeBuilder<TravelDocument> builder)
    {
        builder.ToTable("travel_documents");
        builder.Property(d => d.Kind).HasConversion<string>().HasMaxLength(30);
        builder.Property(d => d.Country).HasMaxLength(2);
        builder.HasOne<User>().WithMany().HasForeignKey(d => d.UserId).OnDelete(DeleteBehavior.Cascade);
        builder.HasIndex(d => new { d.UserId, d.ExpiresOn });
    }
}

public class LoginRequestConfiguration : IEntityTypeConfiguration<LoginRequest>
{
    public void Configure(EntityTypeBuilder<LoginRequest> builder)
    {
        builder.Property(r => r.StateHash).HasMaxLength(128);
        builder.HasIndex(r => r.StateHash).IsUnique();
        builder.Property(r => r.ExchangeCodeHash).HasMaxLength(128);
        builder.HasIndex(r => r.ExchangeCodeHash).IsUnique();
        builder.Property(r => r.Nonce).HasMaxLength(64);
        builder.Property(r => r.CodeVerifier).HasMaxLength(128);
        builder.Property(r => r.AppChallenge).HasMaxLength(64);
        builder.Property(r => r.Target).HasConversion<string>().HasMaxLength(16);
        builder.Property(r => r.ReturnUrl).HasMaxLength(2000);
        builder.HasIndex(r => r.ExpiresAt);
        builder.HasOne<User>().WithMany().HasForeignKey(r => r.UserId).OnDelete(DeleteBehavior.Cascade);
    }
}

public class RefreshTokenConfiguration : IEntityTypeConfiguration<RefreshToken>
{
    public void Configure(EntityTypeBuilder<RefreshToken> builder)
    {
        builder.Property(t => t.TokenHash).HasMaxLength(128);
        builder.HasIndex(t => t.TokenHash).IsUnique();
        builder.HasIndex(t => t.SessionId);
        builder.HasIndex(t => t.ParentSessionId);
        builder.Property(t => t.Device).HasMaxLength(200);
        builder.HasOne(t => t.User).WithMany().HasForeignKey(t => t.UserId).OnDelete(DeleteBehavior.Cascade);
    }
}
