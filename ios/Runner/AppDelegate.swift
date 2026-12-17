import Flutter
import UIKit
import Darwin

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let castDiscovery = NativeCastDiscovery()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "NativeCastDiscovery") {
      let channel = FlutterMethodChannel(name: "marea/cast_discovery", binaryMessenger: registrar.messenger())
      channel.setMethodCallHandler { [weak self] call, result in
        guard let discovery = self?.castDiscovery else {
          result(FlutterError(code: "UNAVAILABLE", message: "Discovery unavailable", details: nil))
          return
        }
        switch call.method {
        case "start": discovery.start(result)
        case "snapshot": discovery.snapshot(result)
        case "stop": discovery.stop(); result(nil)
        default: result(FlutterMethodNotImplemented)
        }
      }
    }
  }
}


// Use the system Bonjour API rather than raw multicast sockets on iOS.
private final class NativeCastDiscovery: NSObject, NetServiceBrowserDelegate, NetServiceDelegate {
  private var browsers: [NetServiceBrowser] = []
  private var services: [String: NetService] = [:]
  private var devices: [String: [String: Any]] = [:]
  private var errors: [String] = []

  func start(_ result: FlutterResult) {
    stop()
    errors.removeAll()
    for type in ["_googlecast._tcp.", "_airplay._tcp."] {
      let browser = NetServiceBrowser()
      browser.delegate = self
      browsers.append(browser)
      browser.searchForServices(ofType: type, inDomain: "local.")
    }
    result(nil)
  }

  func snapshot(_ result: FlutterResult) {
    result(["devices": Array(devices.values), "errors": errors])
  }

  func stop() {
    for browser in browsers { browser.delegate = nil; browser.stop() }
    for service in services.values { service.delegate = nil; service.stop() }
    browsers.removeAll()
    services.removeAll()
    devices.removeAll()
  }

  private func key(_ service: NetService) -> String {
    return service.type + "|" + service.name + "|" + service.domain
  }

  func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
    guard browsers.contains(where: { $0 === browser }) else { return }
    let id = key(service)
    guard services[id] == nil else { return }
    services[id] = service
    service.delegate = self
    service.resolve(withTimeout: 8)
  }

  func netServiceBrowser(_ browser: NetServiceBrowser, didRemove service: NetService, moreComing: Bool) {
    let id = key(service)
    services[id]?.delegate = nil
    services[id]?.stop()
    services.removeValue(forKey: id)
    devices.removeValue(forKey: id)
  }

  func netServiceBrowser(_ browser: NetServiceBrowser, didNotSearch errorDict: [String: NSNumber]) {
    errors.append("Bonjour search: " + String(describing: errorDict))
  }

  func netService(_ sender: NetService, didNotResolve errorDict: [String: NSNumber]) {
    errors.append("Bonjour resolve: " + String(describing: errorDict))
  }

  func netServiceDidResolveAddress(_ sender: NetService) {
    let id = key(sender)
    guard services[id] === sender, sender.port > 0 else { return }
    var ipv4: String?
    var ipv6: String?
    for data in sender.addresses ?? [] {
      data.withUnsafeBytes { bytes in
        guard let base = bytes.baseAddress, bytes.count >= MemoryLayout<sockaddr>.size else { return }
        let addr = base.assumingMemoryBound(to: sockaddr.self)
        var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        if getnameinfo(addr, socklen_t(data.count), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
          let value = String(cString: host)
          if addr.pointee.sa_family == sa_family_t(AF_INET) { ipv4 = value }
          if addr.pointee.sa_family == sa_family_t(AF_INET6), !value.contains("%") { ipv6 = value }
        }
      }
    }
    guard let address = ipv4 ?? ipv6 else { return }
    let txt = sender.txtRecordData().map { NetService.dictionary(fromTXTRecord: $0) } ?? [:]
    var metadata: [String: String] = [:]
    for (name, value) in txt { metadata[name] = String(data: value, encoding: .utf8) }
    let protocolName = sender.type.contains("googlecast") ? "chromecast" : "airplay"
    devices[id] = ["id": id, "name": metadata["fn"] ?? sender.name,
                   "protocol": protocolName, "address": address,
                   "port": sender.port, "metadata": metadata]
  }
}
