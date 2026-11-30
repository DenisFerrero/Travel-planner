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
        Assert.Equal("Invalid or expired code.", Translator.Translate("Codice non valido o scaduto.", "en"));

    [Fact]
    public void Spanish_IsTranslated()
    {
        Assert.Equal("Código no válido o caducado.", Translator.Translate("Codice non valido o scaduto.", "es"));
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
    }

    [Fact]
    public void Italian_IsLeftAsIs() =>
        Assert.Equal("Codice non valido o scaduto.", Translator.Translate("Codice non valido o scaduto.", "it"));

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
    private static HttpRequestMessage OtpRequest(object body, string? language)
    {
        var request = new HttpRequestMessage(HttpMethod.Post, "/api/auth/otp/request") { Content = JsonContent.Create(body) };
        if (language is not null)
            request.Headers.AcceptLanguage.ParseAdd(language);
        return request;
    }

    [Theory]
    [InlineData(null, "Indirizzo email non valido.")]
    [InlineData("it-IT", "Indirizzo email non valido.")]
    [InlineData("en", "Invalid email address.")]
    [InlineData("en-GB,en;q=0.9", "Invalid email address.")]
    [InlineData("es-ES", "Dirección de correo no válida.")]
    [InlineData("fr", "Indirizzo email non valido.")]
    public async Task ValidationErrors_FollowAcceptLanguage(string? language, string expected)
    {
        var response = await factory.CreateClient().SendAsync(OtpRequest(new { email = "non-una-email" }, language));

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        var problem = await response.Content.ReadFromJsonAsync<HttpValidationProblemDetails>();
        Assert.Equal([expected], problem!.Errors["email"]);
    }

    [Fact]
    public async Task ProblemTitles_AreTranslated()
    {
        var email = await factory.RegisterUserAsync();
        var client = factory.CreateClient();
        (await client.SendAsync(OtpRequest(new { email }, "en"))).EnsureSuccessStatusCode();

        var second = await client.SendAsync(OtpRequest(new { email }, "en"));

        Assert.Equal(HttpStatusCode.TooManyRequests, second.StatusCode);
        var problem = await second.Content.ReadFromJsonAsync<ProblemDetails>();
        Assert.Equal("Too many code requests. Wait before asking for another one.", problem!.Title);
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

    [Theory]
    [InlineData("en", "Your sign-in code", "It expires in")]
    [InlineData("it", "Il tuo codice di accesso", "Scade tra")]
    [InlineData("es", "Tu código de acceso", "Caduca en")]
    public async Task OtpEmail_IsInTheRequestLanguage(string language, string subject, string body)
    {
        var email = await factory.RegisterUserAsync();

        (await factory.CreateClient().SendAsync(OtpRequest(new { email }, language))).EnsureSuccessStatusCode();

        var message = factory.Emails.Sent.Last(m => m.To == email);
        Assert.StartsWith(subject, message.Subject);
        Assert.Contains(body, message.TextBody);
        Assert.Contains(body, message.HtmlBody);
        Assert.Contains($"<html lang=\"{language}\">", message.HtmlBody);
        Assert.Contains(factory.Emails.LastCodeFor(email), message.HtmlBody);
    }
}
