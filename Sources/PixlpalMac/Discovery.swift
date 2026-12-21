// Pixlpals on the home network: Bonjour "_pixlpal-np._tcp", advertised while Now Playing is open on them.
import Foundation
import Network

struct FoundPixlpal: Equatable {
    let id: String              // the device ID (TXT "id"): stable, the key's name in the keychain
    let name: String            // TXT "name"
    var base: URL?              // http://<address>:<port>, once resolved
}

final class Discovery {
    var onChange: (([FoundPixlpal]) -> Void)?
    private var browser: NWBrowser?
    private var found: [String: FoundPixlpal] = [:]
    private var resolving: [String: NWConnection] = [:]
    private let queue = DispatchQueue(label: "pixlpal.discovery")

    func start() {
        let params = NWParameters()
        params.includePeerToPeer = false
        let b = NWBrowser(for: .bonjourWithTXTRecord(type: "_pixlpal-np._tcp", domain: nil), using: params)
        b.browseResultsChangedHandler = { [weak self] results, _ in self?.update(results) }
        b.stateUpdateHandler = { [weak self] state in
            if case .failed = state { self?.queue.asyncAfter(deadline: .now() + 5) { self?.restart() } }
        }
        browser = b
        b.start(queue: queue)
    }

    private func restart() {
        browser?.cancel()
        start()
    }

    private func update(_ results: Set<NWBrowser.Result>) {
        var seen: [String: FoundPixlpal] = [:]
        for r in results {
            guard case let .bonjour(txt) = r.metadata, let id = txt["id"], !id.isEmpty else { continue }
            let name = txt["name"] ?? "Pixlpal"
            var p = found[id] ?? FoundPixlpal(id: id, name: name, base: nil)
            if p.name != name { p = FoundPixlpal(id: id, name: name, base: p.base) }
            seen[id] = p
            if p.base == nil { resolve(id, r.endpoint) }
        }
        found = seen
        publish()
    }

    // The service's address: connect once and read the far end.
    private func resolve(_ id: String, _ endpoint: NWEndpoint) {
        guard resolving[id] == nil else { return }
        let params = NWParameters.tcp
        if let ip = params.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options { ip.version = .v4 }
        let c = NWConnection(to: endpoint, using: params)
        resolving[id] = c
        c.stateUpdateHandler = { [weak self] state in
            guard let self = self else { return }
            switch state {
            case .ready:
                if case let .hostPort(host, port)? = c.currentPath?.remoteEndpoint {
                    var h = "\(host)"
                    if let pct = h.firstIndex(of: "%") { h = String(h[..<pct]) }        // drop an interface suffix
                    if h.contains(":") { h = "[\(h)]" }
                    if var p = self.found[id] { p.base = URL(string: "http://\(h):\(port.rawValue)"); self.found[id] = p }
                }
                c.cancel()
                self.resolving[id] = nil
                self.publish()
            case .failed, .cancelled:
                self.resolving[id] = nil
            default: break
            }
        }
        c.start(queue: queue)
    }

    /// Forget an address that stopped answering (the Pixlpal may have a new one): resolved again on the next look.
    func addressFailed(_ id: String) {
        queue.async {
            guard var p = self.found[id] else { return }
            p.base = nil
            self.found[id] = p
            self.restart()
        }
    }

    private func publish() {
        let list = Array(found.values).sorted { $0.name < $1.name }
        DispatchQueue.main.async { self.onChange?(list) }
    }
}
