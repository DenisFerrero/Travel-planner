using TravelPlanner.Application.Auth;
using TravelPlanner.Domain.Users;

namespace TravelPlanner.Application.Users;

public static class UserMappings
{
    public static UserDto ToDto(this User user) => new(user.Id, user.Email, user.DisplayName, user.Locale, user.Role.ToString());
}
