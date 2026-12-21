// Pixlpal for Mac: shows on a Pixlpal's Now Playing app what this Mac plays in Music or Spotify, and lets the
// Pixlpal's knob play, pause, skip and set the volume. A menu bar app (no Dock icon).
import SwiftUI

@main
struct PixlpalMacApp: App {
    @StateObject private var controller = Controller()

    var body: some Scene {
        MenuBarExtra("Pixlpal", systemImage: "play.rectangle") {
            MenuView(c: controller)
        }
    }
}

struct MenuView: View {
    @ObservedObject var c: Controller

    var body: some View {
        Text(c.nowPlaying)
        if c.automationBlocked {
            Button("Allow Pixlpal to control Music or Spotify…") { c.openAutomationSettings() }
        }
        Divider()
        if c.paired.isEmpty {
            Text("No Pixlpal paired")
        }
        ForEach(c.paired, id: \.id) { p in
            Menu("\(p.name): \(c.status[p.id] ?? "")") {
                Button("Forget \(p.name)") { c.forget(p) }
            }
        }
        let unpaired = c.found.filter { !c.isPaired($0) }
        if !unpaired.isEmpty {
            Divider()
            ForEach(unpaired, id: \.id) { f in
                Button("Pair with \(f.name)…") { c.pair(f) }
            }
        } else if c.paired.isEmpty {
            Text("Open Now Playing on your Pixlpal to pair")
        }
        Divider()
        Toggle("Open at Login", isOn: $c.openAtLogin)
        Button("Quit Pixlpal") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }
}
