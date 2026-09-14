import Flutter
import AVFAudio
import MediaPlayer
import Network
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var nowPlayingChannel: FlutterMethodChannel?
  private var storageChannel: FlutterMethodChannel?
  private let networkMonitor = NWPathMonitor()
  private let networkMonitorQueue = DispatchQueue(label: "com.seerahpod.app.network-monitor")

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    networkMonitor.start(queue: networkMonitorQueue)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SeerahNowPlayingBridge") else {
      return
    }
    let channel = FlutterMethodChannel(
      name: "com.seerahpod.app/now_playing",
      binaryMessenger: registrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "update":
        guard let values = call.arguments as? [String: Any] else {
          result(FlutterError(code: "bad_arguments", message: "Missing Now Playing values", details: nil))
          return
        }
        do {
          let session = AVAudioSession.sharedInstance()
          try session.setCategory(.playback, mode: .spokenAudio)
          try session.setActive(true)
          UIApplication.shared.beginReceivingRemoteControlEvents()

          let playing = values["playing"] as? Bool ?? false
          let position = values["position"] as? Double ?? 0
          let duration = values["duration"] as? Double ?? 0
          var info: [String: Any] = [
            MPMediaItemPropertyTitle: values["title"] as? String ?? "Seerah Pod",
            MPMediaItemPropertyArtist: values["artist"] as? String ?? "Seerah Pod",
            MPMediaItemPropertyAlbumTitle: "Seerah Pod",
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
            MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
          ]
          if duration > 0 {
            info[MPMediaItemPropertyPlaybackDuration] = duration
          }
          MPNowPlayingInfoCenter.default().nowPlayingInfo = info
          result(nil)
        } catch {
          result(FlutterError(code: "audio_session", message: error.localizedDescription, details: nil))
        }
      case "clear":
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    nowPlayingChannel = channel

    guard let storageRegistrar = engineBridge.pluginRegistry.registrar(forPlugin: "SeerahOfflineStorageBridge") else {
      return
    }
    let offlineChannel = FlutterMethodChannel(
      name: "com.seerahpod.app/storage_stats",
      binaryMessenger: storageRegistrar.messenger()
    )
    offlineChannel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return }
      switch call.method {
      case "getNetworkType":
        let path = self.networkMonitor.currentPath
        if path.status != .satisfied {
          result("none")
        } else if path.usesInterfaceType(.wifi) || path.usesInterfaceType(.wiredEthernet) {
          result("wifi")
        } else if path.usesInterfaceType(.cellular) {
          result("cellular")
        } else {
          result("unknown")
        }
      case "getStorageStats":
        do {
          let values = try FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory())
          result([
            "freeBytes": (values[.systemFreeSize] as? NSNumber)?.int64Value ?? 0,
            "totalBytes": (values[.systemSize] as? NSNumber)?.int64Value ?? 0,
          ])
        } catch {
          result(FlutterError(code: "storage_stats", message: error.localizedDescription, details: nil))
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    storageChannel = offlineChannel
  }
}
