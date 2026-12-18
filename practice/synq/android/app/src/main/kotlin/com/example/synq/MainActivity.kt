package com.example.synq

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.content.Context
import android.net.wifi.WifiManager
import java.net.Inet4Address
import java.net.NetworkInterface

class MainActivity : FlutterActivity() {
    private var multicastLock: WifiManager.MulticastLock? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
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

    override fun onDestroy() {
        if (multicastLock?.isHeld == true) multicastLock?.release()
        multicastLock = null
        super.onDestroy()
    }
}
