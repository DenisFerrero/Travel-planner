using System.Globalization;
using TravelPlanner.Domain.Notifications;
using TravelPlanner.Domain.Trips;

namespace TravelPlanner.Application.Notifications;

/// <summary>
/// Testi delle notifiche push, scritti dal server nella lingua del dispositivo: gli stessi dell'elenco dell'app
/// (notificationText in app/lib/features/notifications/application/notification_texts.dart, chiavi "notif..." dei
/// file .arb). Una frase cambiata là va cambiata anche qui.
/// </summary>
public static class PushTexts
{
    public static readonly string[] Languages = ["it", "en", "es"];

    private sealed record Texts(
        Func<string, int, string> TripChanged,
        Func<string, string, string> MemberAdded,
        Func<string, string, string> RoleChanged,
        Func<string, string> MemberRemoved,
        Func<string, string, string, string> ExpenseAdded,
        Func<string, string, string, string> ExpenseChanged,
        Func<string, string, string> ExpenseDeleted,
        Func<string, string, string, string> SettlementAdded,
        Func<string, string, string> AttachmentAdded,
        Func<string, string> TripDeleted,
        Func<string, string, string> ChecklistAssigned,
        Func<string, string> BudgetAlmostReached,
        Func<string, string> BudgetExceeded,
        Func<string, string, string> ProposalAdded,
        Func<string, string, string, string> ProposalClosed,
        Func<string, int, string> DiaryAdded,
        Func<string, string, int, string> RainExpected,
        Func<bool, string, string, int, string> DebtReminder,
        Func<string, int, string, string, string> JourneyDelayed,
        string Today,
        string Tomorrow,
        string DeletedAccount,
        string Viewer,
        string Editor,
        string Owner);

    private static readonly Dictionary<string, Texts> All = new()
    {
        ["it"] = new(
            (a, n) => n == 1 ? $"{a} ha modificato il programma" : $"{a} ha fatto {n} modifiche al programma",
            (a, r) => $"{a} ti ha aggiunto al viaggio ({r})",
            (a, r) => $"{a} ha cambiato il tuo ruolo: {r}",
            a => $"{a} ti ha tolto dal viaggio",
            (a, s, m) => $"{a} ha aggiunto la spesa “{s}” ({m})",
            (a, s, m) => $"{a} ha modificato la spesa “{s}” ({m})",
            (a, s) => $"{a} ha eliminato la spesa “{s}”",
            (a, s, m) => $"{a} ha segnato come pagato: {s} ({m})",
            (a, s) => $"{a} ha caricato “{s}”",
            a => $"{a} ha eliminato il viaggio",
            (a, s) => $"{a} ti ha affidato “{s}”",
            m => $"Le spese hanno superato il 90% del budget ({m})",
            m => $"Le spese hanno superato il budget ({m})",
            (a, s) => $"{a} propone: “{s}”",
            (a, s, d) => $"{a} ha chiuso “{s}”: {d}",
            (a, n) => n == 1 ? $"{a} ha scritto nel diario" : $"{a} ha scritto {n} voci nel diario",
            (w, t, n) => $"Pioggia prevista {w} dalle {t}: " + (n == 1 ? "1 tappa all’aperto" : $"{n} tappe all’aperto"),
            (owes, s, m, n) => "Conti ancora aperti: " + (owes
                ? n == 1 ? $"devi {m} a {s}" : $"devi {m} a {n} persone"
                : n == 1 ? $"{s} ti deve {m}" : $"{n} persone ti devono {m}"),
            (l, d, t, p) => (d == 0
                ? l.Length == 0 ? "Di nuovo in orario" : $"{l} di nuovo in orario"
                : d > 0
                    ? l.Length == 0 ? $"Ritardo di {Duration(d)}" : $"{l} in ritardo di {Duration(d)}"
                    : l.Length == 0 ? $"In anticipo di {Duration(-d)}" : $"{l} in anticipo di {Duration(-d)}")
                + (p.Length == 0 ? $": arrivo alle {t}" : $": arrivo a {p} alle {t}"),
            "oggi", "domani", "Account eliminato", "Può vedere", "Può modificare", "Proprietario"),
        ["en"] = new(
            (a, n) => n == 1 ? $"{a} changed the itinerary" : $"{a} made {n} changes to the itinerary",
            (a, r) => $"{a} added you to the trip ({r})",
            (a, r) => $"{a} changed your role: {r}",
            a => $"{a} removed you from the trip",
            (a, s, m) => $"{a} added the expense “{s}” ({m})",
            (a, s, m) => $"{a} changed the expense “{s}” ({m})",
            (a, s) => $"{a} deleted the expense “{s}”",
            (a, s, m) => $"{a} marked as paid: {s} ({m})",
            (a, s) => $"{a} uploaded “{s}”",
            a => $"{a} deleted the trip",
            (a, s) => $"{a} put you in charge of “{s}”",
            m => $"Expenses have passed 90% of the budget ({m})",
            m => $"Expenses have gone over the budget ({m})",
            (a, s) => $"{a} proposes: “{s}”",
            (a, s, d) => $"{a} closed “{s}”: {d}",
            (a, n) => n == 1 ? $"{a} wrote in the diary" : $"{a} wrote {n} diary entries",
            (w, t, n) => $"Rain expected {w} from {t}: " + (n == 1 ? "1 outdoor stop" : $"{n} outdoor stops"),
            (owes, s, m, n) => "Still to settle: " + (owes
                ? n == 1 ? $"you owe {s} {m}" : $"you owe {m} to {n} people"
                : n == 1 ? $"{s} owes you {m}" : $"{n} people owe you {m}"),
            (l, d, t, p) => (d == 0
                ? l.Length == 0 ? "Back on time" : $"{l} back on time"
                : d > 0
                    ? l.Length == 0 ? $"Delay of {Duration(d)}" : $"{l} delayed by {Duration(d)}"
                    : l.Length == 0 ? $"Early by {Duration(-d)}" : $"{l} early by {Duration(-d)}")
                + (p.Length == 0 ? $": arriving at {t}" : $": arriving at {p} at {t}"),
            "today", "tomorrow", "Deleted account", "Can view", "Can edit", "Owner"),
        ["es"] = new(
            (a, n) => n == 1 ? $"{a} ha modificado el itinerario" : $"{a} ha hecho {n} cambios en el itinerario",
            (a, r) => $"{a} te ha añadido al viaje ({r})",
            (a, r) => $"{a} ha cambiado tu rol: {r}",
            a => $"{a} te ha quitado del viaje",
            (a, s, m) => $"{a} ha añadido el gasto “{s}” ({m})",
            (a, s, m) => $"{a} ha modificado el gasto “{s}” ({m})",
            (a, s) => $"{a} ha eliminado el gasto “{s}”",
            (a, s, m) => $"{a} ha marcado como pagado: {s} ({m})",
            (a, s) => $"{a} ha subido “{s}”",
            a => $"{a} ha eliminado el viaje",
            (a, s) => $"{a} te ha encargado “{s}”",
            m => $"Los gastos han superado el 90 % del presupuesto ({m})",
            m => $"Los gastos han superado el presupuesto ({m})",
            (a, s) => $"{a} propone: “{s}”",
            (a, s, d) => $"{a} ha cerrado “{s}”: {d}",
            (a, n) => n == 1 ? $"{a} ha escrito en el diario" : $"{a} ha escrito {n} entradas en el diario",
            (w, t, n) => $"Lluvia prevista {w} desde las {t}: " + (n == 1 ? "1 parada al aire libre" : $"{n} paradas al aire libre"),
            (owes, s, m, n) => "Cuentas pendientes: " + (owes
                ? n == 1 ? $"debes {m} a {s}" : $"debes {m} a {n} personas"
                : n == 1 ? $"{s} te debe {m}" : $"{n} personas te deben {m}"),
            (l, d, t, p) => (d == 0
                ? l.Length == 0 ? "De nuevo en hora" : $"{l} de nuevo en hora"
                : d > 0
                    ? l.Length == 0 ? $"Retraso de {Duration(d)}" : $"{l} con retraso de {Duration(d)}"
                    : l.Length == 0 ? $"Adelanto de {Duration(-d)}" : $"{l} con adelanto de {Duration(-d)}")
                + (p.Length == 0 ? $": llegada a las {t}" : $": llegada a {p} a las {t}"),
            "hoy", "mañana", "Cuenta eliminada", "Puede ver", "Puede editar", "Propietario"),
    };

    private static readonly Dictionary<string, string> CurrencySymbols = new() { ["EUR"] = "€", ["GBP"] = "£", ["USD"] = "$", ["JPY"] = "¥", ["CHF"] = "CHF" };

    /// <summary>Lingua ammessa per i testi, oppure null.</summary>
    public static string? Language(string? value) => value is not null && Languages.Contains(value) ? value : null;

    /// <summary>Testo della notifica; <paramref name="zone"/> è il fuso del viaggio, per "oggi" e "domani" della pioggia.</summary>
    public static string Body(Notification n, string language, TimeZoneInfo? zone = null)
    {
        var t = All[Language(language) ?? "it"];
        // Nome vuoto: chi ha fatto la modifica ha poi eliminato l'account.
        var actor = n.ActorName.Length == 0 ? t.DeletedAccount : n.ActorName;
        var subject = n.Subject ?? "";
        var amount = n.Amount is { } value && n.Currency is { } currency ? Money(value, currency, language) : "";
        var role = n.Role switch
        {
            TripRole.Viewer => t.Viewer,
            TripRole.Editor => t.Editor,
            TripRole.Owner => t.Owner,
            _ => "",
        };
        return n.Kind switch
        {
            NotificationKind.TripChanged => t.TripChanged(actor, n.Count),
            NotificationKind.MemberAdded => t.MemberAdded(actor, role),
            NotificationKind.RoleChanged => t.RoleChanged(actor, role),
            NotificationKind.MemberRemoved => t.MemberRemoved(actor),
            NotificationKind.ExpenseAdded => t.ExpenseAdded(actor, subject, amount),
            NotificationKind.ExpenseChanged => t.ExpenseChanged(actor, subject, amount),
            NotificationKind.ExpenseDeleted => t.ExpenseDeleted(actor, subject),
            NotificationKind.SettlementAdded => t.SettlementAdded(actor, subject, amount),
            NotificationKind.AttachmentAdded => t.AttachmentAdded(actor, subject),
            NotificationKind.TripDeleted => t.TripDeleted(actor),
            NotificationKind.ChecklistAssigned => t.ChecklistAssigned(actor, subject),
            NotificationKind.BudgetAlmostReached => t.BudgetAlmostReached(amount),
            NotificationKind.BudgetExceeded => t.BudgetExceeded(amount),
            NotificationKind.ProposalAdded => t.ProposalAdded(actor, subject),
            NotificationKind.ProposalClosed => t.ProposalClosed(actor, subject, n.Detail ?? ""),
            NotificationKind.DiaryAdded => t.DiaryAdded(actor, n.Count),
            NotificationKind.RainExpected => t.RainExpected(RainDay(n, t, language, zone), n.Detail ?? "", n.Count),
            NotificationKind.DebtReminder => t.DebtReminder(n.Amount < 0, subject,
                n.Amount is { } debt && n.Currency is { } debtCurrency ? Money(Math.Abs(debt), debtCurrency, language) : "", n.Count),
            NotificationKind.JourneyDelayed => t.JourneyDelayed(subject, (int)(n.Amount ?? 0), n.Detail ?? "", n.Place ?? ""),
            _ => "",
        };
    }

    /// <summary>
    /// Pagina dell'app aperta dalla notifica: il viaggio nella sezione giusta, l'elenco delle notifiche se il viaggio
    /// non si può aprire (notificationRoute nell'app).
    /// </summary>
    public static string Route(Notification n)
    {
        if (n.TripId is not { } tripId || n.Kind == NotificationKind.MemberRemoved)
            return "/notifications";
        var section = n.Kind switch
        {
            NotificationKind.ChecklistAssigned => "?section=lists",
            NotificationKind.BudgetAlmostReached or NotificationKind.BudgetExceeded or NotificationKind.ExpenseAdded
                or NotificationKind.ExpenseChanged or NotificationKind.ExpenseDeleted or NotificationKind.SettlementAdded
                or NotificationKind.DebtReminder => "?section=budget",
            NotificationKind.AttachmentAdded => "?section=documents",
            NotificationKind.ProposalAdded or NotificationKind.ProposalClosed => "?section=proposals",
            NotificationKind.TripChanged or NotificationKind.DiaryAdded or NotificationKind.JourneyDelayed => "?section=plan",
            NotificationKind.RainExpected => $"?section=plan&date={n.Subject}",
            _ => "",
        };
        return $"/trips/{tripId}{section}";
    }

    /// <summary>Durata come nell'app (Fmt.duration): "50 min", "1 h", "1 h 05".</summary>
    public static string Duration(int minutes) =>
        minutes < 60 ? $"{minutes} min" : minutes % 60 == 0 ? $"{minutes / 60} h" : $"{minutes / 60} h {minutes % 60:00}";

    /// <summary>Importo come nell'app: "1.234,50 €" in italiano e spagnolo, "€1,234.50" in inglese.</summary>
    public static string Money(decimal amount, string currency, string language)
    {
        var comma = language != "en";
        var number = Math.Abs(amount).ToString("#,##0.00", CultureInfo.InvariantCulture);
        if (comma)
            number = number.Replace(',', ' ').Replace('.', ',').Replace(' ', '.');
        var symbol = CurrencySymbols.GetValueOrDefault(currency, currency);
        var sign = amount < 0 ? "−" : "";
        if (comma)
            return $"{sign}{number} {symbol}";
        return symbol.Length == 1 ? $"{sign}{symbol}{number}" : $"{sign}{symbol} {number}";
    }

    /// <summary>"oggi" o "domani" rispetto a quando è partito l'avviso (nel fuso del viaggio), altrimenti la data.</summary>
    private static string RainDay(Notification n, Texts t, string language, TimeZoneInfo? zone)
    {
        if (!DateOnly.TryParseExact(n.Subject, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var date))
            return "";
        var sent = DateOnly.FromDateTime(TimeZoneInfo.ConvertTime(n.CreatedAt, zone ?? TimeZoneInfo.Utc).DateTime);
        return (date.DayNumber - sent.DayNumber) switch
        {
            0 => t.Today,
            1 => t.Tomorrow,
            _ => date.ToString("d MMM", CultureInfo.GetCultureInfo(language == "en" ? "en-GB" : language)),
        };
    }
}
