namespace TravelPlanner.Domain.Trips;

/// <summary>Orari calcolati di una tappa, in minuti dall'inizio della giornata (possono superare 1440).</summary>
public record ScheduledStop(int ArrivalMinute, int DepartureMinute, int WaitMinutes, int LateMinutes);

/// <summary>Calcolo a cascata degli orari di una giornata.</summary>
public static class DaySchedule
{
    /// <summary>
    /// arrivo(i+1) = partenza(i) + tempo di spostamento(i). Una tappa con orario fisso non inizia prima di quell'ora
    /// (si attende); se non lo si raggiunge in tempo si segnala il ritardo.
    /// </summary>
    /// <param name="travelMinutes">Tempo di spostamento verso ciascuna tappa successiva; assente = 0 (le tratte arrivano con M4).</param>
    /// <param name="delay">
    /// Ritardo del gruppo (M28): si arriva alla tappa <c>Index</c> e alle successive <c>Minutes</c> dopo il previsto. Le
    /// tappe a orario fisso lo assorbono con l'attesa, se c'è, altrimenti mostrano il ritardo.
    /// </param>
    public static IReadOnlyList<ScheduledStop> Compute(
        TimeOnly start,
        IReadOnlyList<(int DurationMinutes, TimeOnly? FixedTime)> stops,
        IReadOnlyList<int>? travelMinutes = null,
        int startTravelMinutes = 0,
        (int Index, int Minutes)? delay = null) =>
        Compute(start.Hour * 60 + start.Minute, stops, travelMinutes, startTravelMinutes, delay);

    /// <param name="startMinute">Minuto di partenza dalla mezzanotte della giornata (oltre 1440 = giorno dopo, es. dopo un treno).</param>
    public static IReadOnlyList<ScheduledStop> Compute(
        int startMinute,
        IReadOnlyList<(int DurationMinutes, TimeOnly? FixedTime)> stops,
        IReadOnlyList<int>? travelMinutes = null,
        int startTravelMinutes = 0,
        (int Index, int Minutes)? delay = null)
    {
        var result = new List<ScheduledStop>(stops.Count);
        // Con un punto di partenza (es. l'hotel) si arriva alla prima tappa dopo il primo spostamento.
        var clock = startMinute + startTravelMinutes;
        for (var i = 0; i < stops.Count; i++)
        {
            if (i > 0 && travelMinutes is not null && i - 1 < travelMinutes.Count)
                clock += travelMinutes[i - 1];
            if (delay is { } shift && shift.Index == i)
                clock = Math.Max(0, clock + shift.Minutes);

            var (duration, fixedTime) = stops[i];
            int wait = 0, late = 0;
            if (fixedTime is { } fixedAt)
            {
                var fixedMinute = FixedMinute(clock, fixedAt.Hour * 60 + fixedAt.Minute);
                if (clock <= fixedMinute)
                    wait = fixedMinute - clock;
                else
                    late = clock - fixedMinute;
                clock += wait;
            }

            result.Add(new ScheduledStop(clock, clock + duration, wait, late));
            clock += duration;
        }
        return result;
    }

    /// <summary>
    /// Il minuto di un'ora fissa arrivando al minuto <paramref name="clock"/>: nello stesso giorno (anche oltre la
    /// mezzanotte), oppure la notte dopo per un'ora prima delle 5 a cui si arriva dopo le 6 (il concerto delle 00:30 dopo
    /// la cena). Come nell'app (<c>fixedMinuteOf</c>).
    /// </summary>
    public static int FixedMinute(int clock, int fixedAt) =>
        clock / 1440 * 1440 + fixedAt + (fixedAt < NightEnd && clock % 1440 >= MorningStart ? 1440 : 0);

    private const int NightEnd = 5 * 60;

    private const int MorningStart = 6 * 60;
}
