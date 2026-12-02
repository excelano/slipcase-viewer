// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

package com.excelano.slipcase.viewer

import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.UUID

class MainActivity : FlutterActivity() {
    private val pending = mutableListOf<Map<String, String>>()
    private var files: MethodChannel? = null
    private var dartReady = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        files = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.excelano.slipcase.viewer/files",
        ).also {
            it.setMethodCallHandler { call, result ->
                when (call.method) {
                    "take" -> {
                        result.success(pending.toList())
                        pending.clear()
                        dartReady = true
                    }
                    "view" -> result.success(view(File(call.arguments as String)))
                    else -> result.notImplemented()
                }
            }
        }
        take(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        take(intent)
    }

    private fun take(intent: Intent?) {
        if (intent?.action != Intent.ACTION_VIEW) return
        val uri = intent.data ?: return
        val item = copy(uri) ?: return
        intent.action = null
        if (dartReady) {
            files?.invokeMethod("open", listOf(item))
        } else {
            pending.add(item)
        }
    }

    private fun view(file: File): Boolean {
        val uri = FileProvider.getUriForFile(this, "$packageName.outgoing", file)
        val type = MimeTypeMap.getSingleton()
            .getMimeTypeFromExtension(file.extension.lowercase())
            ?: "application/octet-stream"
        val intent = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, type)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        if (packageManager.queryIntentActivities(intent, 0).none { it.activityInfo.packageName != packageName }) {
            return false
        }
        val chooser = Intent.createChooser(intent, null)
            .putExtra(Intent.EXTRA_EXCLUDE_COMPONENTS, arrayOf(componentName))
        startActivity(chooser)
        return true
    }

    private fun copy(uri: Uri): Map<String, String>? {
        val name = displayName(uri) ?: uri.lastPathSegment ?: "file"
        val dir = File(cacheDir, "incoming/${UUID.randomUUID()}").apply { mkdirs() }
        val target = File(dir, "received")
        return try {
            contentResolver.openInputStream(uri)?.use { input ->
                target.outputStream().use { input.copyTo(it) }
            } ?: return null
            mapOf("path" to target.path, "name" to name)
        } catch (e: Exception) {
            dir.deleteRecursively()
            null
        }
    }

    private fun displayName(uri: Uri): String? = try {
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
            if (it.moveToFirst()) it.getString(0) else null
        }
    } catch (e: Exception) {
        null
    }
}
