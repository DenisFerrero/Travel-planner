package io.github.denisferrero.travelplanner

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/**
 * Scelta di foto e video con la posizione dello scatto: con il permesso ACCESS_MEDIA_LOCATION e
 * MediaStore.setRequireOriginal Android non toglie il GPS dai metadati, come fa invece leggendo il file
 * attraverso i normali picker. A Dart arrivano nome, data del file e contenuto.
 *
 * Condivisione di un testo (canale travel_planner/share) con il menu di sistema, verso le app installate.
 *
 * Widget della schermata principale (canale travel_planner/widget, vedi TripWidgetProvider): ridisegno dopo che
 * l'app ha scritto i dati, numero di widget presenti e rotta del widget toccato.
 *
 * Contenuti condivisi da altre app (canale travel_planner/incoming, vedi IncomingActivity).
 *
 * Riavvio dell'app (canale travel_planner/app) dopo un cambio di server: processo nuovo, perché Firebase non può
 * passare a un altro progetto in quello già partito.
 */
class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null
    private var widgetChannel: MethodChannel? = null
    private var incomingChannel: MethodChannel? = null

    /** Rotta del widget che ha avviato l'app, letta una volta sola da Dart. */
    private var launchRoute: String? = null
    private val io = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "travel_planner/media").setMethodCallHandler { call, result ->
            if (call.method == "release") {
                // Copie già inviate o messe in coda (spostate): via dalla cache
                call.argument<List<String>>("paths").orEmpty().map(::File).filter { it.parentFile == pickedDir() }.forEach { it.delete() }
                return@setMethodCallHandler result.success(null)
            }
            if (call.method != "pick") return@setMethodCallHandler result.notImplemented()
            if (pending != null) return@setMethodCallHandler result.error("busy", "Scelta già in corso", null)
            pending = result
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
                checkSelfPermission(Manifest.permission.ACCESS_MEDIA_LOCATION) != PackageManager.PERMISSION_GRANTED
            ) {
                requestPermissions(arrayOf(Manifest.permission.ACCESS_MEDIA_LOCATION), PERMISSION_REQUEST)
            } else {
                openPicker()
            }
        }
        launchRoute = routeOf(intent)
        widgetChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "travel_planner/widget").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "refresh" -> {
                        TripWidgetProvider.refreshAll(applicationContext)
                        result.success(null)
                    }
                    "installed" -> result.success(TripWidgetProvider.ids(applicationContext).size)
                    "launchRoute" -> {
                        result.success(launchRoute)
                        launchRoute = null
                    }
                    else -> result.notImplemented()
                }
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "travel_planner/share").setMethodCallHandler { call, result ->
            if (call.method != "text") return@setMethodCallHandler result.notImplemented()
            val send = Intent(Intent.ACTION_SEND).apply {
                type = "text/plain"
                putExtra(Intent.EXTRA_TEXT, call.argument<String>("text"))
                call.argument<String>("subject")?.let { putExtra(Intent.EXTRA_SUBJECT, it) }
            }
            result.success(runCatching { startActivity(Intent.createChooser(send, call.argument<String>("subject"))) }.isSuccess)
        }
        incomingChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "travel_planner/incoming").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "take" -> result.success(IncomingActivity.take())
                    "discard" -> {
                        IncomingActivity.discard(applicationContext)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "travel_planner/app").setMethodCallHandler { call, result ->
            if (call.method == "restart") restart() else result.notImplemented()
        }
    }

    private fun restart() {
        startActivity(Intent.makeRestartActivityTask(componentName).setPackage(packageName))
        Runtime.getRuntime().exit(0)
    }

    // Tocco sul widget o condivisione da un'altra app, con questa già aperta.
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        routeOf(intent)?.let { widgetChannel?.invokeMethod("open", it) }
        if (intent.action == ACTION_INCOMING) incomingChannel?.invokeMethod("incoming", null)
    }

    private fun routeOf(intent: Intent?): String? =
        intent?.takeIf { it.action == ACTION_OPEN_ROUTE }?.getStringExtra(EXTRA_ROUTE)?.takeIf { it.startsWith("/") }

    // Anche se il permesso è negato si sceglie lo stesso: le foto arrivano senza posizione.
    @Deprecated("Deprecated in Java")
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == PERMISSION_REQUEST) openPicker()
    }

    private fun openPicker() {
        val intent = Intent(Intent.ACTION_GET_CONTENT).apply {
            type = "*/*"
            putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("image/*", "video/*"))
            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
            addCategory(Intent.CATEGORY_OPENABLE)
        }
        startActivityForResult(intent, PICK_REQUEST)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != PICK_REQUEST) return
        val result = pending ?: return
        pending = null
        if (resultCode != Activity.RESULT_OK || data == null) return result.success(emptyList<Any>())
        val uris = data.clipData?.let { clip -> (0 until clip.itemCount).map { clip.getItemAt(it).uri } }
            ?: listOfNotNull(data.data)
        io.execute {
            // Copie rimaste da una scelta precedente interrotta (app chiusa durante l'invio)
            pickedDir().listFiles()?.filter { System.currentTimeMillis() - it.lastModified() > 86_400_000 }?.forEach { it.delete() }
            val files = uris.mapIndexedNotNull { i, uri -> runCatching { read(uri, i) }.getOrNull() }
            runOnUiThread { result.success(files) }
        }
    }

    private fun read(uri: Uri, index: Int): Map<String, Any?> {
        var name = "media-$index"
        var modified: Long? = null
        var taken: Long? = null
        contentResolver.query(uri, null, null, null, null)?.use { c ->
            if (c.moveToFirst()) {
                c.getColumnIndex(OpenableColumns.DISPLAY_NAME).takeIf { it >= 0 }?.let { c.getString(it) }?.let { name = it }
                c.getColumnIndex(DocumentsContract.Document.COLUMN_LAST_MODIFIED).takeIf { it >= 0 && !c.isNull(it) }
                    ?.let { modified = c.getLong(it) }
                // Il selettore di foto di Android dà come nome solo l'identificativo (es. 1000000021.mp4), non quello
                // del file: Dart ne ricava uno come quelli della fotocamera dalla data dello scatto.
                c.getColumnIndex(MediaStore.MediaColumns.DATE_TAKEN).takeIf { it >= 0 && !c.isNull(it) }
                    ?.let { taken = c.getLong(it) }
            }
        }
        // Copiato su disco e non letto in memoria: un video può pesare centinaia di MB. Dart lo invia da qui.
        val copy = File.createTempFile("picked-", "." + name.substringAfterLast('.', "bin"), pickedDir().apply { mkdirs() })
        try {
            original(uri).use { input -> copy.outputStream().use { input.copyTo(it) } }
        } catch (e: Exception) {
            copy.delete()
            throw e
        }
        return mapOf("name" to name, "modifiedAt" to modified, "takenAt" to taken, "path" to copy.absolutePath, "size" to copy.length())
    }

    private fun pickedDir() = File(cacheDir, "picked")

    /** Il file con i metadati originali se Android lo concede, altrimenti quello normale. */
    private fun original(uri: Uri) = runCatching {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q ||
            checkSelfPermission(Manifest.permission.ACCESS_MEDIA_LOCATION) != PackageManager.PERMISSION_GRANTED
        ) error("senza permesso")
        // Dalla scelta dei documenti arriva un URI "documents": serve quello di MediaStore.
        val media = if (uri.authority == MediaStore.AUTHORITY) uri else MediaStore.getMediaUri(this, uri) ?: error("non in MediaStore")
        contentResolver.openInputStream(MediaStore.setRequireOriginal(media))!!
    }.getOrElse { contentResolver.openInputStream(uri)!! }

    companion object {
        const val ACTION_OPEN_ROUTE = "io.github.denisferrero.travelplanner.OPEN_ROUTE"
        const val EXTRA_ROUTE = "route"
        const val ACTION_INCOMING = "io.github.denisferrero.travelplanner.INCOMING"
        private const val PICK_REQUEST = 4210
        private const val PERMISSION_REQUEST = 4211
    }
}
