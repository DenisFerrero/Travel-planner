using Microsoft.EntityFrameworkCore;
using TravelPlanner.Domain.Auth;
using TravelPlanner.Domain.Places;
using TravelPlanner.Domain.Users;

namespace TravelPlanner.Application.Abstractions;

public interface IAppDbContext
{
    DbSet<User> Users { get; }

    DbSet<OtpCode> OtpCodes { get; }

    DbSet<RefreshToken> RefreshTokens { get; }

    DbSet<Place> Places { get; }

    DbSet<Tag> Tags { get; }

    DbSet<Collection> Collections { get; }

    Task<int> SaveChangesAsync(CancellationToken cancellationToken = default);
}
