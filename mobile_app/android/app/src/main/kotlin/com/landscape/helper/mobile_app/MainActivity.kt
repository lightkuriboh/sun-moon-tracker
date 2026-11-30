package com.landscape.helper.mobile_app

import android.content.Context
import android.content.pm.ApplicationInfo
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.os.Build
import android.os.Bundle
import android.view.Surface
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import kotlin.math.atan
import kotlin.math.max
import kotlin.math.min

class MainActivity : FlutterActivity() {
    companion object {
        private const val ORIENTATION_CHANNEL = "com.landscape.helper/orientation"
        private const val CAMERA_INFO_CHANNEL = "com.landscape.helper/camera_info"
    }

    private var sensorManager: SensorManager? = null
    private var orientationListener: SensorEventListener? = null
    private var magneticAccuracyListener: SensorEventListener? = null
    private var lastMagAccuracy: Int = SensorManager.SENSOR_STATUS_ACCURACY_HIGH

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val isDebuggable = (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
        if (isDebuggable) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
                setShowWhenLocked(true)
                setTurnScreenOn(true)
            } else {
                @Suppress("DEPRECATION")
                window.addFlags(
                    WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                        WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
                )
            }
            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // 1. Hardware-fused 3D Rotation Vector EventChannel (zero gimbal lock, gyro+accel+mag)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, ORIENTATION_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    if (events == null) return
                    startRotationVectorStream(events)
                }

                override fun onCancel(arguments: Any?) {
                    stopRotationVectorStream()
                }
            })

        // 2. Physical Camera2 Lens Intrinsics MethodChannel (exact FOV from focal length & sensor size)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CAMERA_INFO_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "getBackCameraIntrinsics") {
                    val requestedId = call.argument<String>("cameraId")
                    result.success(getBackCameraIntrinsics(requestedId))
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun getDisplayRotationDegrees(): Double {
        val rot = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            display?.rotation ?: Surface.ROTATION_0
        } else {
            @Suppress("DEPRECATION")
            windowManager.defaultDisplay?.rotation ?: Surface.ROTATION_0
        }
        return when (rot) {
            Surface.ROTATION_90 -> 90.0
            Surface.ROTATION_180 -> 180.0
            Surface.ROTATION_270 -> 270.0
            else -> 0.0
        }
    }

    private fun startRotationVectorStream(events: EventChannel.EventSink) {
        stopRotationVectorStream()
        val sm = getSystemService(Context.SENSOR_SERVICE) as? SensorManager ?: run {
            events.endOfStream()
            return
        }
        sensorManager = sm

        val rotSensor = sm.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)
            ?: sm.getDefaultSensor(Sensor.TYPE_GEOMAGNETIC_ROTATION_VECTOR)

        if (rotSensor == null) {
            events.endOfStream()
            return
        }

        val quatOut = FloatArray(4)
        val payload = DoubleArray(7)

        val listener = object : SensorEventListener {
            override fun onSensorChanged(event: SensorEvent) {
                if (event.sensor.type != Sensor.TYPE_ROTATION_VECTOR &&
                    event.sensor.type != Sensor.TYPE_GEOMAGNETIC_ROTATION_VECTOR
                ) {
                    return
                }
                // getQuaternionFromVector returns [w, x, y, z]; pack as [x, y, z, w]
                SensorManager.getQuaternionFromVector(quatOut, event.values)
                payload[0] = quatOut[1].toDouble() // qx
                payload[1] = quatOut[2].toDouble() // qy
                payload[2] = quatOut[3].toDouble() // qz
                payload[3] = quatOut[0].toDouble() // qw
                payload[4] = min(event.accuracy, lastMagAccuracy).toDouble()
                payload[5] = getDisplayRotationDegrees()
                payload[6] = 0.0 // Magnetic North reference (needs WMM declination in Dart)
                events.success(payload.copyOf())
            }

            override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {
                // Handled via event.accuracy and magnetometer listener
            }
        }
        orientationListener = listener

        // Register at SENSOR_DELAY_GAME (~50-100 Hz) for smooth low-latency AR tracking
        sm.registerListener(listener, rotSensor, SensorManager.SENSOR_DELAY_GAME)

        // Track raw magnetometer accuracy for reliable Figure-8 calibration warnings
        val magSensor = sm.getDefaultSensor(Sensor.TYPE_MAGNETIC_FIELD)
        if (magSensor != null) {
            val magListener = object : SensorEventListener {
                override fun onSensorChanged(event: SensorEvent) {
                    lastMagAccuracy = event.accuracy
                }

                override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {
                    lastMagAccuracy = accuracy
                }
            }
            magneticAccuracyListener = magListener
            sm.registerListener(magListener, magSensor, SensorManager.SENSOR_DELAY_NORMAL)
        }
    }

    private fun stopRotationVectorStream() {
        val sm = sensorManager ?: return
        orientationListener?.let { sm.unregisterListener(it) }
        magneticAccuracyListener?.let { sm.unregisterListener(it) }
        orientationListener = null
        magneticAccuracyListener = null
    }

    private fun getBackCameraIntrinsics(requestedCameraId: String?): Map<String, Any>? {
        return try {
            val cameraManager = getSystemService(Context.CAMERA_SERVICE) as? CameraManager
                ?: return null
            var chosenId: String? = null
            if (requestedCameraId != null && cameraManager.cameraIdList.contains(requestedCameraId)) {
                chosenId = requestedCameraId
            } else {
                for (id in cameraManager.cameraIdList) {
                    val chars = cameraManager.getCameraCharacteristics(id)
                    val facing = chars.get(CameraCharacteristics.LENS_FACING)
                    if (facing == CameraCharacteristics.LENS_FACING_BACK) {
                        chosenId = id
                        break
                    }
                }
            }
            val camId = chosenId ?: return null
            val chars = cameraManager.getCameraCharacteristics(camId)
            val focalLengths = chars.get(CameraCharacteristics.LENS_INFO_AVAILABLE_FOCAL_LENGTHS)
            val sensorSize = chars.get(CameraCharacteristics.SENSOR_INFO_PHYSICAL_SIZE)
            if (focalLengths == null || focalLengths.isEmpty() || sensorSize == null) {
                return null
            }

            val fl = focalLengths[0].toDouble()
            val sw = sensorSize.width.toDouble()
            val sh = sensorSize.height.toDouble()
            if (fl <= 0.0 || sw <= 0.0 || sh <= 0.0) return null

            val longEdge = max(sw, sh)
            val shortEdge = min(sw, sh)
            val fovLongDeg = 2.0 * atan(longEdge / (2.0 * fl)) * 180.0 / Math.PI
            val fovShortDeg = 2.0 * atan(shortEdge / (2.0 * fl)) * 180.0 / Math.PI

            mapOf(
                "cameraId" to camId,
                "focalLengthMm" to fl,
                "sensorWidthMm" to sw,
                "sensorHeightMm" to sh,
                "fovLongDeg" to fovLongDeg,
                "fovShortDeg" to fovShortDeg
            )
        } catch (_: Exception) {
            null
        }
    }

    override fun onDestroy() {
        stopRotationVectorStream()
        super.onDestroy()
    }
}
