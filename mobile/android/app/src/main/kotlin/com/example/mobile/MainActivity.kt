package com.example.mobile

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageFormat
import android.graphics.Rect
import android.graphics.YuvImage
import android.os.SystemClock
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import com.google.mediapipe.framework.image.BitmapImageBuilder
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.vision.core.RunningMode
import com.google.mediapipe.tasks.vision.facelandmarker.FaceLandmarker
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.synapsight.mediapipe/face_mesh"
    private var faceLandmarker: FaceLandmarker? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "detectFaceMesh") {
                val bytes = call.argument<ByteArray>("bytes")
                val width = call.argument<Int>("width") ?: 0
                val height = call.argument<Int>("height") ?: 0
                val rotation = call.argument<Int>("rotation") ?: 0

                if (bytes == null) {
                    result.success(null)
                    return@setMethodCallHandler
                }

                Thread {
                    try {
                        if (faceLandmarker == null) {
                            val baseOptions = BaseOptions.builder()
                                .setModelAssetPath("face_landmarker.task")
                                .build()

                            val videoOptions = FaceLandmarker.FaceLandmarkerOptions.builder()
                                .setBaseOptions(baseOptions)
                                .setMinFaceDetectionConfidence(0.5f)
                                .setMinTrackingConfidence(0.5f)
                                .setMinFacePresenceConfidence(0.5f)
                                .setNumFaces(1)
                                .setRunningMode(RunningMode.VIDEO)
                                .build()

                            faceLandmarker = FaceLandmarker.createFromOptions(applicationContext, videoOptions)
                        }

                        // Convert NV21 byte array to Bitmap
                        val yuvImage = YuvImage(bytes, ImageFormat.NV21, width, height, null)
                        val out = ByteArrayOutputStream()
                        yuvImage.compressToJpeg(Rect(0, 0, width, height), 100, out)
                        val imageBytes = out.toByteArray()
                        var bitmap = BitmapFactory.decodeByteArray(imageBytes, 0, imageBytes.size)

                        // Rotate the bitmap if needed
                        if (rotation != 0) {
                            val matrix = android.graphics.Matrix()
                            matrix.postRotate(rotation.toFloat())
                            bitmap = Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
                        }

                        val mpImage = BitmapImageBuilder(bitmap).build()
                        val frameTime = SystemClock.uptimeMillis()

                        val detectionResult = faceLandmarker?.detectForVideo(mpImage, frameTime)

                        val pointsMap = if (detectionResult != null && detectionResult.faceLandmarks().isNotEmpty()) {
                            val landmarks = detectionResult.faceLandmarks()[0]
                            landmarks.mapIndexed { index, mark ->
                                mapOf("index" to index, "x" to mark.x(), "y" to mark.y(), "z" to mark.z())
                            }
                        } else {
                            emptyList<Any>()
                        }
                        
                        android.os.Handler(android.os.Looper.getMainLooper()).post {
                            result.success(pointsMap)
                        }

                    } catch (e: Exception) {
                        println("Landmark Error: \${e.message}")
                        android.os.Handler(android.os.Looper.getMainLooper()).post {
                            result.error("ERROR", e.message, null)
                        }
                    }
                }.start()
            } else {
                result.notImplemented()
            }
        }
    }
}
