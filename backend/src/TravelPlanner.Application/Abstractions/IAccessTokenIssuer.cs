using TravelPlanner.Domain.Users;

namespace TravelPlanner.Application.Abstractions;

public record AccessToken(string Token, DateTimeOffset ExpiresAt);

public interface IAccessTokenIssuer
{
    AccessToken Issue(User user, Guid sessionId);
}
