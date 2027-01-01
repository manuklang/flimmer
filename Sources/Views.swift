import SwiftUI
import UniformTypeIdentifiers

enum Look {
    static let cyan = Color(red: 0.25, green: 0.8, blue: 1)
    static let violet = Color(red: 0.72, green: 0.36, blue: 1)
    static let live = Color(red: 1, green: 0.28, blue: 0.5)
    static let dim = Color.white.opacity(0.62)
    static let gradient = LinearGradient(colors: [cyan, violet], startPoint: .leading, endPoint: .trailing)
}

extension View {
    func panel() -> some View {
        background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.055)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.1)))
    }
}

struct Heading: View {
    let text: String
    init(_ t: String) { text = t }
    var body: some View { Text(text).font(.system(size: 11, weight: .semibold)).foregroundStyle(Look.dim) }
}

struct Backdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.05, green: 0.06, blue: 0.13), Color(red: 0.1, green: 0.05, blue: 0.17)], startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [Look.cyan.opacity(0.16), .clear], center: .init(x: 0.25, y: 0.3), startRadius: 0, endRadius: 520)
            RadialGradient(colors: [Look.violet.opacity(0.2), .clear], center: .init(x: 0.8, y: 0.35), startRadius: 0, endRadius: 560)
        }.ignoresSafeArea()
    }
}

struct RootView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        VStack(spacing: 10) {
            TopBar(output: app.output)
            switch app.screen {
            case .wall: WallScreen()
            case .light: LightScreen()
            case .send: SendScreen()
            case .mix: HStack(alignment: .top, spacing: 10) {
                LibraryView().frame(width: 190)
                VStack(spacing: 10) {
                    MonitorsView()
                    GridView()
                    MixBar()
                }
                InspectorView().frame(width: 226)
            }
            }
        }
        .padding(.horizontal, 12).padding(.bottom, 12).padding(.top, 8)
        .frame(minWidth: 1080, minHeight: 680)
        .ignoresSafeArea(.container, edges: .top)
        .background { Backdrop() }
        .preferredColorScheme(.dark)
        .tint(Look.cyan)
        .alert("Hinweis", isPresented: Binding(get: { app.message != nil }, set: { if !$0 { app.message = nil } })) {
            Button("OK") {}
        } message: { Text(app.message ?? "") }
        .onOpenURL { app.open($0) }
        .onAppear {
            // `--einstellungen=licht` öffnet für Bilder gleich diese Seite. Mit Gleichheitszeichen, weil macOS ein freies Wort als Datei öffnen will.
            guard let a = CommandLine.arguments.first(where: { $0.hasPrefix("--einstellungen=") }) else { return }
            if let t = SettingsTab(rawValue: String(a.dropFirst(16))) { app.settingsTab = t }
            openWindow(id: SettingsView.window)
        }
        // Sonst landet der Tastaturfokus beim Start im BPM-Feld
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { NSApp.windows.forEach { $0.makeFirstResponder(nil) } } }
    }
}

struct TopBar: View {
    @EnvironmentObject var app: AppState
    @ObservedObject var output: OutputController
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        HStack(spacing: 12) {
            Text("Flimmer").font(.system(size: 15, weight: .bold))
            Text(app.title).font(.system(size: 12)).foregroundStyle(Look.dim).lineLimit(1)
            Spacer()
            Picker("Bereich", selection: $app.screen) { ForEach(AppState.Screen.allCases) { Text($0.rawValue).tag($0) } }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
            Spacer()
            if app.sending { Label("DMX", systemImage: "lightbulb.fill").font(.system(size: 11)).foregroundStyle(Look.cyan).help("Flimmer sendet Lichtdaten") }
            if app.syphonOn { Text("Syphon").font(.system(size: 11)).foregroundStyle(Look.cyan).help("Das Livebild geht an andere Programme") }
            if app.ndiOn { Text("NDI").font(.system(size: 11)).foregroundStyle(Look.cyan).help("Das Livebild geht ins Netzwerk") }
            if app.streaming { StreamBadge() }
            if app.testPattern { Label("Testbild", systemImage: "squareshape.split.3x3").font(.system(size: 11)).foregroundStyle(.yellow) }
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let slow = (1..<50).contains(app.engine.fps)
                Text("\(app.engine.fps) Bilder/s").font(.system(size: 11).monospacedDigit()).foregroundStyle(slow ? AnyShapeStyle(.yellow) : AnyShapeStyle(Look.dim))
                    .help(slow ? "Zu viel für diesen Mac. Eine kleinere Auflösung läuft flüssiger." : "Flimmer rendert höchstens 60 Bilder je Sekunde")
            }
            Picker("Auflösung", selection: $app.project.height) {
                ForEach(Project.sizes, id: \.0) { Text($0.1).tag($0.0) }
            }.labelsHidden().fixedSize().help("Auflösung des Livebilds")
            Button { app.blackout.toggle() } label: { Label("Blackout", systemImage: app.blackout ? "moon.fill" : "moon") }
                .tint(app.blackout ? Look.live : nil).buttonStyle(.borderedProminent.when(app.blackout))
                .help("Ausgabe schwarz schalten (⌘B)")
            Menu {
                if output.active != nil { Button("Ausgabe beenden") { output.close() }; Divider() }
                ForEach(output.screens) { s in
                    Button("\(s.name) (\(s.size))\(s.isMain ? " – Hauptbildschirm, Esc beendet" : "")") { output.open(s.id) }
                }
            } label: { Label(output.active == nil ? "Ausgabe" : "Ausgabe läuft", systemImage: "display") }
                .fixedSize().help("Livebild im Vollbild auf einem Bildschirm zeigen (⇧⌘F)")
            Button { app.settingsTab = SettingsTab(app.screen); openWindow(id: SettingsView.window) } label: { Image(systemName: "gearshape") }
                .help("Einstellungen (⌘,)").accessibilityLabel("Einstellungen")
        }
        .padding(.leading, 74)      // Platz für die Fensterknöpfe
        .frame(height: 30)
    }
}

/// Gefüllter oder normaler Knopf, je nach Zustand
struct ConditionalProminent: PrimitiveButtonStyle {
    let on: Bool
    func makeBody(configuration: Configuration) -> some View {
        if on { Button(configuration).buttonStyle(.borderedProminent) } else { Button(configuration).buttonStyle(.bordered) }
    }
}
extension PrimitiveButtonStyle where Self == BorderedProminentButtonStyle {
    func when(_ on: Bool) -> ConditionalProminent { ConditionalProminent(on: on) }
}

struct ClipImage: View {
    @EnvironmentObject var app: AppState
    let clip: Clip
    @State private var image: CGImage?
    /// Schrift und Logos nicht beschneiden
    private var whole: Bool { clip.source.generator == .text || clip.source.isImage }
    var body: some View {
        Color.black
            .overlay { if let image { Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: whole ? .fit : .fill) } }
            .overlay {
                if clip.source.isLiveInput { Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 18)).foregroundStyle(Look.cyan) }
                if clip.source.isMissing {
                    ZStack { Color.black.opacity(0.6); Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow) }
                }
            }
            .clipped()
            .allowsHitTesting(false)
            .task(id: Thumbnails.key(clip)) {
                // Beim Ziehen eines Reglers nicht jeden Zwischenstand zeichnen
                if image != nil { try? await Task.sleep(nanoseconds: 250_000_000) }
                guard !Task.isCancelled else { return }
                let img = await app.engine.thumbnails.image(clip)
                if !Task.isCancelled { image = img }
            }
    }
}

struct LibraryView: View {
    @EnvironmentObject var app: AppState
    private let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
    private static let groups = Generator.Group.allCases.map { g in (group: g, clips: g.members.map { Clip($0) }) }
    @State private var search = ""
    @State private var media = false
    /// Treffer im Namen des Effekts oder der Gruppe, Groß- und Kleinschreibung egal
    private func found(_ g: Generator.Group, _ clips: [Clip]) -> [Clip] {
        let s = search.trimmingCharacters(in: .whitespaces)
        return s.isEmpty || g.title.localizedCaseInsensitiveContains(s) ? clips : clips.filter { $0.name.localizedCaseInsensitiveContains(s) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Picker("Mediathek", selection: $media) { Text("Effekte").tag(false); Text("Medien").tag(true) }
                    .pickerStyle(.segmented).labelsHidden()
                if media { mediaView } else { effects }
            }.padding(12)
        }
        .frame(maxHeight: .infinity)
        .panel()
        .onDrop(of: [.fileURL], isTargeted: nil) { app.drop($0, at: nil) }
        // Neue Dateien sofort zeigen, auch wenn sie über das Menü kamen
        .onChange(of: app.project.library.count) { [n = app.project.library.count] in if $0 > n { media = true } }
    }

    @ViewBuilder private var effects: some View {
        TextField("Effekt suchen", text: $search).textFieldStyle(.roundedBorder)
        let hits = Self.groups.map { ($0.group, found($0.group, $0.clips)) }.filter { !$0.1.isEmpty }
        if hits.isEmpty { Text("Kein Effekt heißt so.").font(.system(size: 12)).foregroundStyle(Look.dim) }
        // Ein Raster mit Abschnitten: So entstehen nur die sichtbaren Kacheln
        LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
            ForEach(hits, id: \.0) { group, clips in
                Section {
                    ForEach(clips) { c in tile(c, token: "gen:\(c.source.generator!.rawValue)") }
                    if group == .text { logoButton }
                } header: { Heading(group.title).padding(.top, 4) }
            }
        }
    }

    @ViewBuilder private var mediaView: some View {
        HStack {
            Heading("Meine Medien")
            Spacer()
            Button { app.importFiles(app.pickFiles()) } label: { Label("Hinzufügen", systemImage: "plus").labelStyle(.iconOnly) }
                .buttonStyle(.borderless).help("Videos und Bilder hinzufügen (⌘I)")
        }.padding(.top, 6)
        if app.project.library.isEmpty {
            Text("Ziehe Videos oder Bilder hierher.").font(.system(size: 12)).foregroundStyle(Look.dim)
                .frame(maxWidth: .infinity, minHeight: 70)
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.white.opacity(0.16), style: .init(lineWidth: 1, dash: [4])))
        }
        InputButton()
        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(app.project.library) { c in
                tile(c, token: "lib:\(c.id.uuidString)")
                    .contextMenu { Button("Aus Mediathek entfernen") { app.project.library.removeAll { $0.id == c.id } } }
            }
        }
    }

    private var logoButton: some View {
        Button { app.pickLogo() } label: {
            VStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 7).strokeBorder(.white.opacity(0.2), style: .init(lineWidth: 1, dash: [4])).aspectRatio(16 / 9, contentMode: .fit)
                    .overlay { Image(systemName: "seal").foregroundStyle(Look.dim) }
                Text("Logo…").font(.system(size: 11)).foregroundStyle(Look.dim)
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).help("Logo-Bild wählen, am besten ein PNG mit Transparenz")
    }

    private func tile(_ c: Clip, token: String) -> some View {
        VStack(spacing: 4) {
            ClipImage(clip: c).aspectRatio(16 / 9, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 7))
                .overlay(alignment: .bottomTrailing) { if c.source.isVideo { Image(systemName: "video.fill").font(.system(size: 9)).padding(4) } }
            Text(c.name).font(.system(size: 11)).foregroundStyle(Look.dim).lineLimit(1).minimumScaleFactor(0.75)
        }
        .contentShape(Rectangle())
        .onDrag { NSItemProvider(object: token as NSString) }
        .onTapGesture(count: 2) { addToFreeCell(c) }
        .help("Auf ein Feld ziehen oder doppelklicken")
    }
    private func addToFreeCell(_ c: Clip) {
        let l = app.layerIndex
        guard let col = app.project.layers[l].clips.firstIndex(where: { $0 == nil }) else {
            app.message = "Ebene \(l + 1) ist voll. Ziehe den Clip auf ein Feld, um es zu ersetzen."
            return
        }
        app.put(c, at: CellRef(layer: l, column: col))
    }
}

struct MonitorsView: View {
    @EnvironmentObject var app: AppState
    var body: some View {
        HStack(spacing: 10) {
            monitor(.preview, "Vorschau", Look.cyan, app.selectedClip?.name ?? "Klicke auf einen Clip")
            monitor(.live, app.blackout ? "Live – Blackout" : "Live", Look.live, nil)
        }
        .padding(12)
        .panel()
    }
    private func monitor(_ kind: Surface.Kind, _ title: String, _ color: Color, _ detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 7, height: 7)
                Text(title).font(.system(size: 12, weight: .semibold))
                if let detail { Text(detail).font(.system(size: 12)).foregroundStyle(Look.dim).lineLimit(1) }
                Spacer()
                if kind == .preview {
                    Button("Live schalten") { app.launchSelection() }.controlSize(.small).disabled(app.selectedClip == nil).help("Vorschau auf Sendung bringen (⌘↩)")
                }
            }.frame(height: 20)
            MonitorView(kind: kind, engine: app.engine)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(color.opacity(0.45)))
                .help("Bei Rauch: mit gedrückter Maus malen")
        }
    }
}

struct GridView: View {
    @EnvironmentObject var app: AppState
    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Color.clear.frame(width: 136, height: 1)
                ForEach(0..<Layer.columns, id: \.self) { c in
                    Button { app.launchColumn(c) } label: { Text("\(c + 1)").font(.system(size: 11, weight: .medium)).frame(maxWidth: .infinity).contentShape(Rectangle()) }
                        .buttonStyle(.plain).foregroundStyle(Look.dim).help("Ganze Spalte live schalten (⌘\(c + 1))")
                }
            }
            ForEach(app.project.layers.indices.reversed(), id: \.self) { l in
                HStack(spacing: 6) {
                    LayerHead(index: l).frame(width: 136)
                    ForEach(0..<Layer.columns, id: \.self) { c in CellView(cell: CellRef(layer: l, column: c)) }
                }.frame(maxHeight: 74)
            }
        }
        .padding(12)
        .frame(maxHeight: .infinity)
        .panel()
    }
}

struct LayerHead: View {
    @EnvironmentObject var app: AppState
    let index: Int
    var body: some View {
        let selected = app.layerIndex == index
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text("Ebene \(index + 1)").font(.system(size: 11, weight: .semibold)).foregroundStyle(selected ? Look.cyan : .white)
                Spacer()
                Button { app.stop(index) } label: { Image(systemName: "stop.fill").font(.system(size: 9)) }
                    .buttonStyle(.borderless).disabled(app.project.layers[index].active == nil)
                    .help("Ebene anhalten").accessibilityLabel("Ebene \(index + 1) anhalten")
            }
            Slider(value: $app.project.layers[index].opacity, in: 0...1).controlSize(.mini).help("Deckkraft").accessibilityLabel("Deckkraft Ebene \(index + 1)")
            Picker("Seite", selection: $app.project.layers[index].bus) { ForEach(Bus.allCases) { Text($0.title).tag($0) } }
                .pickerStyle(.segmented).labelsHidden().controlSize(.mini).help("Seite des A/B-Reglers")
        }
        .padding(.horizontal, 8).padding(.vertical, 4)
        .frame(maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 8).fill(.white.opacity(selected ? 0.1 : 0.03)))
        .onTapGesture { app.layerIndex = index }
    }
}

struct CellView: View {
    @EnvironmentObject var app: AppState
    let cell: CellRef
    @State private var targeted = false

    var body: some View {
        let clip = app.project[cell]
        let live = app.isLive(cell), selected = app.selection == cell
        Group {
            if let clip {
                ClipImage(clip: clip)
                    .overlay(alignment: .bottomLeading) {
                        Text(clip.name).font(.system(size: 10, weight: .medium)).lineLimit(1).padding(.horizontal, 5).padding(.vertical, 3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom))
                    }
                    .overlay(alignment: .topTrailing) {
                        if live { Text("LIVE").font(.system(size: 8, weight: .bold)).padding(.horizontal, 4).padding(.vertical, 2).background(Capsule().fill(Look.live)).padding(4) }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { app.select(cell) }
                    .simultaneousGesture(TapGesture(count: 2).onEnded { app.launch(cell) })
                    .onDrag { NSItemProvider(object: "cell:\(cell.layer):\(cell.column)" as NSString) }
                    .contextMenu {
                        Button("Live schalten") { app.launch(cell) }
                        Button("Entfernen") { app.remove(cell) }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(clip.name + (live ? ", live" : ""))
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { app.select(cell) }
            } else {
                Menu {
                    ForEach(Generator.Group.allCases) { group in
                        Menu(group.title) {
                            ForEach(group.members) { g in Button { app.put(Clip(g), at: cell) } label: { Label(g.title, systemImage: g.icon) } }
                        }
                    }
                    Divider()
                    Button("Video oder Bild…") {
                        if let c = app.importFiles(app.pickFiles(multiple: false)).first { app.put(c, at: cell) }
                    }
                } label: { Image(systemName: "plus").foregroundStyle(Look.dim).frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle()) }
                    .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
                    .background(.white.opacity(0.04))
                    .accessibilityLabel("Clip hinzufügen, Ebene \(cell.layer + 1), Spalte \(cell.column + 1)")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 7))
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(targeted ? .white : live ? Look.live : selected ? Look.cyan : .white.opacity(0.12), lineWidth: targeted || live || selected ? 2 : 1))
        .overlay { if live && selected { RoundedRectangle(cornerRadius: 5).strokeBorder(Look.cyan, lineWidth: 1).padding(3).allowsHitTesting(false) } }
        .onDrop(of: [.fileURL, .plainText], isTargeted: $targeted) { app.drop($0, at: cell) }
    }
}

struct MixBar: View {
    @EnvironmentObject var app: AppState
    var body: some View {
        HStack(spacing: 10) {
            Toggle("Direktstart", isOn: $app.directStart).toggleStyle(.switch).controlSize(.small).font(.system(size: 12)).help("Ein Klick auf einen Clip schaltet ihn sofort live")
            Spacer()
            HStack(spacing: 8) {
                Button("A") { app.project.crossfader = 0 }.help("Ganz auf Seite A")
                Slider(value: $app.project.crossfader, in: 0...1).frame(minWidth: 60, maxWidth: 190).accessibilityLabel("A/B-Regler")
                Button("B") { app.project.crossfader = 1 }.help("Ganz auf Seite B")
                Button("Mitte") { app.project.crossfader = 0.5 }.fixedSize().help("Beide Seiten voll sichtbar")
            }
            Spacer(minLength: 0)
            BeatLight()
            TextField("BPM", value: Binding(get: { app.project.bpm }, set: { app.project.bpm = min(400, max(20, $0)) }), format: .number.precision(.fractionLength(0...1)))
                .frame(width: 56).multilineTextAlignment(.trailing).font(.system(size: 13).monospacedDigit())
            Text("BPM").font(.system(size: 12)).foregroundStyle(Look.dim)
            Button("Tap") { app.tap() }.help("Mindestens dreimal im Takt drücken (⌘T)")
        }
        .padding(.horizontal, 14).frame(height: 46)
        .panel()
    }
}

struct BeatLight: View {
    @EnvironmentObject var app: AppState
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.05)) { _ in
            let b = app.engine.beat
            HStack(spacing: 4) {
                ForEach(0..<4, id: \.self) { i in
                    Circle().fill(Int(b) % 4 == i ? Look.cyan : .white.opacity(0.15)).frame(width: 7, height: 7)
                }
            }
        }.accessibilityHidden(true)
    }
}
