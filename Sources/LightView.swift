import SwiftUI

struct LightScreen: View {
    @EnvironmentObject var app: AppState
    @State private var selected: UUID?

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            patch.frame(width: 262).frame(maxHeight: .infinity).panel()
            VStack(spacing: 10) {
                stage.panel()
                ScrollView {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10, alignment: .top), GridItem(.flexible(), spacing: 10, alignment: .top)], spacing: 10) {
                        ForEach(0..<Lighting.groupCount, id: \.self) { GroupCard(index: $0) }
                    }
                }
            }
            ScrollView { side.padding(14) }.frame(width: 250).frame(maxHeight: .infinity).panel()
        }
    }

    // MARK: Geräteliste

    private var patch: some View {
        let l = app.project.lighting, bad = l.conflicts
        return ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Heading("Geräte")
                    Spacer()
                    Menu { ForEach(FixtureProfile.all) { p in Button(p.name) { add(p) } } } label: { Label("Hinzufügen", systemImage: "plus") }.fixedSize().controlSize(.small)
                }
                if l.fixtures.isEmpty {
                    Text("Füge deine Scheinwerfer hinzu. Die Adresse schlägt Flimmer vor; stelle sie am Gerät genauso ein.").foregroundStyle(Look.dim)
                }
                ForEach(l.fixtures) { f in
                    Button { selected = f.id } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(f.name).lineLimit(1)
                                Spacer()
                                if bad.contains(f.id) || !f.fits { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow) }
                            }
                            Text(verbatim: "Gruppe \(f.group + 1)  ·  Universum \(f.universe)  ·  \(f.address)–\(f.last)").font(.system(size: 11)).foregroundStyle(Look.dim)
                        }
                        .padding(8).contentShape(Rectangle())
                        .background(RoundedRectangle(cornerRadius: 7).fill(.white.opacity(selected == f.id ? 0.14 : 0.04)))
                    }.buttonStyle(.plain)
                }
            }.padding(14).font(.system(size: 12))
        }
    }

    private func add(_ p: FixtureProfile) {
        var l = app.project.lighting
        let last = l.fixtures.first { $0.id == selected } ?? l.fixtures.last
        let spot = l.freeAddress(count: p.channels.count, from: last?.universe ?? 0)
        let f = Fixture(name: "\(p.name.components(separatedBy: " (")[0]) \(l.fixtures.count + 1)", channels: p.channels, universe: spot.universe, address: spot.address, group: last?.group ?? 0)
        l.fixtures.append(f)
        app.project.lighting = l
        selected = f.id
    }

    // MARK: Bühne

    private var stage: some View {
        HStack(spacing: 14) {
            MonitorView(kind: .live, engine: app.engine).aspectRatio(16 / 9, contentMode: .fit).frame(height: 126).clipShape(RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 8) {
                TimelineView(.periodic(from: .now, by: 1.0 / 20)) { _ in
                    let colors = app.engine.light.colors
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 30), spacing: 6)], alignment: .leading, spacing: 6) {
                            ForEach(app.project.lighting.fixtures) { f in
                                let c = colors[f.id] ?? .zero
                                Circle().fill(Color(red: min(1, c.x), green: min(1, c.y), blue: min(1, c.z)))
                                    .overlay(Circle().strokeBorder(.white.opacity(selected == f.id ? 0.9 : 0.25))).frame(width: 28, height: 28).help(f.name)
                            }
                        }
                    }
                }
                HStack(spacing: 10) {
                    Text("Master").font(.system(size: 12))
                    Slider(value: $app.project.lighting.master, in: 0...1).accessibilityLabel("Licht-Master")
                    Text("\(Int((app.project.lighting.master * 100).rounded())) %").font(.system(size: 11).monospacedDigit()).foregroundStyle(Look.dim).frame(width: 38, alignment: .trailing)
                    Button("Licht aus") { app.lightsOff.toggle() }.tint(app.lightsOff ? Look.live : nil).buttonStyle(.borderedProminent.when(app.lightsOff)).help("Alle Lampen dunkel (⇧⌘B)")
                }
            }
        }.frame(height: 126).padding(12)
    }

    // MARK: Art-Net und Gerät

    @ViewBuilder private var side: some View {
        VStack(alignment: .leading, spacing: 9) {
            DMXSettings()
            if let f = app.project.lighting.fixtures.first(where: { $0.id == selected }) {
                Divider().padding(.vertical, 4)
                FixtureEditor(fixture: Binding(get: { app.project.lighting.fixtures.first { $0.id == f.id } ?? f }, set: { v in
                    if let i = app.project.lighting.fixtures.firstIndex(where: { $0.id == f.id }) { app.project.lighting.fixtures[i] = v }
                }), conflict: app.project.lighting.conflicts.contains(f.id)) {
                    app.project.lighting.fixtures.removeAll { $0.id == f.id }
                    selected = nil
                }
            }
        }.font(.system(size: 12))
    }
}

struct FixtureEditor: View {
    @Binding var fixture: Fixture
    let conflict: Bool
    let remove: () -> Void
    var body: some View {
        Heading("Gerät")
        TextField("Name", text: $fixture.name).textFieldStyle(.roundedBorder)
        Picker("Gruppe", selection: $fixture.group) { ForEach(0..<Lighting.groupCount, id: \.self) { Text("\($0 + 1)").tag($0) } }.pickerStyle(.segmented)
        NumberRow(title: "Universum", value: $fixture.universe.double, range: 0...32767)
        NumberRow(title: "Startadresse", value: $fixture.address.double, range: 1...512)
        if !fixture.fits { warn("Das Gerät reicht über Kanal 512 hinaus und wird nicht gesendet.") }
        if conflict { warn("Ein anderes Gerät nutzt dieselben Kanäle.") }
        HStack {
            Heading("Kanäle")
            Spacer()
            Button { fixture.channels.append(.off) } label: { Image(systemName: "plus") }.disabled(fixture.channels.count >= 64).accessibilityLabel("Kanal hinzufügen")
            Button { fixture.channels.removeLast() } label: { Image(systemName: "minus") }.disabled(fixture.channels.count <= 1).accessibilityLabel("Letzten Kanal entfernen")
        }.buttonStyle(.borderless).padding(.top, 4)
        ForEach(fixture.channels.indices, id: \.self) { i in
            Picker("Kanal \(i + 1)", selection: Binding(get: { fixture.channels.indices.contains(i) ? fixture.channels[i] : .off },
                                                        set: { if fixture.channels.indices.contains(i) { fixture.channels[i] = $0 } })) {
                ForEach(ChannelRole.allCases) { Text($0.title).tag($0) }
            }
        }
        Text("Reihenfolge wie in der Anleitung des Geräts.").font(.system(size: 11)).foregroundStyle(Look.dim)
        Button("Gerät entfernen", role: .destructive, action: remove)
    }
    private func warn(_ s: String) -> some View { Label(s, systemImage: "exclamationmark.triangle.fill").font(.system(size: 11)).foregroundStyle(.yellow) }
}

struct GroupCard: View {
    @EnvironmentObject var app: AppState
    let index: Int
    private static let swatches: [[Double]] = [[1, 0, 0], [1, 0.45, 0], [1, 0.85, 0.1], [0, 1, 0.2], [0, 0.8, 1], [0.1, 0.2, 1], [0.75, 0.2, 1], [1, 1, 1]]

    var body: some View {
        let g = $app.project.lighting.groups[index]
        let v = g.wrappedValue
        let members = app.project.lighting.fixtures.filter { $0.group == index }
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("Gruppe \(index + 1)").font(.system(size: 13, weight: .semibold))
                Spacer()
                Text(members.count == 1 ? "1 Gerät" : "\(members.count) Geräte").font(.system(size: 11)).foregroundStyle(Look.dim)
            }
            Picker("Ablauf", selection: g.mode) { ForEach(LightGroup.Mode.allCases) { Text($0.title).tag($0) } }
            if v.mode != .picture && v.mode != .rainbow {
                HStack(spacing: 4) {
                    ForEach(Self.swatches, id: \.self) { c in
                        Button {
                            var n = v
                            n.red = c[0]; n.green = c[1]; n.blue = c[2]
                            g.wrappedValue = n
                        } label: {
                            Circle().fill(Color(red: c[0], green: c[1], blue: c[2])).frame(width: 16, height: 16)
                                .overlay(Circle().strokeBorder(.white, lineWidth: [v.red, v.green, v.blue] == c ? 2 : 0))
                        }.buttonStyle(.plain).accessibilityLabel("Farbe")
                    }
                    Spacer(minLength: 0)
                    ColorPicker("Eigene Farbe", selection: Binding(get: { Color(.sRGB, red: v.red, green: v.green, blue: v.blue) }, set: { c in
                        guard let n = NSColor(c).usingColorSpace(.sRGB) else { return }
                        var x = g.wrappedValue
                        x.red = n.redComponent; x.green = n.greenComponent; x.blue = n.blueComponent
                        g.wrappedValue = x
                    }), supportsOpacity: false).labelsHidden()
                }
            } else if v.mode == .picture {
                Text("Die Lampen übernehmen von links nach rechts die Farben des Livebilds.").font(.system(size: 11)).foregroundStyle(Look.dim)
            }
            SliderRow(title: "Helligkeit", value: g.intensity)
            if v.mode != .color && v.mode != .picture || v.motion != .still { SliderRow(title: "Tempo", value: g.speed, range: 0.25...4) }
            SliderRow(title: "Strobo", value: g.strobe)
            if members.contains(where: { $0.channels.contains(.pan) || $0.channels.contains(.tilt) }) {
                Picker("Bewegung", selection: g.motion) { ForEach(LightGroup.Motion.allCases) { Text($0.title).tag($0) } }
                SliderRow(title: "Pan", value: g.pan)
                SliderRow(title: "Tilt", value: g.tilt)
                if v.motion != .still { SliderRow(title: "Ausschlag", value: g.size) }
            }
        }
        .font(.system(size: 12)).padding(12).panel()
    }
}

/// DMX ein/aus und der Weg zu den Lampen. Steht im Bereich „Licht“ und in den Einstellungen.
struct DMXSettings: View {
    @EnvironmentObject var app: AppState
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Heading("DMX")
            Toggle("DMX senden", isOn: $app.sending)
            Picker("Weg", selection: $app.useUSB) { Text("Art-Net").tag(false); Text("USB-Adapter").tag(true) }.pickerStyle(.segmented).labelsHidden()
            if app.useUSB { USBSettings() } else {
            TextField("IP-Adresse", text: $app.project.lighting.host, prompt: Text("alle im Netz")).textFieldStyle(.roundedBorder).help("IP-Adresse deines Art-Net-Adapters. Leer sendet an alle im Netz.")
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                if ArtNet.address(app.project.lighting.host) == nil {
                    note("Das ist keine gültige IP-Adresse, zum Beispiel 192.168.1.50.", true)
                } else if let p = app.engine.light.problem {
                    note(p + ". Prüfe Netzwerk und Adresse und ob Flimmer in den Systemeinstellungen auf das lokale Netzwerk zugreifen darf.", true)
                } else if app.sending {
                    note(app.project.lighting.fixtures.isEmpty ? "Noch keine Geräte, es wird nichts gesendet." : "Sendet 40-mal pro Sekunde.", false)
                } else {
                    note("Aus. Farben siehst du trotzdem in der Vorschau.", false)
                }
            }
            }
        }.font(.system(size: 12))
    }
    private func note(_ s: String, _ warn: Bool) -> some View {
        Text(s).font(.system(size: 11)).foregroundStyle(warn ? Color.yellow : Look.dim).fixedSize(horizontal: false, vertical: true)
    }
}

/// Auswahl des USB-Adapters samt Zustand
struct USBSettings: View {
    @EnvironmentObject var app: AppState
    var body: some View {
        // Sucht jede Sekunde neu: Ein eingesteckter Adapter erscheint von selbst
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            VStack(alignment: .leading, spacing: 9) {
                let ports = USBAdapter.ports()
                Picker("Adapter", selection: $app.usb.path) {
                    if app.usb.path.isEmpty { Text("Wählen…").tag("") }
                    ForEach(ports, id: \.self) { Text(short($0)).tag($0) }
                    if !app.usb.path.isEmpty, !ports.contains(app.usb.path) { Text("\(short(app.usb.path)) (fehlt)").tag(app.usb.path) }
                }
                Picker("Bauart", selection: $app.usb.kind) { ForEach(USBAdapter.Kind.allCases) { Text($0.title).tag($0) } }
                    .help("„DMX USB Pro“ rechnet selbst. „Open DMX“ sind einfache Kabel mit FTDI-Chip.")
                NumberRow(title: "Universum", value: $app.usb.universe.double, range: 0...32767)
                state(ports)
            }
        }
    }
    @ViewBuilder private func state(_ ports: [String]) -> some View {
        let unsent = app.project.lighting.fixtures.contains { $0.universe != app.usb.universe }
        if ports.isEmpty { note("Kein USB-Adapter gefunden. Stecke ihn ein; er erscheint dann von selbst.", true) }
        else if app.usb.path.isEmpty { note("Wähle deinen Adapter.", true) }
        else if let p = app.engine.light.problem { note(p + ".", true) }
        else if app.sending { note("Sendet 40-mal pro Sekunde.", false) }
        else { note("Aus. Farben siehst du trotzdem in der Vorschau.", false) }
        if unsent { note("Geräte in anderen Universen gehen nicht über diesen Adapter.", true) }
    }
    private func short(_ p: String) -> String { p.replacingOccurrences(of: "/dev/cu.", with: "") }
    private func note(_ s: String, _ warn: Bool) -> some View { Text(s).font(.system(size: 11)).foregroundStyle(warn ? .yellow : Look.dim).fixedSize(horizontal: false, vertical: true) }
}
