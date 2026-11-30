using System.Net;
using TravelPlanner.Application.Abstractions;

namespace TravelPlanner.Application.Auth;

/// <summary>
/// Email con il codice di accesso: HTML con i colori dell'app (tabelle e stili in linea, come vogliono i client di
/// posta) più la versione testuale. Il codice resta nell'oggetto, così si legge anche dalla notifica del telefono.
/// </summary>
public static class OtpEmail
{
    private const string Ink = "#12343B";
    private const string Paper = "#EEF2EF";
    private const string Surface = "#F8FAF8";
    private const string Contour = "#B9CBC4";
    private const string Trail = "#F2B134";
    private const string Muted = "#55696D";

    private record Texts(
        string Subject, string Preheader, string Title, string Intro, string Expiry, string Ignore, string Footer);

    private static Texts For(string code, int minutes, string language) => language switch
    {
        "en" => new Texts(
            $"Your sign-in code: {code}",
            $"{code} is your code, it expires in {minutes} minutes.",
            "Your sign-in code",
            "Enter this code in Travel Planner to sign in:",
            $"It expires in {minutes} minutes and works only once.",
            "If you didn't ask to sign in, ignore this email: without the code nobody can get into your account.",
            "Travel Planner, trip planning among friends. Access by invitation only."),
        "es" => new Texts(
            $"Tu código de acceso: {code}",
            $"{code} es tu código, caduca en {minutes} minutos.",
            "Tu código de acceso",
            "Introduce este código en Travel Planner para entrar:",
            $"Caduca en {minutes} minutos y solo vale una vez.",
            "Si no has pedido tú el acceso, ignora este correo: sin el código nadie puede entrar en tu cuenta.",
            "Travel Planner, los viajes que se organizan juntos. Acceso solo por invitación."),
        _ => new Texts(
            $"Il tuo codice di accesso: {code}",
            $"{code} è il tuo codice, scade tra {minutes} minuti.",
            "Il tuo codice di accesso",
            "Inserisci questo codice in Travel Planner per entrare:",
            $"Scade tra {minutes} minuti e vale una sola volta.",
            "Se non hai richiesto tu l'accesso, ignora questa email: senza il codice nessuno può entrare nel tuo account.",
            "Travel Planner, i viaggi da organizzare insieme. Accesso solo su invito."),
    };

    public static EmailMessage Create(string to, string code, int minutes, string language)
    {
        var t = For(code, minutes, language);
        var text = $"{t.Title}\n\n{t.Intro}\n\n    {code}\n\n{t.Expiry}\n\n{t.Ignore}\n\n-- \n{t.Footer}\n";
        return new EmailMessage(to, t.Subject, text, Html(t, code, language is "en" or "es" ? language : "it"));
    }

    private static string Html(Texts t, string code, string lang)
    {
        static string E(string s) => WebUtility.HtmlEncode(s);
        const string font = "font-family:'Segoe UI',Roboto,Helvetica,Arial,sans-serif";
        return $"""
            <!doctype html>
            <html lang="{lang}">
            <head>
            <meta charset="utf-8">
            <meta name="viewport" content="width=device-width, initial-scale=1">
            <meta name="color-scheme" content="light">
            <title>{E(t.Title)}</title>
            </head>
            <body style="margin:0;padding:0;background:{Paper};">
            <div style="display:none;max-height:0;overflow:hidden;opacity:0;">{E(t.Preheader)}</div>
            <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:{Paper};">
            <tr><td align="center" style="padding:32px 16px;">
              <table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:520px;background:{Surface};border:1px solid {Contour};border-radius:12px;overflow:hidden;">
                <tr><td style="background:{Ink};padding:20px 28px;border-bottom:4px solid {Trail};">
                  <span style="{font};font-size:20px;font-weight:700;color:#FFFFFF;letter-spacing:0.2px;">Travel Planner</span>
                </td></tr>
                <tr><td style="padding:28px 28px 8px;{font};color:{Ink};">
                  <h1 style="margin:0 0 12px;font-size:22px;line-height:1.3;font-weight:700;color:{Ink};">{E(t.Title)}</h1>
                  <p style="margin:0;font-size:16px;line-height:1.5;">{E(t.Intro)}</p>
                </td></tr>
                <tr><td align="center" style="padding:20px 28px;">
                  <div style="display:inline-block;padding:14px 24px;background:#FFFFFF;border:2px solid {Trail};border-radius:10px;font-family:Consolas,'Courier New',monospace;font-size:34px;font-weight:700;letter-spacing:8px;color:{Ink};">{E(code)}</div>
                </td></tr>
                <tr><td style="padding:0 28px 28px;{font};color:{Muted};font-size:14px;line-height:1.5;">
                  <p style="margin:0 0 12px;">{E(t.Expiry)}</p>
                  <p style="margin:0;">{E(t.Ignore)}</p>
                </td></tr>
              </table>
              <p style="margin:16px 0 0;max-width:520px;{font};font-size:12px;line-height:1.5;color:{Muted};">{E(t.Footer)}</p>
            </td></tr>
            </table>
            </body>
            </html>
            """;
    }
}
