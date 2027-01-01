import AppKit
import SwiftUI

@main
enum Main {
    static func main() {
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--icon"), i + 1 < args.count { exit(AppIcon.write(to: args[i + 1]) ? 0 : 1) }
        if let i = args.firstIndex(of: "--selftest") {
            exit(SelfTest.run(folder: i + 1 < args.count ? args[i + 1] : NSTemporaryDirectory()) ? 0 : 1)
        }
        if let i = args.firstIndex(of: "--streamtest"), i + 2 < args.count { exit(SelfTest.stream(to: args[i + 1], key: args[i + 2], height: i + 3 < args.count ? Int(args[i + 3]) ?? 720 : 720) ? 0 : 1) }
        FlimmerApp.main()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    static var onQuit: () -> Void = {}
    static var isOnAir: () -> Bool = { false }
    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.appearance = NSAppearance(named: .darkAqua)
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { !Self.isOnAir() }
    func applicationShouldTerminate(_ s: NSApplication) -> NSApplication.TerminateReply {
        guard Self.isOnAir() else { return .terminateNow }
        let a = NSAlert()
        a.messageText = "Die Ausgabe läuft noch"
        a.informativeText = "Beim Beenden wird der Ausgabe-Bildschirm sofort schwarz bzw. zeigt den Schreibtisch, und ein laufender Stream endet."
        a.addButton(withTitle: "Weiterlaufen lassen")
        a.addButton(withTitle: "Beenden")
        return a.runModal() == .alertSecondButtonReturn ? .terminateNow : .terminateCancel
    }
    func applicationWillTerminate(_ n: Notification) { Self.onQuit() }
}

struct FlimmerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var app: AppState

    init() {
        do {
            let state = try AppState(demo: CommandLine.arguments.contains("--demo"))
            _app = StateObject(wrappedValue: state)
            AppDelegate.isOnAir = { MainActor.assumeIsolated { state.output.active != nil || state.streaming } }
            if CommandLine.arguments.contains("--wall") { state.screen = .wall }
            if CommandLine.arguments.contains("--light") { state.screen = .light }
            if CommandLine.arguments.contains("--senden") { state.screen = .send }
            if CommandLine.arguments.contains("--testbild") { state.testPattern = true }
            if CommandLine.arguments.contains("--output") { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { state.output.toggle() } }
            AppDelegate.onQuit = { MainActor.assumeIsolated { state.writeAutosave(); state.output.close(); state.engine.outputs.stop(); state.engine.light.stop() } }
        } catch {
            let a = NSAlert()
            a.messageText = "Flimmer kann nicht starten"
            a.informativeText = error.localizedDescription
            a.runModal()
            exit(1)
        }
    }

    var body: some Scene {
        Window("Flimmer", id: "main") { RootView().environmentObject(app) }
            .windowStyle(.hiddenTitleBar)
            .defaultSize(width: 1440, height: 900)
            .commands {
                CommandGroup(replacing: .appSettings) { SettingsButton(app: app, title: "Einstellungen…").keyboardShortcut(",") }
                CommandGroup(before: .toolbar) { ScreenMenu(app: app); Divider() }
                CommandGroup(replacing: .newItem) {
                    Button("Neues Projekt") { app.new() }.keyboardShortcut("n")
                    Button("Öffnen…") { app.openPanel() }.keyboardShortcut("o")
                    Divider()
                    Button("Medien hinzufügen…") { app.importFiles(app.pickFiles()) }.keyboardShortcut("i")
                }
                CommandGroup(replacing: .saveItem) {
                    Button("Sichern") { app.save() }.keyboardShortcut("s")
                    Button("Sichern unter…") { app.save(as: true) }.keyboardShortcut("s", modifiers: [.command, .shift])
                }
                CommandMenu("Live") {
                    Button("Vorschau live schalten") { app.launchSelection() }.keyboardShortcut(.return)
                    Button(app.blackout ? "Blackout aufheben" : "Blackout") { app.blackout.toggle() }.keyboardShortcut("b")
                    Button(app.lightsOff ? "Licht wieder an" : "Licht aus") { app.lightsOff.toggle() }.keyboardShortcut("b", modifiers: [.command, .shift])
                    Button("Takt tippen") { app.tap() }.keyboardShortcut("t")
                    Button("Ausgabe ein/aus") { app.output.toggle() }.keyboardShortcut("f", modifiers: [.command, .shift])
                    Divider()
                    ForEach(0..<Layer.columns, id: \.self) { c in
                        Button("Spalte \(c + 1) starten") { app.launchColumn(c) }.keyboardShortcut(KeyEquivalent(Character("\(c + 1)")))
                    }
                }
                CommandMenu("Clip") { ClipMenu(app: app) }
                CommandMenu("Ausgabe") { OutputMenu(app: app, output: app.output) }
                CommandMenu("Licht") { LightMenu(app: app) }
                CommandMenu("Senden") { SendMenu(app: app) }
            }
        Window("Einstellungen", id: SettingsView.window) { SettingsView().environmentObject(app) }
            .defaultSize(width: 720, height: 640)
            .windowResizability(.contentMinSize)
            .commandsRemoved()      // Der Aufruf steht schon im Menü „Flimmer“
    }
}

enum AppIcon {
    static func write(to path: String) -> Bool {
        guard let c = GPU.bitmap(1024, 1024) else { return false }
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(colorSpace: space, components: [r, g, b, a])! }
        let shape = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)
        c.addPath(shape); c.clip()
        let bg = CGGradient(colorsSpace: space, colors: [color(0.06, 0.08, 0.2), color(0.2, 0.06, 0.32)] as CFArray, locations: nil)!
        c.drawLinearGradient(bg, start: CGPoint(x: 100, y: 924), end: CGPoint(x: 924, y: 100), options: [])
        // Lichtkegel aus einem Punkt
        c.setBlendMode(.plusLighter)
        let from = CGPoint(x: 512, y: 250)
        for i in 0..<7 {
            let k = CGFloat(i) / 6, a = (0.16 + 0.68 * k) * .pi, w: CGFloat = 0.055
            c.saveGState()
            c.move(to: from)
            c.addLine(to: CGPoint(x: from.x + cos(a - w) * 900, y: from.y + sin(a - w) * 900))
            c.addLine(to: CGPoint(x: from.x + cos(a + w) * 900, y: from.y + sin(a + w) * 900))
            c.closePath(); c.clip()
            let tint = color(0.75 - 0.55 * k, 0.25 + 0.5 * k, 1)
            let g = CGGradient(colorsSpace: space, colors: [tint, tint.copy(alpha: 0)!] as CFArray, locations: nil)!
            c.drawRadialGradient(g, startCenter: from, startRadius: 0, endCenter: from, endRadius: 640, options: [])
            c.restoreGState()
        }
        let glow = CGGradient(colorsSpace: space, colors: [color(1, 1, 1), color(0.6, 0.6, 1, 0.5), color(0.4, 0.4, 1, 0)] as CFArray, locations: [0, 0.25, 1])!
        c.drawRadialGradient(glow, startCenter: from, startRadius: 0, endCenter: from, endRadius: 170, options: [])
        return c.makeImage().map { SelfTest.write($0, path) } ?? false
    }
}
