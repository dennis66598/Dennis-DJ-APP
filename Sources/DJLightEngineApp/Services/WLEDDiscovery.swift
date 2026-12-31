import Foundation
import Network

/// 通过 Bonjour（`_wled._tcp`）发现局域网里的 WLED 控制器，并把服务解析成 IP。
final class WLEDDiscovery {

    struct Device: Identifiable, Equatable {
        let id: String
        let name: String
        let host: String
        let port: Int
    }

    var onChange: (([Device]) -> Void)?

    private var browser: NWBrowser?
    private var connections: [ObjectIdentifier: NWConnection] = [:]
    private var devices: [String: Device] = [:]
    private var resolving: Set<String> = []

    func start() {
        guard browser == nil else { return }
        let params = NWParameters()
        params.includePeerToPeer = false
        let b = NWBrowser(for: .bonjour(type: "_wled._tcp", domain: "local."), using: params)
        b.browseResultsChangedHandler = { [weak self] results, _ in
            guard let self else { return }
            for result in results {
                if case let .service(name, _, _, _) = result.endpoint {
                    self.resolve(name: name, endpoint: result.endpoint)
                }
            }
        }
        b.stateUpdateHandler = { state in
            if case .failed(let error) = state {
                NSLog("WLEDDiscovery browse failed: \(error)")
            }
        }
        b.start(queue: .main)
        browser = b
    }

    func stop() {
        browser?.cancel()
        browser = nil
        for conn in connections.values { conn.cancel() }
        connections.removeAll()
        resolving.removeAll()
    }

    private func resolve(name: String, endpoint: NWEndpoint) {
        if devices[name] != nil || resolving.contains(name) { return }
        resolving.insert(name)
        let conn = NWConnection(to: endpoint, using: .tcp)
        connections[ObjectIdentifier(conn)] = conn
        conn.stateUpdateHandler = { [weak self, weak conn] state in
            guard let self, let conn else { return }
            switch state {
            case .ready:
                if let remote = conn.currentPath?.remoteEndpoint,
                   case let .hostPort(host, port) = remote {
                    let hostString: String
                    switch host {
                    case .ipv4(let addr): hostString = "\(addr)"
                    case .ipv6(let addr): hostString = "\(addr)"
                    case .name(let n, _): hostString = n
                    @unknown default: hostString = "\(host)"
                    }
                    let device = Device(id: name, name: name, host: hostString, port: Int(port.rawValue))
                    self.devices[name] = device
                    self.onChange?(Array(self.devices.values).sorted { $0.name < $1.name })
                }
                conn.cancel()
                self.connections[ObjectIdentifier(conn)] = nil
                self.resolving.remove(name)
            case .failed, .cancelled:
                self.connections[ObjectIdentifier(conn)] = nil
                self.resolving.remove(name)
            default:
                break
            }
        }
        conn.start(queue: .main)
    }
}