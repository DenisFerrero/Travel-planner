using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using TravelPlanner.Api.Localization;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.Hosting;

public class MessageTranslatorTests
{
    private static readonly MessageTranslator Translator = MessageTranslator.LoadEmbedded();

    [Fact]
    public void ExactMessage_IsTranslated() =>
        Assert.Equal("Invalid or expired sign-in. Try again.", Translator.Translate("Accesso non valido o scaduto. Riprova.", "en"));

    [Fact]
    public void Spanish_IsTranslated()
    {
        Assert.Equal("Inicio de sesión no válido o caducado. Vuelve a intentarlo.", Translator.Translate("Accesso non valido o scaduto. Riprova.", "es"));
        Assert.Equal("Otro participante acaba de modificar esta parada: revisa los datos actualizados y vuelve a guardar.",
            Translator.Translate("Un altro partecipante ha appena modificato questa tappa: controlla i dati aggiornati e salva di nuovo.", "es"));
    }

    [Fact]
    public void EveryMessage_HasEveryTranslation()
    {
        static Dictionary<string, string> Load(string language) => JsonSerializer.Deserialize<Dictionary<string, string>>(
            typeof(MessageTranslator).Assembly.GetManifestResourceStream($"TravelPlanner.Api.Localization.messages.{language}.json")!)!;
        var english = Load("en");
        var spanish = Load("es");
        Assert.Empty(english.Keys.Except(spanish.Keys));
        Assert.Empty(spanish.Keys.Except(english.Keys));
        // Apostrofo curvo come nei testi dell'app: con quello dritto la chiave non corrisponde più al messaggio.
        Assert.DoesNotContain(english.Concat(spanish).SelectMany(m => new[] { m.Key, m.Value }), text => text.Contains('\''));
    }

    [Theory]
    [InlineData("en", "Choose where the accommodation is.")]
    [InlineData("es", "Elige dónde está el alojamiento.")]
    public void MessageWithApostrophe_IsTranslated(string language, string expected) =>
        Assert.Equal(expected, Translator.Translate("Scegli dove si trova l’alloggio.", language));

    [Fact]
    public void Italian_IsLeftAsIs() =>
        Assert.Equal("Accesso non valido o scaduto. Riprova.", Translator.Translate("Accesso non valido o scaduto. Riprova.", "it"));

    [Fact]
    public void Template_KeepsTheValues() =>
        Assert.Equal("The nights overlap with “Hotel Monti” (10/04 to 12/04).",
            Translator.Translate("Le notti si sovrappongono a “Hotel Monti” (dal 10/04 al 12/04).", "en"));

    [Fact]
    public void ValuesThatAreMessages_AreTranslatedToo() =>
        Assert.Equal("Someone else has just changed this stop: check the updated data and save again.",
            Translator.Translate("Un altro partecipante ha appena modificato questa tappa: controlla i dati aggiornati e salva di nuovo.", "en"));

    [Fact]
    public void UnknownMessage_IsLeftAsIs() =>
        Assert.Equal("Messaggio nuovo", Translator.Translate("Messaggio nuovo", "en"));
}

public class LocalizationTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static HttpRequestMessage Request(HttpMethod method, string url, string? language, object? body = null)
    {
        var request = new HttpRequestMessage(method, url);
        if (body is not null)
            request.Content = JsonContent.Create(body);
        if (language is not null)
            request.Headers.AcceptLanguage.ParseAdd(language);
        return request;
    }

    [Theory]
    [InlineData(null, "Destinazione dell’accesso non valida.")]
    [InlineData("it-IT", "Destinazione dell’accesso non valida.")]
    [InlineData("en", "Invalid sign-in destination.")]
    [InlineData("en-GB,en;q=0.9", "Invalid sign-in destination.")]
    [InlineData("es-ES", "Destino del inicio de sesión no válido.")]
    [InlineData("fr", "Destinazione dell’accesso non valida.")]
    public async Task ValidationErrors_FollowAcceptLanguage(string? language, string expected)
    {
        var response = await factory.CreateClient().SendAsync(Request(HttpMethod.Get, "/api/auth/oidc/start?target=ios", language));

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        var problem = await response.Content.ReadFromJsonAsync<HttpValidationProblemDetails>();
        Assert.Equal([expected], problem!.Errors["target"]);
    }

    [Fact]
    public async Task ProblemTitles_AreTranslated()
    {
        var response = await factory.CreateClient().SendAsync(Request(HttpMethod.Post, "/api/auth/oidc/exchange", "en", new { code = "inventato" }));

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
        var problem = await response.Content.ReadFromJsonAsync<ProblemDetails>();
        Assert.Equal("Invalid or expired sign-in. Try again.", problem!.Title);
    }

    [Fact]
    public async Task ServiceValidation_IsTranslated()
    {
        var client = await factory.CreateUserClientAsync();
        client.DefaultRequestHeaders.AcceptLanguage.ParseAdd("en");

        var response = await client.PostAsJsonAsync("/api/trips", new { name = "", startDate = "2027-04-10", endDate = "2027-04-12" });

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        var problem = await response.Content.ReadFromJsonAsync<HttpValidationProblemDetails>();
        Assert.Contains("The name is required (at most 120 characters).", problem!.Errors.Values.SelectMany(e => e));
    }

    [Theory]
    [InlineData("it", "Richiesta non valida: controlla i dati inviati.")]
    [InlineData("en", "Invalid request: check the data you sent.")]
    [InlineData("es", "Solicitud no válida: revisa los datos enviados.")]
    public async Task MalformedBody_IsBadRequestNotServerError(string language, string title)
    {
        // C-80: una categoria inesistente nel JSON faceva rispondere 500.
        var client = await factory.CreateUserClientAsync();
        client.DefaultRequestHeaders.AcceptLanguage.ParseAdd(language);
        var trip = await (await client.PostAsJsonAsync("/api/trips", new { name = "Prova", startDate = "2027-04-10", endDate = "2027-04-10" }))
            .Content.ReadFromJsonAsync<JsonElement>();

        var response = await client.PostAsJsonAsync($"/api/trips/{trip.GetProperty("id")}/expenses",
            new { description = "Museo", category = "Activities", amount = 30 });

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        Assert.Equal(title, (await response.Content.ReadFromJsonAsync<ProblemDetails>())!.Title);
    }
}
