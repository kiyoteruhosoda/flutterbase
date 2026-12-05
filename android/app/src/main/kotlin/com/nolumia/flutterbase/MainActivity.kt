package com.nolumia.flutterbase

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.security.keystore.StrongBoxUnavailableException
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.math.BigInteger
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.PrivateKey
import java.security.Signature
import java.security.interfaces.ECPublicKey
import java.security.spec.ECGenParameterSpec
import java.util.Locale
import java.util.TimeZone

class MainActivity : FlutterActivity() {
    /** Repairs a keyboard height left behind by the engine (see ImeInsetsRefresh). */
    private var imeInsetsRefresh: ImeInsetsRefresh? = null

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (!hasFocus) return
        // Installed at the first focus, once the Flutter view exists. Back from
        // home or recent apps, a keyboard animation cut short by going to the
        // background may have left a stale height behind.
        val refresh = imeInsetsRefresh ?: ImeInsetsRefresh.install(this)?.also { imeInsetsRefresh = it }
        refresh?.refresh("window_focus")
    }

    /** The `saveAs` call waiting for the "save to" screen to come back. */
    private var pendingSave: Pair<MethodChannel.Result, ByteArray>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, LOG_FILES_CHANNEL)
            .setMethodCallHandler { call, result ->
                try {
                    val name = fileNameFor(call.argument<String>("name") ?: "log.txt")
                    val text = (call.argument<String>("text") ?: "").toByteArray(Charsets.UTF_8)
                    when (call.method) {
                        "saveAs" -> saveAs(name, text, result)
                        "share" -> {
                            share(name, text)
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("log_files", e.javaClass.simpleName, e.message)
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, DPOP_KEY_CHANNEL)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "publicKey" -> result.success(DeviceKey.publicKey())
                        "sign" -> result.success(DeviceKey.sign(call.arguments as ByteArray))
                        "delete" -> {
                            DeviceKey.delete()
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("device_key", e.javaClass.simpleName, null)
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, DEVICE_INFO_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "profile" -> result.success(deviceProfile())
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * What a diagnostic report says about this phone
     * (docs/adr/0020-quality-improvement-mode.md). Nothing that names the person.
     */
    private fun deviceProfile(): Map<String, String> = mapOf(
        "model" to listOf(Build.MANUFACTURER, Build.MODEL)
            .filter { it.isNotBlank() }
            .distinct()
            .joinToString(" "),
        "osVersion" to "Android ${Build.VERSION.RELEASE} (SDK ${Build.VERSION.SDK_INT})",
        "locale" to Locale.getDefault().toLanguageTag(),
        "timeZone" to TimeZone.getDefault().id,
    )

    // ── Logs: save where the person can open them, or share ─────────────
    // docs/adr/0018-save-logs-where-the-person-can-open-them.md. The app's
    // own log files are in its private storage; these hand a copy to
    // Android's "save to" screen or share sheet instead.

    /** `flutterbase-log_….txt`: the app's id in front, so files from several apps can be told apart. */
    private fun fileNameFor(name: String): String =
        "${packageName.substringAfterLast('.')}-${File(name).name}"

    private fun saveAs(name: String, text: ByteArray, result: MethodChannel.Result) {
        if (pendingSave != null) {
            result.error("log_files", "busy", null)
            return
        }
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "text/plain"
            putExtra(Intent.EXTRA_TITLE, name)
        }
        pendingSave = result to text
        @Suppress("DEPRECATION")
        startActivityForResult(intent, SAVE_LOGS)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != SAVE_LOGS) {
            @Suppress("DEPRECATION")
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val (result, text) = pendingSave ?: return
        pendingSave = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null) // backed out: nothing written, nothing to say
            return
        }
        try {
            val out = contentResolver.openOutputStream(uri, "wt")
                ?: throw IllegalStateException("no output stream")
            out.use { it.write(text) }
            result.success(mapOf("name" to displayName(uri), "folder" to folderOf(uri)))
        } catch (e: Exception) {
            result.error("log_files", e.javaClass.simpleName, e.message)
        }
    }

    private fun displayName(uri: Uri): String? = try {
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null }
    } catch (e: Exception) {
        null
    }

    /**
     * Where the file went, in the words the Files app uses: the folder for
     * the phone's own storage ("primary:Download/x.txt" → "Download"),
     * otherwise the provider's name ("Downloads", "Drive").
     */
    private fun folderOf(uri: Uri): String? {
        val id = try {
            DocumentsContract.getDocumentId(uri)
        } catch (e: Exception) {
            null
        }
        if (id != null) {
            val path = when {
                id.startsWith("raw:") -> id.removePrefix("raw:").removePrefix("/storage/emulated/0/")
                uri.authority == "com.android.externalstorage.documents" -> id.substringAfter(':')
                else -> null
            }
            val folder = path?.substringBeforeLast('/', "")
            if (!folder.isNullOrEmpty()) return folder
        }
        return try {
            val authority = uri.authority ?: return null
            packageManager.resolveContentProvider(authority, 0)
                ?.loadLabel(packageManager)?.toString()
        } catch (e: Exception) {
            null
        }
    }

    private fun share(name: String, text: ByteArray) {
        val dir = File(cacheDir, LOG_SHARE_DIR).apply { mkdirs() }
        dir.listFiles()?.forEach { it.delete() } // only the latest copy is kept
        val file = File(dir, name).apply { writeBytes(text) }
        val uri = LogFileProvider.uriFor(this, file)
        val send = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_STREAM, uri)
            putExtra(Intent.EXTRA_SUBJECT, name)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        startActivity(Intent.createChooser(send, null))
    }

    /**
     * The app's own DPoP key in the Android Keystore (docs/adr/0015-dpop-device-key.md).
     *
     * P-256, signing only, never leaves the Keystore (StrongBox when the phone has one).
     * Each app has its own key: the Keystore is per app, so another app cannot use it.
     * No user authentication per use — the app signs every API call.
     */
    private object DeviceKey {
        private const val ALIAS = "dpop"
        private const val KEYSTORE = "AndroidKeyStore"

        private fun keyStore(): KeyStore = KeyStore.getInstance(KEYSTORE).apply { load(null) }

        private fun ensureKey(): KeyStore {
            val store = keyStore()
            if (!store.containsAlias(ALIAS)) {
                try {
                    generate(strongBox = true)
                } catch (e: StrongBoxUnavailableException) {
                    generate(strongBox = false)
                }
            }
            return store
        }

        private fun generate(strongBox: Boolean) {
            val spec = KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_SIGN)
                .setAlgorithmParameterSpec(ECGenParameterSpec("secp256r1"))
                .setDigests(KeyProperties.DIGEST_SHA256)
                .setIsStrongBoxBacked(strongBox)
                .build()
            KeyPairGenerator.getInstance(KeyProperties.KEY_ALGORITHM_EC, KEYSTORE).run {
                initialize(spec)
                generateKeyPair()
            }
        }

        /** The public key's coordinates, 32 bytes each (big-endian). */
        fun publicKey(): Map<String, ByteArray> {
            val key = ensureKey().getCertificate(ALIAS).publicKey as ECPublicKey
            return mapOf("x" to fixed32(key.w.affineX), "y" to fixed32(key.w.affineY))
        }

        /** SHA256withECDSA over [message]; the signature is DER (Dart converts it to JOSE). */
        fun sign(message: ByteArray): ByteArray {
            val key = ensureKey().getKey(ALIAS, null) as PrivateKey
            return Signature.getInstance("SHA256withECDSA").run {
                initSign(key)
                update(message)
                sign()
            }
        }

        fun delete() {
            val store = keyStore()
            if (store.containsAlias(ALIAS)) store.deleteEntry(ALIAS)
        }

        private fun fixed32(value: BigInteger): ByteArray {
            val bytes = value.toByteArray()
            return when {
                bytes.size == 32 -> bytes
                bytes.size > 32 -> bytes.copyOfRange(bytes.size - 32, bytes.size)
                else -> ByteArray(32 - bytes.size) + bytes
            }
        }
    }

    private companion object {
        const val DPOP_KEY_CHANNEL = "nolumia/dpop_key"
        const val DEVICE_INFO_CHANNEL = "nolumia/device_info"
        const val LOG_FILES_CHANNEL = "nolumia/log_files"
        const val SAVE_LOGS = 0x4c6f // "Lo"
        /** Must match the cache-path in res/xml/log_file_paths.xml. */
        const val LOG_SHARE_DIR = "shared_logs"
    }
}
