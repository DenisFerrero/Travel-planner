using System.Globalization;
using Microsoft.AspNetCore.Localization;

namespace TravelPlanner.Api.Localization;

/// <summary>Lingua delle risposte: italiano (predefinito), inglese o spagnolo, scelta dall'intestazione Accept-Language.</summary>
public static class LocalizationSetup
{
    public static readonly string[] Languages = ["it", "en", "es"];

    /// <summary>Lingua della richiesta in corso ("it", "en" o "es").</summary>
    public static string RequestLanguage(this HttpContext context) =>
        context.Features.Get<IRequestCultureFeature>()?.RequestCulture.UICulture.TwoLetterISOLanguageName is { } language && Languages.Contains(language)
            ? language
            : "it";

    public static IServiceCollection AddTravelPlannerLocalization(this IServiceCollection services)
    {
        services.AddSingleton(MessageTranslator.LoadEmbedded());
        services.AddProblemDetails(options => options.CustomizeProblemDetails = context =>
        {
            if (context.Exception is BadHttpRequestException)
                context.ProblemDetails.Title = "Richiesta non valida: controlla i dati inviati.";
            var language = context.HttpContext.RequestLanguage();
            if (language == "it")
                return;
            var translator = context.HttpContext.RequestServices.GetRequiredService<MessageTranslator>();
            var problem = context.ProblemDetails;
            if (problem.Title is not null)
                problem.Title = translator.Translate(problem.Title, language);
            if (problem.Detail is not null)
                problem.Detail = translator.Translate(problem.Detail, language);
            if (problem is HttpValidationProblemDetails validation)
                foreach (var field in validation.Errors.Keys.ToList())
                    validation.Errors[field] = [.. validation.Errors[field].Select(e => translator.Translate(e, language))];
        });
        return services;
    }

    public static IApplicationBuilder UseTravelPlannerLocalization(this IApplicationBuilder app) =>
        app.UseRequestLocalization(options =>
        {
            // Cambia solo la lingua dei testi: numeri e date nel codice restano indipendenti dalla lingua.
            options.DefaultRequestCulture = new RequestCulture(CultureInfo.InvariantCulture, new CultureInfo("it"));
            options.SupportedCultures = [CultureInfo.InvariantCulture];
            options.SupportedUICultures = [.. Languages.Select(l => new CultureInfo(l))];
            options.RequestCultureProviders = [new AcceptLanguageHeaderRequestCultureProvider()];
        });
}
