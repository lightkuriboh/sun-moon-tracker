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
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.view.Surface
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicReference
import kotlin.math.abs
import kotlin.math.atan
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

class MainActivity : FlutterActivity() {
    companion object {
        private const val ORIENTATION_CHANNEL = "com.landscape.helper/orientation"
        private const val CAMERA_INFO_CHANNEL = "com.landscape.helper/camera_info"
        // Earth geomagnetic field strength is 22-68 uT worldwide; outside bounds indicates
        // magnetic case, tripod ballhead, or OIS interference.
        private const val MAG_UNRELIABLE_MIN_UT = 16.0
        private const val MAG_UNRELIABLE_MAX_UT = 85.0
        private const val MAG_LOW_MIN_UT = 20.0
        private const val MAG_LOW_MAX_UT = 72.0
    }

    private var sensorManager: SensorManager? = null
    private var sensorThread: HandlerThread? = null
    private var orientationListener: SensorEventListener? = null
    private var magneticAccuracyListener: SensorEventListener? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private val pendingPayload = AtomicReference<DoubleArray?>(null)
    private val dispatchScheduled = AtomicBoolean(false)
    @Volatile
    private var lastMagAccuracy: Int = SensorManager.SENSOR_STATUS_ACCURACY_HIGH
    @Volatile
    private var magneticAnomalyCap: Int = SensorManager.SENSOR_STATUS_ACCURACY_HIGH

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

        val thread = HandlerThread("StellarVistaSensorThread").apply { start() }
        sensorThread = thread
        val sensorHandler = Handler(thread.looper)

        val quatOut = FloatArray(4)

        val listener = object : SensorEventListener {
            override fun onSensorChanged(event: SensorEvent) {
                if (event.sensor.type != Sensor.TYPE_ROTATION_VECTOR &&
                    event.sensor.type != Sensor.TYPE_GEOMAGNETIC_ROTATION_VECTOR
                ) {
                    return
                }
                // getQuaternionFromVector returns [w, x, y, z]; pack as [x, y, z, w]
                SensorManager.getQuaternionFromVector(quatOut, event.values)
                val effectiveAcc = min(event.accuracy, min(lastMagAccuracy, magneticAnomalyCap))
                val sample = doubleArrayOf(
                    quatOut[1].toDouble(), // qx
                    quatOut[2].toDouble(), // qy
                    quatOut[3].toDouble(), // qz
                    quatOut[0].toDouble(), // qw
                    effectiveAcc.toDouble(),
                    getDisplayRotationDegrees(),
                    0.0 // Magnetic North reference (needs WMM declination in Dart)
                )
                // Coalesce high-rate background samples so Flutter always gets the freshest pose
                pendingPayload.set(sample)
                if (dispatchScheduled.compareAndSet(false, true)) {
                    mainHandler.post {
                        dispatchScheduled.set(false)
                        val latest = pendingPayload.getAndSet(null)
                        if (latest != null && orientationListener != null) {
                            events.success(latest)
                        }
                    }
                }
            }

            override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {
                // Handled via event.accuracy and magnetometer listener
            }
        }
        orientationListener = listener

        // Register at SENSOR_DELAY_GAME (~50-100 Hz) on dedicated background HandlerThread
        sm.registerListener(listener, rotSensor, SensorManager.SENSOR_DELAY_GAME, sensorHandler)

        // Track magnetometer HAL accuracy + geomagnetic field strength anomaly detection
        val magSensor = sm.getDefaultSensor(Sensor.TYPE_MAGNETIC_FIELD)
        if (magSensor != null) {
            val magListener = object : SensorEventListener {
                override fun onSensorChanged(event: SensorEvent) {
                    lastMagAccuracy = event.accuracy
                    if (event.values.size >= 3) {
                        val bx = event.values[0].toDouble()
                        val by = event.values[1].toDouble()
                        val bz = event.values[2].toDouble()
                        val normUt = sqrt(bx * bx + by * by + bz * bz)
                        magneticAnomalyCap = when {
                            normUt < MAG_UNRELIABLE_MIN_UT || normUt > MAG_UNRELIABLE_MAX_UT ->
                                SensorManager.SENSOR_STATUS_UNRELIABLE
                            normUt < MAG_LOW_MIN_UT || normUt > MAG_LOW_MAX_UT ->
                                SensorManager.SENSOR_STATUS_ACCURACY_LOW
                            else -> SensorManager.SENSOR_STATUS_ACCURACY_HIGH
                        }
                    }
                }

                override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {
                    lastMagAccuracy = accuracy
                }
            }
            magneticAccuracyListener = magListener
            sm.registerListener(magListener, magSensor, SensorManager.SENSOR_DELAY_NORMAL, sensorHandler)
        }
    }

    private fun stopRotationVectorStream() {
        pendingPayload.set(null)
        dispatchScheduled.set(false)
        val sm = sensorManager
        if (sm != null) {
            orientationListener?.let { sm.unregisterListener(it) }
            magneticAccuracyListener?.let { sm.unregisterListener(it) }
        }
        orientationListener = null
        magneticAccuracyListener = null
        sensorThread?.quitSafely()
        sensorThread = null
        magneticAnomalyCap = SensorManager.SENSOR_STATUS_ACCURACY_HIGH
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

            val sw = sensorSize.width.toDouble()
            val sh = sensorSize.height.toDouble()
            if (sw <= 0.0 || sh <= 0.0) return null

            val longEdge = max(sw, sh)
            val shortEdge = min(sw, sh)

            // On multi-focal logical cameras, prefer the standard 1x lens closest to ~63 deg FOV
            var fl = focalLengths[0].toDouble()
            if (focalLengths.size > 1) {
                var bestDiff = Double.MAX_VALUE
                for (candidate in focalLengths) {
                    val cFl = candidate.toDouble()
                    if (cFl <= 0.0) continue
                    val cFov = 2.0 * atan(longEdge / (2.0 * cFl)) * 180.0 / Math.PI
                    val diff = abs(cFov - 63.0)
                    if (diff < bestDiff) {
                        bestDiff = diff
                        fl = cFl
                    }
                }
            }
            if (fl <= 0.0) return null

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
