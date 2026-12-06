using TravelPlanner.Application.Auth;
using TravelPlanner.Domain.Users;

namespace TravelPlanner.Application.Users;

public static class UserMappings
{
    /// <param name="documents">Documenti per viaggiare, se letti (solo nel proprio profilo).</param>
    public static UserDto ToDto(this User user, IEnumerable<TravelDocument>? documents = null) => new(user.Id, user.Email, user.DisplayName, user.Locale,
        user.Role.ToString(),
        user.Home is { } h ? new Trips.HomeDto(h.Name, h.Latitude, h.Longitude, h.Address, h.TimeZone) : null,
        documents?.OrderBy(d => d.ExpiresOn).Select(d => new TravelDocumentDto(d.Kind, d.Country, d.ExpiresOn)).ToList());
}
