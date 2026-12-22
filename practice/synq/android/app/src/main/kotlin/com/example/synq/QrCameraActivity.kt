package com.example.synq

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.view.Gravity
import android.view.ViewGroup
import android.widget.Button
import android.widget.FrameLayout
import android.widget.TextView
import androidx.activity.ComponentActivity
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.core.content.ContextCompat
import com.google.mlkit.vision.barcode.BarcodeScanning
import com.google.mlkit.vision.barcode.BarcodeScannerOptions
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.common.InputImage
import org.json.JSONObject
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

class QrCameraActivity : ComponentActivity() {
    private val executor = Executors.newSingleThreadExecutor()
    private var scanner: com.google.mlkit.vision.barcode.BarcodeScanner? = null
    private val busy = AtomicBoolean(false)
    private var provider: ProcessCameraProvider? = null
    private var camera: androidx.camera.core.Camera? = null
    private var torch = false
    private lateinit var hint: TextView

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val frame = FrameLayout(this)
        val preview = PreviewView(this)
        frame.addView(preview, FrameLayout.LayoutParams(-1, -1))
        hint = TextView(this).apply { text = "Point at the other device’s SYNQ QR code"; setTextColor(-1); setBackgroundColor(0x99000000.toInt()); textSize = 16f; setPadding(24, 20, 24, 20); gravity = Gravity.CENTER }
        frame.addView(hint, FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM))
        val close = Button(this).apply { text = "Close"; setOnClickListener { finish() } }
        frame.addView(close, FrameLayout.LayoutParams(-2, -2, Gravity.TOP or Gravity.START))
        val flash = Button(this).apply { text = "Flashlight"; isEnabled = false; setOnClickListener { torch = !torch; camera?.cameraControl?.enableTorch(torch) } }
        frame.addView(flash, FrameLayout.LayoutParams(-2, -2, Gravity.TOP or Gravity.END))
        setContentView(frame)
        try {
            scanner = BarcodeScanning.getClient(BarcodeScannerOptions.Builder().setBarcodeFormats(Barcode.FORMAT_QR_CODE).build())
        } catch (e: Exception) {
            android.util.Log.e("SynqQrScanner", "Could not initialize barcode scanner", e)
            hint.text = "Unable to start the QR scanner. Close and try again."
            return
        }
        val future = ProcessCameraProvider.getInstance(this)
        future.addListener({
            try {
                if (isFinishing || isDestroyed) return@addListener
                provider = future.get()
                val usePreview = Preview.Builder().build().also { it.setSurfaceProvider(preview.surfaceProvider) }
                val analysis = ImageAnalysis.Builder().setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST).build()
                analysis.setAnalyzer(executor, ::analyze)
                camera = provider!!.bindToLifecycle(this, CameraSelector.DEFAULT_BACK_CAMERA, usePreview, analysis)
                flash.isEnabled = camera?.cameraInfo?.hasFlashUnit() == true
            } catch (e: Exception) {
                android.util.Log.e("SynqQrScanner", "Could not start camera", e)
                hint.text = "Camera unavailable. Close other camera apps and try again."
            }
        }, ContextCompat.getMainExecutor(this))
    }

    @androidx.camera.core.ExperimentalGetImage
    private fun analyze(proxy: ImageProxy) {
        val media = proxy.image
        val activeScanner = scanner
        if (media == null || activeScanner == null || !busy.compareAndSet(false, true)) { proxy.close(); return }
        activeScanner.process(InputImage.fromMediaImage(media, proxy.imageInfo.rotationDegrees))
            .addOnSuccessListener { codes ->
                val raw = codes.firstOrNull()?.rawValue
                if (raw != null) {
                    val valid = try {
                        val qr = JSONObject(raw)
                        val parts = qr.optString("ip").split('.')
                        raw.length <= 2048 && qr.optString("app") == "synq1" &&
                            parts.size == 4 && parts.all { it.isNotEmpty() && it.all(Char::isDigit) && (it.toIntOrNull() ?: 256) in 0..255 } &&
                            qr.optInt("port", 0) in 1..65535 && qr.optString("token").matches(Regex("^[a-f0-9]{64}$"))
                    } catch (_: Exception) { false }
                    if (valid) {
                        setResult(Activity.RESULT_OK, Intent().putExtra("qr", raw))
                        finish()
                    } else runOnUiThread { hint.text = "This is not a supported SYNQ QR code. Try another code." }
                }
            }
            .addOnCompleteListener { proxy.close(); if (!isFinishing) busy.set(false) }
    }

    override fun onDestroy() {
        provider?.unbindAll()
        scanner?.close()
        scanner = null
        executor.shutdown()
        super.onDestroy()
    }
}

