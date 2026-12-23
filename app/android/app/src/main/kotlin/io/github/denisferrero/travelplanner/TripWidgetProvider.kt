package io.github.denisferrero.travelplanner

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject
import java.io.File

/**
 * Widget della schermata principale: il viaggio di oggi (prossima tappa e quando partire), altrimenti il prossimo
 * viaggio. I testi li calcola l'app in Dart (home_widget_data.dart) e li scrive in files/home_widget.json come
 * voci con l'istante da cui valgono: qui si sceglie la voce del momento e si programma il ridisegno all'inizio
 * della successiva (allarme non esatto, senza svegliare il telefono). updatePeriodMillis (30 minuti) rilegge il
 * file anche quando lo ha riscritto il controllo in background, che non può chiedere il ridisegno.
 */
class TripWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        render(context, manager, ids)
    }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) {
        render(context, manager, intArrayOf(id))
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == ACTION_TICK) refreshAll(context)
    }

    override fun onDisabled(context: Context) {
        context.getSystemService(AlarmManager::class.java)?.cancel(tickIntent(context))
    }

    private class Entry(
        val from: Long,
        val caption: String,
        val title: String,
        val detail: String?,
        val time: String?,
        val timeLabel: String?,
        val route: String,
        val accent: Boolean,
    )

    private class Snapshot(val entries: List<Entry>, val expiresAt: Long)

    companion object {
        private const val ACTION_TICK = "io.github.denisferrero.travelplanner.WIDGET_TICK"
        private const val FILE_NAME = "home_widget.json"

        /**
         * Altezza sotto la quale si usa il formato piccolo: una riga di celle è alta circa 100-120 dp, due almeno 200.
         * Si guarda l'altezza in verticale (MAX_HEIGHT); MIN_HEIGHT è quella, più bassa, in orizzontale.
         */
        private const val SMALL_HEIGHT_DP = 150

        fun ids(context: Context): IntArray =
            AppWidgetManager.getInstance(context).getAppWidgetIds(ComponentName(context, TripWidgetProvider::class.java))

        /** Ridisegna tutti i widget (dati appena scritti dall'app, o inizio di una nuova voce). */
        fun refreshAll(context: Context) {
            render(context, AppWidgetManager.getInstance(context), ids(context))
        }

        private fun render(context: Context, manager: AppWidgetManager, ids: IntArray) {
            if (ids.isEmpty()) return
            val snapshot = load(context)
            val now = System.currentTimeMillis()
            val entry = snapshot?.takeIf { now < it.expiresAt }?.let { s -> s.entries.lastOrNull { it.from <= now } ?: s.entries.firstOrNull() }
            for (id in ids) {
                val options = manager.getAppWidgetOptions(id)
                val height = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT)
                    .takeIf { it > 0 } ?: options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT)
                val small = height in 1 until SMALL_HEIGHT_DP
                manager.updateAppWidget(id, views(context, entry, small, id))
            }
            scheduleNext(context, snapshot, now)
        }

        private fun views(context: Context, entry: Entry?, small: Boolean, id: Int): RemoteViews {
            val views = RemoteViews(context.packageName, if (small) R.layout.trip_widget_small else R.layout.trip_widget_medium)
            if (entry == null) {
                // Dati assenti o vecchi: si invita ad aprire l'app, che li riscrive.
                views.setTextViewText(R.id.widget_caption, context.getString(R.string.widget_label))
                views.setTextViewText(R.id.widget_title, context.getString(R.string.widget_open_app))
                views.setViewVisibility(R.id.widget_detail, View.GONE)
                views.setViewVisibility(R.id.widget_time_box, View.GONE)
            } else {
                views.setTextViewText(R.id.widget_caption, entry.caption)
                views.setTextViewText(R.id.widget_title, entry.title)
                views.setTextViewText(R.id.widget_detail, entry.detail ?: "")
                // Nel formato piccolo il dettaglio non ci sta: restano viaggio, tappa e ora.
                views.setViewVisibility(R.id.widget_detail, if (small || entry.detail.isNullOrEmpty()) View.GONE else View.VISIBLE)
                views.setViewVisibility(R.id.widget_time_box, if (entry.time == null) View.GONE else View.VISIBLE)
                views.setTextViewText(R.id.widget_time, entry.time ?: "")
                val color = if (entry.accent) R.color.widget_accent else R.color.widget_ink
                // Da Android 12 si passa la risorsa, risolta dal launcher: cambiando tema (values-night) il colore segue
                // senza ridisegnare. Con getColor resterebbe quello del tema di quando si è disegnato.
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    views.setColor(R.id.widget_time, "setTextColor", color)
                } else {
                    views.setTextColor(R.id.widget_time, context.getColor(color))
                }
                views.setTextViewText(R.id.widget_time_label, entry.timeLabel ?: "")
                views.setViewVisibility(R.id.widget_time_label, if (entry.timeLabel == null) View.GONE else View.VISIBLE)
            }
            // Il tocco apre l'app sulla rotta della voce (MainActivity la passa a Dart, canale travel_planner/widget).
            val open = Intent(context, MainActivity::class.java).apply {
                action = MainActivity.ACTION_OPEN_ROUTE
                putExtra(MainActivity.EXTRA_ROUTE, entry?.route ?: "/trips")
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            }
            views.setOnClickPendingIntent(
                R.id.widget_root,
                PendingIntent.getActivity(context, id, open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE),
            )
            return views
        }

        /** Ridisegno all'inizio della voce successiva (o alla scadenza dei dati). */
        private fun scheduleNext(context: Context, snapshot: Snapshot?, now: Long) {
            val alarms = context.getSystemService(AlarmManager::class.java) ?: return
            val next = snapshot?.let { s -> (s.entries.map { it.from } + s.expiresAt).filter { it > now }.minOrNull() }
            if (next == null) {
                alarms.cancel(tickIntent(context))
                return
            }
            // RTC (non _WAKEUP): se lo schermo è spento si ridisegna al risveglio, senza consumare batteria.
            alarms.set(AlarmManager.RTC, next, tickIntent(context))
        }

        private fun tickIntent(context: Context): PendingIntent = PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, TripWidgetProvider::class.java).setAction(ACTION_TICK),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        private fun load(context: Context): Snapshot? = try {
            val file = File(context.filesDir, FILE_NAME)
            if (!file.exists()) {
                null
            } else {
                val json = JSONObject(file.readText())
                val array = json.getJSONArray("entries")
                val entries = (0 until array.length()).map { i ->
                    val e = array.getJSONObject(i)
                    Entry(
                        from = e.getLong("from"),
                        caption = e.getString("caption"),
                        title = e.getString("title"),
                        detail = e.optString("detail").takeIf { e.has("detail") },
                        time = e.optString("time").takeIf { e.has("time") },
                        timeLabel = e.optString("timeLabel").takeIf { e.has("timeLabel") },
                        route = e.optString("route", "/trips"),
                        accent = e.optBoolean("accent"),
                    )
                }
                if (entries.isEmpty()) null else Snapshot(entries, json.optLong("expiresAt", Long.MAX_VALUE))
            }
        } catch (e: Exception) {
            // File a metà o di una versione diversa: come se non ci fosse.
            null
        }
    }
}
