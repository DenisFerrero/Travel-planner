using System.Globalization;
using System.Net;
using System.Net.Http.Json;
using System.Xml.Linq;
using TravelPlanner.Application.ExchangeRates;
using TravelPlanner.Infrastructure.ExchangeRates;
using TravelPlanner.Tests.Infrastructure;

namespace TravelPlanner.Tests.ExchangeRates;

public class ExchangeRateTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private const string EcbXml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <gesmes:Envelope xmlns:gesmes="http://www.gesmes.org/xml/2002-08-01" xmlns="http://www.ecb.int/vocabulary/2002-08-01/eurofxref">
          <gesmes:subject>Reference rates</gesmes:subject>
          <gesmes:Sender><gesmes:name>European Central Bank</gesmes:name></gesmes:Sender>
          <Cube>
            <Cube time="2026-11-27">
              <Cube currency="USD" rate="1.0412"/>
              <Cube currency="JPY" rate="158.27"/>
              <Cube currency="CHF" rate="0.9374"/>
            </Cube>
            <Cube time="2026-11-26">
              <Cube currency="USD" rate="1.0398"/>
              <Cube currency="XXX" rate="n/a"/>
            </Cube>
          </Cube>
        </gesmes:Envelope>
        """;

    private DateOnly Today => DateOnly.FromDateTime(factory.Clock.GetUtcNow().UtcDateTime);

    private async Task<ExchangeRateDto> SuggestAsync(HttpClient client, string from, string to, DateOnly? date = null)
    {
        var response = await client.GetAsync($"/api/exchange-rates?from={from}&to={to}{(date is { } d ? $"&date={d:yyyy-MM-dd}" : "")}");
        Assert.True(response.IsSuccessStatusCode, await response.Content.ReadAsStringAsync());
        return (await response.Content.ReadFromJsonAsync<ExchangeRateDto>(ApiJson.Options))!;
    }

    /// <summary>Il sabato prima di <paramref name="daysAgo"/> giorni fa.</summary>
    private DateOnly SaturdayBefore(int daysAgo)
    {
        var d = Today.AddDays(-daysAgo);
        while (d.DayOfWeek != DayOfWeek.Saturday)
            d = d.AddDays(-1);
        return d;
    }

    [Fact]
    public void EcbXml_IsParsed_SkippingInvalidRates()
    {
        var days = EcbRatesSource.Parse(XDocument.Parse(EcbXml.Trim()));
        Assert.Equal(2, days.Count);
        Assert.Equal(new DateOnly(2026, 11, 27), days[0].Date);
        Assert.Equal(1.0412m, days[0].PerEuro["USD"]);
        Assert.Equal(158.27m, days[0].PerEuro["JPY"]);
        Assert.Equal(["USD"], days[1].PerEuro.Keys);
    }

    [Theory]
    [InlineData("0.94", "1", "1.063829787")]             // 1 CHF in EUR
    [InlineData("1", "0.94", "0.94")]                    // 1 EUR in CHF
    [InlineData("1.0412", "0.9374", "0.9003073377")]     // 1 USD in CHF, passando dall'euro
    // 1 IDR in EUR: con 6 decimali sarebbe 0,000058 (l'1% in meno); a cifre significative resta preciso.
    [InlineData("17123.45", "1", "0.000058399446")]
    [InlineData("1", "17123.45", "17123.45")]            // 1 EUR in IDR
    public void CrossRate_GoesThroughTheEuro(string from, string to, string expected)
    {
        var rate = ExchangeRateService.Cross(decimal.Parse(from, CultureInfo.InvariantCulture), decimal.Parse(to, CultureInfo.InvariantCulture));
        // Anche nel JSON, senza zeri in fondo.
        Assert.Equal(expected, rate.ToString(CultureInfo.InvariantCulture));
    }

    [Fact]
    public async Task Saturday_UsesFridayRate_AndIsStoredForLaterRequests()
    {
        var client = await factory.CreateUserClientAsync();
        var saturday = SaturdayBefore(30);
        var friday = saturday.AddDays(-1);

        var chf = await SuggestAsync(client, "CHF", "EUR", saturday);
        Assert.True(chf.Available);
        Assert.Equal(friday, chf.Date);
        Assert.Equal(1.063829787m, chf.Rate);
        Assert.Equal("BCE", chf.Source);

        // Cambio incrociato via euro, dai dati già salvati: nessun nuovo scaricamento.
        var calls = factory.ExchangeRates.Calls.Count;
        var usd = await SuggestAsync(client, "usd", "chf", saturday);
        Assert.Equal(ExchangeRateService.Cross(FakeEcbRatesSource.Usd(friday), 0.94m), usd.Rate);
        Assert.Equal(friday, usd.Date);
        Assert.Equal(calls, factory.ExchangeRates.Calls.Count);
    }

    [Fact]
    public async Task FutureDate_UsesTheLatestRate()
    {
        var client = await factory.CreateUserClientAsync();
        var rate = await SuggestAsync(client, "EUR", "USD", Today.AddDays(40));
        Assert.True(rate.Available);
        Assert.True(rate.Date <= Today && rate.Date >= Today.AddDays(-4));
    }

    [Fact]
    public async Task OldDate_ComesFromTheFullHistory()
    {
        var client = await factory.CreateUserClientAsync();
        var saturday = SaturdayBefore(400);
        var rate = await SuggestAsync(client, "EUR", "USD", saturday);
        Assert.Equal(saturday.AddDays(-1), rate.Date);
        Assert.Equal(FakeEcbRatesSource.Usd(saturday.AddDays(-1)), rate.Rate);
        Assert.Contains(EcbPeriod.All, factory.ExchangeRates.Calls);
    }

    [Fact]
    public async Task SameCurrency_UnknownCurrencyAndFailures_AreNotErrors()
    {
        var client = await factory.CreateUserClientAsync();
        Assert.Equal(1m, (await SuggestAsync(client, "EUR", "EUR")).Rate);

        // La BCE non pubblica i pesos argentini: nessun suggerimento.
        var ars = await SuggestAsync(client, "ARS", "EUR", SaturdayBefore(20));
        Assert.False(ars.Available);
        Assert.Null(ars.Rate);

        factory.ExchangeRates.Fail = true;
        try
        {
            Assert.False((await SuggestAsync(client, "CHF", "EUR", SaturdayBefore(700))).Available);
        }
        finally
        {
            factory.ExchangeRates.Fail = false;
        }
    }

    [Fact]
    public async Task InvalidCurrency_IsRejected_AndLoginIsRequired()
    {
        var client = await factory.CreateUserClientAsync();
        var invalid = await client.GetAsync("/api/exchange-rates?from=EURO&to=CHF");
        Assert.Equal(HttpStatusCode.BadRequest, invalid.StatusCode);
        Assert.Contains("from", await invalid.Content.ReadAsStringAsync());

        Assert.Equal(HttpStatusCode.Unauthorized, (await factory.CreateClient().GetAsync("/api/exchange-rates?from=CHF&to=EUR")).StatusCode);
    }
}
