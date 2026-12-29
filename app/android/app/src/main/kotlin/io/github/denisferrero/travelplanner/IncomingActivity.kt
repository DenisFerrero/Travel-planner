package io.github.denisferrero.travelplanner

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import java.io.File
import java.io.IOException
import kotlin.concurrent.thread

/**
 * Riceve quello che un'altra app condivide (testo o file) e lo passa a MainActivity. È un'attività a parte, senza
 * Flutter: MainActivity aperta dentro l'app che condivide sarebbe una seconda copia, con due archivi offline aperti
 * sullo stesso file.
 *
 * Il file si copia subito in cache/incoming, perché il permesso di leggerlo finisce con questa attività. Il contenuto
 * resta in memoria e non in un Intent: così un'altra app non può far aprire a MainActivity un percorso a sua scelta, e
 * tornando dai recenti non si ripete.
 */
class IncomingActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Ricreata mentre copiava (rotazione): ci pensa la prima.
        if (savedInstanceState != null) return finish()
        val uri = uriOf(intent)
        if (uri == null) return deliver(mapOf("text" to textOf(intent)))
        val type = intent.type
        thread {
            val content = try {
                copy(uri, type)
            } catch (e: TooLarge) {
                mapOf("error" to "tooLarge", "name" to e.name)
            } catch (_: Exception) {
                mapOf("error" to "unreadable")
            }
            runOnUiThread { deliver(content) }
        }
    }

    private fun deliver(content: Map<String, Any?>) {
        put(content)
        startActivity(
            Intent(this, MainActivity::class.java)
                .setAction(MainActivity.ACTION_INCOMING)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        )
        finish()
    }

    private fun uriOf(intent: Intent): Uri? = when {
        intent.action == Intent.ACTION_VIEW -> intent.data
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU -> intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        else -> @Suppress("DEPRECATION") intent.getParcelableExtra(Intent.EXTRA_STREAM)
    }

    /** Il titolo della pagina (oggetto) spesso è il nome del luogo, e il testo solo il link. */
    private fun textOf(intent: Intent): String {
        val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString().orEmpty()
        val subject = intent.getStringExtra(Intent.EXTRA_SUBJECT).orEmpty().trim()
        return (if (subject.isEmpty() || text.contains(subject)) text else "$subject\n$text").take(MAX_TEXT)
    }

    private fun copy(uri: Uri, type: String?): Map<String, Any?> {
        // Solo contenuti di altre app: mai file:// né i fornitori di questa, che leggerebbero la sua cartella privata.
        if (uri.scheme != "content" || uri.authority.orEmpty().substringAfterLast('@').startsWith(packageName)) throw IOException("URI non ammesso")
        var name = "documento"
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
            if (c.moveToFirst() && !c.isNull(0)) name = c.getString(0)
        }
        name = name.substringAfterLast('/').ifBlank { "documento" }.takeLast(120)
        if (!name.contains('.')) extensionOf(contentResolver.getType(uri) ?: type)?.let { name = "$name.$it" }

        val dir = dir(this).apply { mkdirs() }
        // Copie rimaste da una condivisione interrotta.
        dir.listFiles()?.filter { System.currentTimeMillis() - it.lastModified() > DAY }?.forEach { it.delete() }
        val copy = File.createTempFile("incoming-", null, dir)
        try {
            (contentResolver.openInputStream(uri) ?: throw IOException("vuoto")).use { input ->
                copy.outputStream().use { output ->
                    val buffer = ByteArray(64 * 1024)
                    var total = 0L
                    while (true) {
                        val read = input.read(buffer)
                        if (read < 0) break
                        total += read
                        if (total > MAX_BYTES) throw TooLarge(name)
                        output.write(buffer, 0, read)
                    }
                }
            }
        } catch (e: Exception) {
            copy.delete()
            throw e
        }
        return mapOf("name" to name, "path" to copy.absolutePath)
    }

    private fun extensionOf(type: String?): String? =
        if (type?.endsWith("apple.pkpass") == true) "pkpass" else MimeTypeMap.getSingleton().getExtensionFromMimeType(type)

    private class TooLarge(val name: String) : IOException()

    companion object {
        /** Come gli allegati (Attachments:MaxBytes sul server). */
        private const val MAX_BYTES = 20L * 1024 * 1024
        private const val MAX_TEXT = 4000
        private const val DAY = 86_400_000L

        private var waiting: Map<String, Any?>? = null

        private fun dir(context: Context) = File(context.cacheDir, "incoming")

        /** Vale l'ultima condivisione: la copia di quella mai aperta si cancella. */
        @Synchronized
        private fun put(content: Map<String, Any?>) {
            (waiting?.get("path") as? String)?.let { File(it).delete() }
            waiting = content
        }

        @Synchronized
        fun take(): Map<String, Any?>? = waiting.also { waiting = null }

        @Synchronized
        fun discard(context: Context) {
            waiting = null
            dir(context).listFiles()?.forEach { it.delete() }
        }
    }
}
