using TravelPlanner.Application.Common;

namespace TravelPlanner.Api.Endpoints;

public static class ServiceResultExtensions
{
    /// <summary>Traduce l'esito applicativo nella risposta HTTP (ProblemDetails per gli errori).</summary>
    public static IResult ToHttpResult<T>(this ServiceResult<T> result, Func<T, IResult>? onSuccess = null) => result.Error switch
    {
        ServiceError.Validation => Results.ValidationProblem(result.ValidationErrors ?? []),
        ServiceError.NotFound => Results.NotFound(),
        ServiceError.Conflict => Results.Problem(title: result.Message, statusCode: StatusCodes.Status409Conflict),
        _ => onSuccess is null ? Results.Ok(result.Value) : onSuccess(result.Value!),
    };
}
