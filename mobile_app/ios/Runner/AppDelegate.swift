import AVFoundation
import CoreMotion
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let motionManager = CMMotionManager()
  private var orientationSink: FlutterEventSink?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "StellarVistaNativeSensors")
    if let messenger = registrar?.messenger() {
      let orientationChannel = FlutterEventChannel(
        name: "com.landscape.helper/orientation",
        binaryMessenger: messenger
      )
      orientationChannel.setStreamHandler(self)

      let cameraChannel = FlutterMethodChannel(
        name: "com.landscape.helper/camera_info",
        binaryMessenger: messenger
      )
      cameraChannel.setMethodCallHandler { call, result in
        if call.method == "getBackCameraIntrinsics" {
          result(Self.getBackCameraIntrinsics())
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
    }
  }

  private static func getBackCameraIntrinsics() -> [String: Any]? {
    guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
      return nil
    }
    let fovLong = Double(device.activeFormat.videoFieldOfView)
    guard fovLong > 10.0 && fovLong < 160.0 else { return nil }
    return [
      "cameraId": device.uniqueID,
      "fovLongDeg": fovLong
    ]
  }
}

extension AppDelegate: FlutterStreamHandler {
  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    orientationSink = events
    guard motionManager.isDeviceMotionAvailable else {
      events(FlutterEndOfEventStream)
      return nil
    }

    let available = CMMotionManager.availableAttitudeReferenceFrames()
    let useTrueNorth = available.contains(.xTrueNorthZVertical)
    let frame: CMAttitudeReferenceFrame = useTrueNorth
      ? .xTrueNorthZVertical
      : (available.contains(.xMagneticNorthZVertical) ? .xMagneticNorthZVertical : .xArbitraryZVertical)

    motionManager.deviceMotionUpdateInterval = 1.0 / 60.0
    motionManager.startDeviceMotionUpdates(using: frame, to: .main) { [weak self] motion, _ in
      guard let self = self, let motion = motion, let sink = self.orientationSink else { return }

      // Convert CoreMotion attitude.rotationMatrix (ref NWU -> device) to
      // unit quaternion q_enu<-dev mapping device frame to Earth ENU (+X East, +Y North, +Z Up).
      let r = motion.attitude.rotationMatrix
      // Device axes in ENU = (-Y_nwu, +X_nwu, +Z_nwu)
      // Columns of M_dev_to_enu are Right (row 0 of r), Up (row 1 of r), ScreenNormal (row 2 of r)
      let m00 = -r.m12, m01 = -r.m22, m02 = -r.m32
      let m10 =  r.m11, m11 =  r.m21, m12 =  r.m31
      let m20 =  r.m13, m21 =  r.m23, m22 =  r.m33

      // Convert 3x3 orthogonal matrix M_dev_to_enu to quaternion [x, y, z, w]
      let trace = m00 + m11 + m22
      var qx = 0.0, qy = 0.0, qz = 0.0, qw = 1.0
      if trace > 0.0 {
        let s = sqrt(trace + 1.0) * 2.0
        qw = 0.25 * s
        qx = (m21 - m12) / s
        qy = (m02 - m20) / s
        qz = (m10 - m01) / s
      } else if m00 > m11 && m00 > m22 {
        let s = sqrt(1.0 + m00 - m11 - m22) * 2.0
        qw = (m21 - m12) / s
        qx = 0.25 * s
        qy = (m01 + m10) / s
        qz = (m02 + m20) / s
      } else if m11 > m22 {
        let s = sqrt(1.0 + m11 - m00 - m22) * 2.0
        qw = (m02 - m20) / s
        qx = (m01 + m10) / s
        qy = 0.25 * s
        qz = (m12 + m21) / s
      } else {
        let s = sqrt(1.0 + m22 - m00 - m11) * 2.0
        qw = (m10 - m01) / s
        qx = (m02 + m20) / s
        qy = (m12 + m21) / s
        qz = 0.25 * s
      }

      let accRaw: Double
      switch motion.magneticField.accuracy {
      case .high: accRaw = 3.0
      case .medium: accRaw = 2.0
      case .low: accRaw = 1.0
      default: accRaw = 0.0
      }

      let isTrueFlag = useTrueNorth ? 1.0 : 0.0
      sink([qx, qy, qz, qw, accRaw, 0.0, isTrueFlag])
    }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    orientationSink = nil
    motionManager.stopDeviceMotionUpdates()
    return nil
  }
}
