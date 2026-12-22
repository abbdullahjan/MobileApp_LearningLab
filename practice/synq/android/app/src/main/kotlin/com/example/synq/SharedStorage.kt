package com.example.synq

import android.app.Activity
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.ParcelFileDescriptor
import android.provider.MediaStore
import android.webkit.MimeTypeMap
import android.Manifest
import android.content.pm.PackageManager
import android.media.MediaScannerConnection
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.security.MessageDigest
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/** MediaStore entries stay pending until Dart has finished writing and validated size. */
class SharedStorage(private val activity: Activity) {
    private val resolver = activity.contentResolver
    private val handles = mutableMapOf<String, ParcelFileDescriptor>()
    private val legacy = mutableMapOf<String, Pair<File, File>>()
    private val permissionQueue = mutableListOf<Pair<io.flutter.plugin.common.MethodCall, MethodChannel.Result>>()
    private val preferences = activity.getSharedPreferences("synq_pending_media", Context.MODE_PRIVATE)
    private val copyExecutor = Executors.newFixedThreadPool(2)
    private val cancelledCopies = ConcurrentHashMap<String, AtomicBoolean>()

    private fun mime(name: String): String {
        val ext = name.substringAfterLast('.', "").lowercase()
        return when (ext) {
            "apk" -> "application/vnd.android.package-archive"
            "zip" -> "application/zip"
            else -> MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext) ?: "application/octet-stream"
        }
    }

    fun handle(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "copyAndHash" -> {
                    val source = call.argument<String>("source") ?: throw IllegalArgumentException("Missing source")
                    val destination = call.argument<String>("destination") ?: throw IllegalArgumentException("Missing destination")
                    val id = call.argument<String>("id") ?: throw IllegalArgumentException("Missing transfer id")
                    val cancelled = AtomicBoolean(false)
                    if (cancelledCopies.putIfAbsent(id, cancelled) != null) throw IllegalStateException("Copy already running")
                    copyExecutor.execute {
                        try {
                            val digest = MessageDigest.getInstance("SHA-256")
                            val buffer = ByteArray(256 * 1024)
                            FileInputStream(source).use { input ->
                                FileOutputStream(destination).use { output ->
                                    while (true) {
                                        if (cancelled.get()) throw IllegalStateException("Cancelled")
                                        val count = input.read(buffer)
                                        if (count < 0) break
                                        digest.update(buffer, 0, count)
                                        output.write(buffer, 0, count)
                                    }
                                }
                            }
                            val hash = digest.digest().joinToString("") { "%02x".format(it.toInt() and 0xff) }
                            activity.runOnUiThread { result.success(hash) }
                        } catch (e: Exception) {
                            activity.runOnUiThread { result.error("storage", e.message ?: "Copy failed", null) }
                        } finally {
                            cancelledCopies.remove(id, cancelled)
                        }
                    }
                }
                "cancelCopy" -> {
                    cancelledCopies[call.argument<String>("id")]?.set(true)
                    result.success(null)
                }
                "supported" -> result.success(true)
                "create" -> {
                    val name = call.argument<String>("name") ?: throw IllegalArgumentException("Missing filename")
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                        if (activity.checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED) {
                            permissionQueue.add(call to result)
                            if (permissionQueue.size == 1) activity.requestPermissions(arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE), 459)
                            return
                        }
                        createLegacy(name, result)
                        return
                    }
                    val type = mime(name)
                    val (collection, folder) = when {
                        type.startsWith("image/") -> MediaStore.Images.Media.EXTERNAL_CONTENT_URI to Environment.DIRECTORY_PICTURES
                        type.startsWith("video/") -> MediaStore.Video.Media.EXTERNAL_CONTENT_URI to Environment.DIRECTORY_MOVIES
                        type.startsWith("audio/") -> MediaStore.Audio.Media.EXTERNAL_CONTENT_URI to Environment.DIRECTORY_MUSIC
                        else -> MediaStore.Downloads.EXTERNAL_CONTENT_URI to Environment.DIRECTORY_DOWNLOADS
                    }
                    val values = ContentValues().apply {
                        put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                        put(MediaStore.MediaColumns.MIME_TYPE, type)
                        put(MediaStore.MediaColumns.RELATIVE_PATH, "$folder/SYNQ/")
                        put(MediaStore.MediaColumns.IS_PENDING, 1)
                    }
                    val uri = resolver.insert(collection, values) ?: throw IllegalStateException("Unable to create a shared file")
                    try {
                        preferences.edit().putBoolean(uri.toString(), true).commit()
                        val pfd = resolver.openFileDescriptor(uri, "rw") ?: throw IllegalStateException("Unable to open shared file")
                        val handle = UUID.randomUUID().toString()
                        handles[handle] = pfd
                        result.success(mapOf("uri" to uri.toString(), "handle" to handle, "path" to "/proc/self/fd/${pfd.fd}"))
                    } catch (e: Exception) {
                        resolver.delete(uri, null, null)
                        preferences.edit().remove(uri.toString()).apply()
                        throw e
                    }
                }
                "openRead" -> {
                    val uri = Uri.parse(call.argument<String>("uri"))
                    val pfd = resolver.openFileDescriptor(uri, "r") ?: throw IllegalStateException("File unavailable")
                    val handle = UUID.randomUUID().toString()
                    handles[handle] = pfd
                    result.success(mapOf("handle" to handle, "path" to "/proc/self/fd/${pfd.fd}", "size" to pfd.statSize))
                }
                "close" -> { handles.remove(call.argument<String>("handle"))?.close(); result.success(null) }
                "publish" -> {
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                        val id = call.argument<String>("handle")
                        val pair = legacy[id] ?: throw IllegalStateException("Missing pending file")
                        if (!pair.second.createNewFile()) throw IllegalStateException("A file with that name already exists")
                        if (!pair.first.renameTo(pair.second)) {
                            pair.second.delete()
                            throw IllegalStateException("Unable to publish file")
                        }
                        legacy.remove(id)
                        preferences.edit().remove(pair.first.absolutePath).apply()
                        MediaScannerConnection.scanFile(activity, arrayOf(pair.second.absolutePath), arrayOf(mime(pair.second.name)), null)
                        result.success(null)
                        return
                    }
                    val uri = Uri.parse(call.argument<String>("uri"))
                    handles.remove(call.argument<String>("handle"))?.close()
                    val values = ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }
                    if (resolver.update(uri, values, null, null) != 1) throw IllegalStateException("Unable to publish file")
                    preferences.edit().remove(uri.toString()).commit()
                    result.success(null)
                }
                "delete" -> {
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                        val pair = legacy.remove(call.argument<String>("handle"))
                        pair?.first?.delete()
                        if (pair != null) preferences.edit().remove(pair.first.absolutePath).apply()
                        result.success(null)
                        return
                    }
                    handles.remove(call.argument<String>("handle"))?.close()
                    val uri = Uri.parse(call.argument<String>("uri"))
                    resolver.delete(uri, null, null)
                    preferences.edit().remove(uri.toString()).apply()
                    result.success(null)
                }
                "view", "share" -> {
                    val location = call.argument<String>("uri") ?: throw IllegalArgumentException("Missing file")
                    val uri = if (location.startsWith("content://")) Uri.parse(location) else FileProvider.getUriForFile(activity, "${activity.packageName}.fileProvider.com.crazecoder.openfile", File(location))
                    val type = resolver.getType(uri) ?: mime(location)
                    val intent = if (call.method == "share") Intent(Intent.ACTION_SEND).apply {
                        this.type = type
                        putExtra(Intent.EXTRA_STREAM, uri)
                    } else Intent(Intent.ACTION_VIEW).apply { setDataAndType(uri, type) }
                    intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    activity.startActivity(Intent.createChooser(intent, if (call.method == "share") "Share file" else "Open file"))
                    result.success(null)
                }
                "cleanup" -> {
                    for (key in preferences.all.keys) {
                        try {
                            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q && key.startsWith("/")) {
                                File(key).delete()
                                preferences.edit().remove(key).apply()
                                continue
                            }
                            val uri = Uri.parse(key)
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                                resolver.query(uri, arrayOf(MediaStore.MediaColumns.IS_PENDING), null, null, null)?.use { cursor ->
                                    if (cursor.moveToFirst() && cursor.getInt(0) == 1) resolver.delete(uri, null, null)
                                }
                            }
                        } catch (_: Exception) {}
                        preferences.edit().remove(key).apply()
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            result.error("storage", e.message ?: "Storage operation failed", null)
        }
    }

    @Suppress("DEPRECATION")
    private fun createLegacy(name: String, result: MethodChannel.Result) {
        val type = mime(name)
        val folder = when {
            type.startsWith("image/") -> Environment.DIRECTORY_PICTURES
            type.startsWith("video/") -> Environment.DIRECTORY_MOVIES
            type.startsWith("audio/") -> Environment.DIRECTORY_MUSIC
            else -> Environment.DIRECTORY_DOWNLOADS
        }
        val directory = File(Environment.getExternalStoragePublicDirectory(folder), "SYNQ")
        if (!directory.exists() && !directory.mkdirs()) throw IllegalStateException("Cannot create destination folder")
        val dot = name.lastIndexOf('.')
        val stem = if (dot > 0) name.substring(0, dot) else name
        val extension = if (dot > 0) name.substring(dot) else ""
        var target = File(directory, name)
        var number = 1
        while (target.exists() || legacy.values.any { it.second == target }) {
            target = File(directory, "$stem (${number++})$extension")
        }
        val temporary = File(directory, ".synq-${UUID.randomUUID()}.part")
        val id = UUID.randomUUID().toString()
        legacy[id] = temporary to target
        preferences.edit().putBoolean(temporary.absolutePath, true).commit()
        result.success(mapOf("uri" to target.absolutePath, "path" to temporary.absolutePath, "handle" to id))
    }

    fun onPermissionResult(requestCode: Int, grantResults: IntArray) {
        if (requestCode != 459) return
        val queued = permissionQueue.toList()
        permissionQueue.clear()
        for ((call, result) in queued) {
            if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) handle(call, result)
            else result.error("permission", "Storage permission denied", null)
        }
    }
}
