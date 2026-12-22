package com.example.synq

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.Settings
import android.Manifest
import android.net.wifi.WifiManager
import java.net.Inet4Address
import java.net.NetworkInterface

class MainActivity : FlutterActivity() {
    private var multicastLock: WifiManager.MulticastLock? = null
    private var storage: SharedStorage? = null
    private var scanResult: MethodChannel.Result? = null
    private var cameraPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val storageService = SharedStorage(this)
        storage = storageService
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "synq/storage").setMethodCallHandler(storageService::handle)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "synq/camera").setMethodCallHandler { call, result ->
            when (call.method) {
                "scan" -> {
                    if (scanResult != null) result.error("pending", "Scanner already open", null)
                    else if (cameraPermissionStatus() != "granted") result.error("permission", "Camera permission required", null)
                    else { scanResult = result; startActivityForResult(Intent(this, QrCameraActivity::class.java), 461) }
                }
                "status" -> result.success(cameraPermissionStatus())
                "request" -> {
                    if (checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) result.success("granted")
                    else if (cameraPermissionResult != null) result.error("pending", "Camera permission request already pending", null)
                    else {
                        cameraPermissionResult = result
                        getSharedPreferences("synq_camera", Context.MODE_PRIVATE).edit().putBoolean("requested", true).apply()
                        requestPermissions(arrayOf(Manifest.permission.CAMERA), 460)
                    }
                }
                "settings" -> {
                    startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")))
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "synq/network").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "interfaces" -> {
                        val interfaces = NetworkInterface.getNetworkInterfaces().toList()
                            .filter { it.isUp && !it.isLoopback && !it.isVirtual }
                            .flatMap { network -> network.interfaceAddresses.mapNotNull { address ->
                                val ip = address.address as? Inet4Address
                                if (ip == null || ip.isLoopbackAddress || ip.isLinkLocalAddress) null
                                else mapOf("address" to ip.hostAddress, "broadcast" to address.broadcast?.hostAddress)
                            } }
                        result.success(interfaces)
                    }
                    "acquire" -> {
                        val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                        if (multicastLock?.isHeld != true) {
                            multicastLock = wifi.createMulticastLock("synq-discovery").apply {
                                setReferenceCounted(false)
                                acquire()
                            }
                        }
                        result.success(null)
                    }
                    "release" -> {
                        if (multicastLock?.isHeld == true) multicastLock?.release()
                        multicastLock = null
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("network", e.message, null)
            }
        }
    }

    @Deprecated("Android activity result callback")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == 461) {
            scanResult?.success(if (resultCode == android.app.Activity.RESULT_OK) data?.getStringExtra("qr") else null)
            scanResult = null
        }
    }

    @Deprecated("Android permission callback")
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        storage?.onPermissionResult(requestCode, grantResults)
        if (requestCode == 460) {
            cameraPermissionResult?.success(cameraPermissionStatus())
            cameraPermissionResult = null
        }
    }

    private fun cameraPermissionStatus(): String {
        if (checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) return "granted"
        val requested = getSharedPreferences("synq_camera", Context.MODE_PRIVATE).getBoolean("requested", false)
        return if (requested && !shouldShowRequestPermissionRationale(Manifest.permission.CAMERA)) "permanentlyDenied" else "denied"
    }

    override fun onDestroy() {
        if (multicastLock?.isHeld == true) multicastLock?.release()
        multicastLock = null
        super.onDestroy()
    }
}

