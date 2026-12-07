package com.jsankey.nmea_dashboard

import android.app.Activity
import android.content.Intent
import android.os.Handler
import android.os.Looper
import androidx.core.view.ViewCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File

class MainActivity : FlutterActivity() {
    private val handler = Handler(Looper.getMainLooper())
    private var showStatus = true
    private var showNavigation = true
    private var barsConfigured = false
    private var keyboardVisible = false
    private var pending: MethodChannel.Result? = null
    private var documentText: String? = null
    private var documentPath: String? = null
    private val restoreBars = Runnable { applyBars() }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        ViewCompat.setOnApplyWindowInsetsListener(window.decorView) { _, insets ->
            val visible = insets.isVisible(WindowInsetsCompat.Type.ime())
            if (keyboardVisible && !visible) {
                handler.removeCallbacks(restoreBars)
                handler.postDelayed(restoreBars, 1200)
            }
            keyboardVisible = visible
            insets
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger,
            "com.jsankey.nmea_dashboard/device").setMethodCallHandler { call, result ->
            when (call.method) {
                "setBars" -> {
                    showStatus = call.argument<Boolean>("status") ?: true
                    showNavigation = call.argument<Boolean>("navigation") ?: true
                    barsConfigured = true
                    applyBars()
                    result.success(null)
                }
                "captureDirectory" -> {
                    val directory = File(filesDir, "nmea-captures")
                    if (directory.isDirectory || directory.mkdirs()) {
                        result.success(directory.absolutePath)
                    } else {
                        result.error("STORAGE", "Cannot create capture directory", null)
                    }
                }
                "openPages", "saveDocument" -> {
                    if (pending != null) {
                        result.error("BUSY", "Another file operation is open", null)
                    } else {
                        pending = result
                        documentText = call.argument<String>("text")
                        documentPath = call.argument<String>("path")
                        try {
                            val intent = if (call.method == "openPages") {
                                Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                    type = "*/*"
                                    addCategory(Intent.CATEGORY_OPENABLE)
                                }
                            } else {
                                Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                                    type = call.argument<String>("mime") ?: "application/octet-stream"
                                    addCategory(Intent.CATEGORY_OPENABLE)
                                    putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
                                }
                            }
                            startActivityForResult(intent, if (call.method == "openPages") 4101 else 4102)
                        } catch (error: Exception) {
                            pending = null
                            documentText = null
                            documentPath = null
                            result.error("FILE", error.message, null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun applyBars() {
        if (!barsConfigured || keyboardVisible) {
            return
        }
        val controller = WindowCompat.getInsetsController(window, window.decorView)
        controller.systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
        if (showStatus) {
            controller.show(WindowInsetsCompat.Type.statusBars())
        } else {
            controller.hide(WindowInsetsCompat.Type.statusBars())
        }
        if (showNavigation) {
            controller.show(WindowInsetsCompat.Type.navigationBars())
        } else {
            controller.hide(WindowInsetsCompat.Type.navigationBars())
        }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) {
            applyBars()
        }
    }

    override fun onResume() {
        super.onResume()
        handler.post(restoreBars)
    }

    override fun onPostResume() {
        super.onPostResume()
        handler.post(restoreBars)
    }

    override fun onPause() {
        handler.removeCallbacks(restoreBars)
        WindowCompat.getInsetsController(window, window.decorView).show(
            WindowInsetsCompat.Type.statusBars() or WindowInsetsCompat.Type.navigationBars())
        super.onPause()
    }

    override fun onDestroy() {
        handler.removeCallbacks(restoreBars)
        super.onDestroy()
    }

    @Deprecated("Used for document picker compatibility")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != 4101 && requestCode != 4102) {
            return
        }
        val reply = pending ?: return
        val text = documentText
        val sourcePath = documentPath
        documentText = null
        documentPath = null
        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            pending = null
            reply.success(null)
            return
        }
        val uri = data.data!!
        Thread {
            try {
                val value: Any = if (requestCode == 4101) {
                    contentResolver.openInputStream(uri).use { input ->
                        requireNotNull(input) { "Cannot open selected file" }
                        val bytes = ByteArrayOutputStream()
                        val buffer = ByteArray(8192)
                        var count = input.read(buffer)
                        while (count >= 0) {
                            require(bytes.size() + count <= 2 * 1024 * 1024) { "Configuration file exceeds 2 MB" }
                            bytes.write(buffer, 0, count)
                            count = input.read(buffer)
                        }
                        bytes.toString("UTF-8")
                    }
                } else {
                    contentResolver.openOutputStream(uri, "wt").use { output ->
                        requireNotNull(output) { "Cannot write selected file" }
                        if (sourcePath != null) {
                            val source = File(sourcePath).canonicalFile
                            val directory = File(filesDir, "nmea-captures").canonicalFile
                            require(source.parentFile == directory && source.isFile) { "Invalid capture file" }
                            source.inputStream().use { it.copyTo(output) }
                        } else {
                            output.write(requireNotNull(text).toByteArray(Charsets.UTF_8))
                        }
                    }
                    true
                }
                handler.post { pending = null; reply.success(value) }
            } catch (error: Exception) {
                handler.post { pending = null; reply.error("FILE", error.message, null) }
            }
        }.start()
    }
}
