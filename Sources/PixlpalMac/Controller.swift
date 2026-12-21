// Ties it together: the Pixlpals found, the paired ones and their keys, and the report every half second.
import AppKit
import ServiceManagement

struct PairedPixlpal: Codable, Equatable {
    let id: String
    var name: String
}

@MainActor
final class Controller: ObservableObject {
    @Published private(set) var found: [FoundPixlpal] = []
    @Published private(set) var paired: [PairedPixlpal] = []
    @Published private(set) var status: [String: String] = [:]      // per paired Pixlpal
    @Published private(set) var nowPlaying = "Nothing playing"
    @Published private(set) var automationBlocked = false
    @Published var openAtLogin = SMAppService.mainApp.status == .enabled {
        didSet { setOpenAtLogin(openAtLogin) }
    }

    private let discovery = Discovery()
    private let players = Players()
    private let link = PixlpalLink()
    private var timer: Timer?
    private var inFlight = Set<String>()
    private var lastTrack: Track?

    private static let pairedKey = "paired"
    private static let interval = 0.5

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.pairedKey),
           let list = try? JSONDecoder().decode([PairedPixlpal].self, from: data) { paired = list }
        discovery.onChange = { [weak self] list in self?.found = list; self?.refreshStatus() }
        discovery.start()
        timer = Timer.scheduledTimer(withTimeInterval: Self.interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        refreshStatus()
    }

    private func savePaired() {
        if let data = try? JSONEncoder().encode(paired) { UserDefaults.standard.set(data, forKey: Self.pairedKey) }
    }

    private func reachable() -> [(PairedPixlpal, URL, String)] {
        paired.compactMap { p in
            guard let f = found.first(where: { $0.id == p.id }), let base = f.base, let token = Keychain.token(for: p.id) else { return nil }
            return (p, base, token)
        }
    }

    private func refreshStatus() {
        for p in paired where status[p.id] == nil || status[p.id] != "Key forgotten on Pixlpal: pair again" {
            if Keychain.token(for: p.id) == nil { status[p.id] = "No key: pair again" }
            else if found.first(where: { $0.id == p.id })?.base != nil { if status[p.id] != "Connected" { status[p.id] = "Found" } }
            else { status[p.id] = "Open Now Playing on it" }
        }
    }

    // Every half second: read the players (only when a paired Pixlpal is listening) and report to each.
    private func tick() {
        let targets = reachable()
        guard !targets.isEmpty else { return }
        let track = players.current()
        let volume = players.volume()
        automationBlocked = players.lastError == -1743
        lastTrack = track
        nowPlaying = track.map { "\($0.playing ? "▶︎" : "❚❚") \($0.title) – \($0.artist)" } ?? "Nothing playing"
        for (p, base, token) in targets where !inFlight.contains(p.id) {
            inFlight.insert(p.id)
            link.report(base, token: token, track: track, volume: volume) { [weak self] result in
                guard let self = self else { return }
                self.inFlight.remove(p.id)
                switch result {
                case .success(let commands):
                    self.status[p.id] = "Connected"
                    for c in commands { self.players.perform(c, on: self.lastTrack?.player) }
                case .failure(.notPaired):
                    self.status[p.id] = "Key forgotten on Pixlpal: pair again"
                    Keychain.delete(p.id)
                case .failure:
                    self.status[p.id] = "Not answering"
                    self.discovery.addressFailed(p.id)
                }
            }
        }
    }

    // Pairing ------------------------------------------------------------------------------------------------------
    func pair(_ f: FoundPixlpal) {
        guard let base = f.base else { alert("\(f.name) isn't reachable yet", "Try again in a few seconds."); return }
        let macName = Host.current().localizedName ?? "Mac"
        link.pair(base, macName: String(macName.prefix(31))) { [weak self] r in
            switch r {
            case .success(let pairing): self?.askCode(f, base, pairing)
            case .failure(.busy): self?.alert("Another Mac is pairing", "Try again in two minutes, or hold the knob on \(f.name) to cancel it.")
            case .failure: self?.alert("Couldn't reach \(f.name)", "Make sure Now Playing is open on it.")
            }
        }
    }

    private func askCode(_ f: FoundPixlpal, _ base: URL, _ pairing: String, retry: Bool = false) {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = retry ? "Wrong code: try again" : "Pair with \(f.name)"
        a.informativeText = "Type the 6-digit code shown on \(f.name)."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 200, height: 24))
        field.placeholderString = "123456"
        a.accessoryView = field
        a.addButton(withTitle: "Pair")
        a.addButton(withTitle: "Cancel")
        a.window.initialFirstResponder = field
        guard a.runModal() == .alertFirstButtonReturn else { return }
        let code = field.stringValue.filter(\.isNumber)
        link.confirm(base, pairing: pairing, code: code) { [weak self] r in
            guard let self = self else { return }
            switch r {
            case .success(let token):
                Keychain.save(token, for: f.id)
                self.paired.removeAll { $0.id == f.id }
                self.paired.append(PairedPixlpal(id: f.id, name: f.name))
                self.savePaired()
                self.status[f.id] = "Found"
                self.refreshStatus()
            case .failure(.wrongCode): self.askCode(f, base, pairing, retry: true)
            case .failure(.gone): self.alert("Pairing ended", "Three wrong codes, or two minutes passed. Choose Pair again.")
            case .failure: self.alert("Couldn't reach \(f.name)", "Make sure Now Playing is open on it, then pair again.")
            }
        }
    }

    func forget(_ p: PairedPixlpal) {
        Keychain.delete(p.id)
        paired.removeAll { $0.id == p.id }
        status[p.id] = nil
        savePaired()
    }

    func isPaired(_ f: FoundPixlpal) -> Bool {
        paired.contains { $0.id == f.id } && Keychain.token(for: f.id) != nil
    }

    func openAutomationSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!)
    }

    private func setOpenAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            alert("Couldn't change Open at Login", error.localizedDescription)
        }
    }

    private func alert(_ title: String, _ text: String) {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        a.runModal()
    }
}
