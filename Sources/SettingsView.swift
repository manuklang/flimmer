import SwiftUI

enum SettingsTab: String, CaseIterable, Identifiable {
    case mix = "mischen", output = "ausgabe", wall = "wand", light = "licht", send = "senden", keys = "tasten"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .mix: return "Mischen"
        case .output: return "Ausgabe"
        case .wall: return "LED-Wand"
        case .light: return "Licht"
        case .send: return "Senden"
        case .keys: return "Tasten"
        }
    }
    var symbol: String {
        switch self {
        case .mix: return "square.stack.3d.up"
        case .output: return "display"
        case .wall: return "square.grid.3x3"
        case .light: return "lightbulb"
        case .send: return "dot.radiowaves.left.and.right"
        case .keys: return "keyboard"
        }
    }
    /// Das Zahnrad öffnet die Seite zum Bereich, in dem man gerade ist
    init(_ s: AppState.Screen) {
        switch s {
        case .mix: self = .mix
        case .wall: self = .wall
        case .light: self = .light
        case .send: self = .send
        }
    }
}

/// Eigenes Fenster mit allen Einstellungen. Die Bausteine sind dieselben wie im Hauptfenster.
struct SettingsView: View {
    static let window = "settings"
    @EnvironmentObject var app: AppState

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(spacing: 3) {
                ForEach(SettingsTab.allCases) { t in
                    let on = app.settingsTab == t
                    Button { app.settingsTab = t } label: {
                        HStack(spacing: 9) {
                            Image(systemName: t.symbol).frame(width: 20).foregroundStyle(on ? Look.cyan : Look.dim)
                            Text(t.title)
                            Spacer(minLength: 0)
                        }
                        .font(.system(size: 13)).padding(.horizontal, 9).padding(.vertical, 7).contentShape(Rectangle())
                        .background(RoundedRectangle(cornerRadius: 7).fill(.white.opacity(on ? 0.14 : 0)))
                    }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                }
                Spacer(minLength: 0)
            }.padding(10).frame(width: 164).frame(maxHeight: .infinity).panel()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(app.settingsTab.title).font(.system(size: 18, weight: .bold))
                    if let m = app.message {
                        HStack(alignment: .top) {
                            Label(m, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.yellow).fixedSize(horizontal: false, vertical: true)
                            Spacer()
                            Button("OK") { app.message = nil }
                        }.padding(10).background(RoundedRectangle(cornerRadius: 8).fill(.yellow.opacity(0.1)))
                    }
                    page
                }
                .font(.system(size: 12)).padding(18).frame(maxWidth: 500, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .id(app.settingsTab)        // neue Seite beginnt oben
            .frame(maxWidth: .infinity, maxHeight: .infinity).panel()
        }
        .padding(12)
        .frame(minWidth: 620, minHeight: 460)
        .background { Backdrop() }
        .preferredColorScheme(.dark)
        .tint(Look.cyan)
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { NSApp.windows.first { $0.title == "Einstellungen" }?.makeFirstResponder(nil) } }
    }

    @ViewBuilder private var page: some View {
        switch app.settingsTab {
        case .mix: MixSettings()
        case .output: OutputPage(output: app.output)
        case .wall:
            WallSettings()
            Text(WallPlan.summary(app.project.wall)).foregroundStyle(Look.dim).fixedSize(horizontal: false, vertical: true)
        case .light: LightSettings()
        case .send: SendSettings()
        case .keys: KeyList()
        }
    }
}

private struct MixSettings: View {
    @EnvironmentObject var app: AppState
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Heading("Bedienung")
            Toggle("Direktstart: Ein Klick auf einen Clip schaltet ihn sofort live", isOn: $app.directStart)
            NumberRow(title: "Takt", value: $app.project.bpm, range: 20...400, unit: "BPM", digits: 1)
            SliderRow(title: "A/B-Regler", value: $app.project.crossfader)
            Divider().padding(.vertical, 6)
            Picker("Ebene", selection: $app.layerIndex) { ForEach(app.project.layers.indices, id: \.self) { Text(verbatim: "\($0 + 1)").tag($0) } }.pickerStyle(.segmented)
            LayerSettings(index: app.layerIndex)
            Divider().padding(.vertical, 6)
            SelectedClipSettings()
        }
    }
}

private struct OutputPage: View {
    @EnvironmentObject var app: AppState
    @ObservedObject var output: OutputController
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Heading("Bildschirm")
            ScreenPicker(output: output)
            Text("Auf dem Hauptbildschirm verdeckt die Ausgabe alles. Esc beendet sie.").font(.system(size: 11)).foregroundStyle(Look.dim)
            ResolutionPicker(app: app)
            Toggle("Blackout", isOn: $app.blackout)
            Divider().padding(.vertical, 6)
            // Nur die Ansicht vorbereiten: Das Hauptfenster soll während der Show nicht umspringen
            OutputSettings(selected: $app.slice, warping: $app.warping, showOutput: { app.wallTab = .output })
        }
    }
}

private struct LightSettings: View {
    @EnvironmentObject var app: AppState
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            DMXSettings()
            Divider().padding(.vertical, 6)
            Heading("Helligkeit")
            SliderRow(title: "Master", value: $app.project.lighting.master)
            Toggle("Licht aus", isOn: $app.lightsOff)
            Divider().padding(.vertical, 6)
            Heading("Geräte")
            let n = app.project.lighting.fixtures.count
            Text(n == 0 ? "Noch keine Geräte." : n == 1 ? "1 Gerät ist angelegt." : "\(n) Geräte sind angelegt.").foregroundStyle(Look.dim)
            Button("Geräte im Hauptfenster bearbeiten") { app.screen = .light; NSApp.windows.first { $0.title == "Flimmer" }?.makeKeyAndOrderFront(nil) }
            Divider().padding(.vertical, 6)
            ForEach(0..<Lighting.groupCount, id: \.self) { GroupCard(index: $0) }
        }
    }
}

private struct KeyList: View {
    private static let keys = [
        ("⌘,", "Einstellungen"), ("⌥⌘1 bis ⌥⌘4", "Bereich wechseln"), ("⌘↩", "Vorschau live schalten"), ("⌘1 bis ⌘8", "Ganze Spalte starten"),
        ("⌘B", "Blackout"), ("⇧⌘B", "Licht aus"), ("⌘T", "Takt tippen"), ("⇧⌘F", "Ausgabe ein oder aus"), ("Esc", "Ausgabe auf dem Hauptbildschirm beenden"),
        ("⌘N", "Neues Projekt"), ("⌘O", "Projekt öffnen"), ("⌘S", "Projekt sichern"), ("⇧⌘S", "Projekt sichern unter"), ("⌘I", "Medien hinzufügen")]
    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 22, verticalSpacing: 9) {
            ForEach(Self.keys, id: \.0) { k in
                GridRow { Text(k.0).foregroundStyle(Look.cyan); Text(k.1) }
            }
        }.font(.system(size: 13))
    }
}

// MARK: Gemeinsam für Fenster und Menüleiste

private struct ScreenPicker: View {
    @ObservedObject var output: OutputController
    var body: some View {
        Picker("Ausgeben auf", selection: Binding(get: { output.active ?? kCGNullDirectDisplay }, set: { $0 == kCGNullDirectDisplay ? output.close() : output.open($0) })) {
            Text("Aus").tag(kCGNullDirectDisplay)
            ForEach(output.screens) { s in Text("\(s.name) (\(s.size))\(s.isMain ? " – Hauptbildschirm" : "")").tag(s.id) }
        }
    }
}

private struct ResolutionPicker: View {
    @ObservedObject var app: AppState
    var body: some View {
        Picker("Auflösung", selection: $app.project.height) {
            ForEach(Project.sizes, id: \.0) { s in Text(verbatim: "\(s.1) (\(s.0 * 16 / 9) × \(s.0))").tag(s.0) }
        }
    }
}

// MARK: Menüleiste

struct SettingsButton: View {
    @ObservedObject var app: AppState
    let title: String
    var tab: SettingsTab?
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        Button(title) { if let tab { app.settingsTab = tab }; openWindow(id: SettingsView.window) }
    }
}

struct ScreenMenu: View {
    @ObservedObject var app: AppState
    var body: some View {
        ForEach(Array(AppState.Screen.allCases.enumerated()), id: \.element) { i, s in
            Toggle(s.rawValue, isOn: Binding(get: { app.screen == s }, set: { _ in app.screen = s }))
                .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: [.command, .option])
        }
    }
}

struct ClipMenu: View {
    @ObservedObject var app: AppState
    var body: some View {
        if let cell = app.selection, let clip = app.project[cell] {
            let params = Binding<Params>(get: { app.project[cell]?.params ?? clip.params }, set: { app.project[cell]?.params = $0 })
            if let g = clip.source.generator {
                Picker("Farben", selection: params.palette) { ForEach(Palette.allCases) { Text($0.title).tag($0) } }
                if g == .text { Picker("Stil", selection: params.textStyle) { ForEach(TextStyle.allCases) { Text($0.title).tag($0) } } }
            } else {
                Picker("Bewegung", selection: params.motion) { ForEach(MediaAnimation.allCases) { Text($0.title).tag($0) } }
                Toggle("Bild füllen", isOn: params.fill)
            }
        } else { Text("Kein Clip gewählt") }
        Divider()
        Picker("Ebene \(app.layerIndex + 1) mischen", selection: $app.project.layers[app.layerIndex].blend) { ForEach(BlendMode.allCases) { Text($0.title).tag($0) } }
        Toggle("Direktstart", isOn: $app.directStart)
        Divider()
        SettingsButton(app: app, title: "Clip und Ebenen einstellen…", tab: .mix)
    }
}

struct OutputMenu: View {
    @ObservedObject var app: AppState
    @ObservedObject var output: OutputController
    var body: some View {
        ScreenPicker(output: output)
        ResolutionPicker(app: app)
        Divider()
        Toggle("Schnitte verwenden", isOn: $app.project.mapping.enabled)
        Toggle("Testbild ausgeben", isOn: $app.testPattern)
        Divider()
        SettingsButton(app: app, title: "Ausgabe einstellen…", tab: .output)
        SettingsButton(app: app, title: "LED-Wand einstellen…", tab: .wall)
    }
}

struct LightMenu: View {
    @ObservedObject var app: AppState
    var body: some View {
        Toggle("DMX senden", isOn: $app.sending)
        Picker("Weg", selection: $app.useUSB) { Text("Art-Net").tag(false); Text("USB-Adapter").tag(true) }
        Divider()
        SettingsButton(app: app, title: "Licht einstellen…", tab: .light)
    }
}

struct SendMenu: View {
    @ObservedObject var app: AppState
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        Button(app.streaming ? "Stream beenden" : "Stream starten") {
            if app.streaming { return app.stopStream() }
            app.loadStreamKey()
            // Fehlt noch etwas, gleich dorthin, wo man es einträgt
            if app.stream.problem == nil { app.startStream() } else { app.settingsTab = .send; openWindow(id: SettingsView.window) }
        }
        Toggle("Ton vom Audioeingang", isOn: $app.stream.sound)
        Divider()
        Toggle("Syphon: an Programme auf diesem Mac", isOn: $app.syphonOn)
        Toggle("NDI®: an Geräte im Netzwerk", isOn: $app.ndiOn)
        Divider()
        SettingsButton(app: app, title: "Senden einstellen…", tab: .send)
    }
}
