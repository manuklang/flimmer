import CoreGraphics
import SwiftUI
import UniformTypeIdentifiers

/// Zahlenfeld, das Eingaben auf den erlaubten Bereich begrenzt
struct NumberRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var unit = ""
    var digits = 0
    var body: some View {
        HStack(spacing: 6) {
            Text(title).font(.system(size: 12))
            Spacer()
            TextField(title, value: Binding(get: { value }, set: { value = min(range.upperBound, max(range.lowerBound, $0)) }),
                      format: .number.precision(.fractionLength(0...digits)).grouping(.never))
                .labelsHidden().textFieldStyle(.roundedBorder).multilineTextAlignment(.trailing).frame(width: 70).font(.system(size: 12).monospacedDigit())
            Text(unit).font(.system(size: 11)).foregroundStyle(Look.dim).frame(width: 26, alignment: .leading)
        }
    }
}

extension Binding where Value == Int {
    var double: Binding<Double> { Binding<Double>(get: { Double(wrappedValue) }, set: { wrappedValue = Int($0.rounded()) }) }
}

struct WallScreen: View {
    enum Tab: String, CaseIterable, Identifiable { case data = "Daten", power = "Strom", output = "Ausgabesignal"; var id: String { rawValue } }
    @EnvironmentObject var app: AppState
    @State private var tab = Tab.data
    @State private var slice: UUID?

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            ScrollView { settings.padding(14) }.frame(width: 262).frame(maxHeight: .infinity).panel()
            VStack(spacing: 10) {
                HStack {
                    Picker("Ansicht", selection: $tab) { ForEach(Tab.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).labelsHidden().fixedSize()
                    Spacer()
                    if tab != .output { Button("Plan sichern…") { savePlan() }.help("Verkabelungsplan als PNG für den Aufbau") }
                }
                Group {
                    if tab == .output { OutputCanvas(selected: $slice) } else { WallPlan(wall: app.project.wall, power: tab == .power) }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
                footer.font(.system(size: 12)).foregroundStyle(Look.dim).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(14).frame(maxHeight: .infinity).panel()
            ScrollView { OutputSettings(selected: $slice, showOutput: { tab = .output }).padding(14) }.frame(width: 262).frame(maxHeight: .infinity).panel()
        }
    }

    private var settings: some View {
        let w = $app.project.wall
        let wall = app.project.wall
        return VStack(alignment: .leading, spacing: 9) {
            Heading("Module")
            Picker("Pitch", selection: Binding(get: { wall.pitch }, set: { p in edit { $0.pitch = p; $0.derivePixels() } })) {
                ForEach(Pitch.all) { Text($0.name).tag($0.mm) }
            }
            Picker("Modulmaß", selection: Binding(get: { [wall.cabinetWidth, wall.cabinetHeight] }, set: { s in
                edit { $0.cabinetWidth = s[0]; $0.cabinetHeight = s[1]; $0.derivePixels() }
            })) {
                ForEach(cabinets(wall), id: \.self) { Text("\($0[0].formatted(.number.grouping(.never))) × \($0[1].formatted(.number.grouping(.never)))").tag($0) }
            }
            NumberRow(title: "Modul breit", value: Binding(get: { wall.cabinetWidth }, set: { v in edit { $0.cabinetWidth = v; $0.derivePixels() } }), range: 50...5000, unit: "mm", digits: 1)
            NumberRow(title: "Modul hoch", value: Binding(get: { wall.cabinetHeight }, set: { v in edit { $0.cabinetHeight = v; $0.derivePixels() } }), range: 50...5000, unit: "mm", digits: 1)
            NumberRow(title: "Pixel breit", value: w.pixelWidth.double, range: 1...4096, unit: "px")
            NumberRow(title: "Pixel hoch", value: w.pixelHeight.double, range: 1...4096, unit: "px")
            Text("Aus Maß und Pitch berechnet. Im Zweifel gilt das Datenblatt.").font(.system(size: 11)).foregroundStyle(Look.dim)
            Heading("Wand").padding(.top, 6)
            Stepper("Spalten: \(wall.columns)", value: w.columns, in: 1...64)
            Stepper("Reihen: \(wall.rows)", value: w.rows, in: 1...64)
            Heading("Verkabelung").padding(.top, 6)
            Picker("Start", selection: w.corner) { ForEach(Wall.Corner.allCases) { Text($0.title).tag($0) } }
            Picker("Verlauf", selection: w.path) { ForEach(Wall.Path.allCases) { Text($0.title).tag($0) } }
            NumberRow(title: "Pixel je Port", value: w.portPixels.double, range: 1000...10_000_000, unit: "px")
            NumberRow(title: "Leistung je Modul", value: w.watts, range: 0...5000, unit: "W")
            NumberRow(title: "Sicherung", value: w.amps, range: 1...125, unit: "A")
            NumberRow(title: "Gewicht je Modul", value: w.kilos, range: 0...500, unit: "kg", digits: 1)
            Text("Leistung und Gewicht sind Platzhalter. Trage die Höchstwerte aus dem Datenblatt ein.").font(.system(size: 11)).foregroundStyle(Look.dim)
        }
        .font(.system(size: 12))
    }

    private func cabinets(_ w: Wall) -> [[Double]] {
        let all: [[Double]] = [[500, 500], [500, 1000], [600, 337.5], [640, 480], [960, 960], [1000, 1000]]
        let own = [w.cabinetWidth, w.cabinetHeight]
        return all.contains(own) ? all : all + [own]
    }

    private func edit(_ change: (inout Wall) -> Void) { var w = app.project.wall; change(&w); app.project.wall = w }

    @ViewBuilder private var footer: some View {
        let w = app.project.wall
        VStack(alignment: .leading, spacing: 4) {
            Text(WallPlan.summary(w))
            if w.modulesPerPort < 1 { warning("Ein Modul hat mehr Pixel, als ein Port schafft.") }
            if w.modulesPerCircuit < 1 { warning("Ein Modul braucht mehr Strom, als eine Sicherung liefert.") }
        }
    }
    private func warning(_ s: String) -> some View { Label(s, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.yellow) }

    private func savePlan() {
        let power = tab == .power
        let view = VStack(alignment: .leading, spacing: 16) {
            Text("LED-Wand – \(power ? "Strom" : "Daten") (Vorderansicht)").font(.system(size: 26, weight: .bold))
            WallPlan(wall: app.project.wall, power: power).frame(width: 1400, height: 800)
            Text(WallPlan.summary(app.project.wall)).font(.system(size: 16))
        }.padding(40).background(Color(red: 0.06, green: 0.06, blue: 0.12)).foregroundStyle(.white).environment(\.colorScheme, .dark)
        let r = ImageRenderer(content: view)
        r.scale = 2
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "LED-Wand \(power ? "Strom" : "Daten").png"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let img = r.cgImage, let data = NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:]) else { app.message = "Der Plan ließ sich nicht zeichnen."; return }
        do { try data.write(to: url) } catch { app.message = "Sichern fehlgeschlagen.\n\n\(error.localizedDescription)" }
    }
}

/// Module von vorn, Ketten farbig mit Startpunkt und Richtung
struct WallPlan: View {
    let wall: Wall
    let power: Bool
    static let colors: [Color] = [.cyan, .pink, .yellow, .green, .orange, .purple, .mint, .red]

    static func summary(_ w: Wall) -> String {
        let m = w.meters
        func n(_ v: Double, _ d: Int = 0) -> String { v.formatted(.number.precision(.fractionLength(0...d))) }
        return "\(n(m.0, 2)) × \(n(m.1, 2)) m  ·  \(w.width) × \(w.height) Pixel  ·  \(w.count) Module  ·  "
            + "\(w.dataChains.count) Datenports  ·  \(w.powerChains.count) Stromkreise (\(n(w.amps)) A)  ·  \(n(Double(w.count) * w.watts / 1000, 1)) kW  ·  \(n(Double(w.count) * w.kilos)) kg"
    }

    var body: some View {
        Canvas { ctx, size in
            let real = wall.meters
            let k = min(size.width / real.0, size.height / real.1)
            let w = real.0 * k / Double(wall.columns), h = real.1 * k / Double(wall.rows)
            let ox = (size.width - w * Double(wall.columns)) / 2, oy = (size.height - h * Double(wall.rows)) / 2
            func rect(_ p: GridPoint) -> CGRect { CGRect(x: ox + Double(p.col) * w, y: oy + Double(p.row) * h, width: w, height: h) }
            func center(_ p: GridPoint) -> CGPoint { let r = rect(p); return CGPoint(x: r.midX, y: r.midY) }
            for c in 0..<wall.columns { for r in 0..<wall.rows {
                let box = Path(roundedRect: rect(GridPoint(col: c, row: r)).insetBy(dx: 1, dy: 1), cornerRadius: 3)
                ctx.fill(box, with: .color(.white.opacity(0.05)))
                ctx.stroke(box, with: .color(.white.opacity(0.22)))
            } }
            let unit = min(w, h)
            for (i, chain) in (power ? wall.powerChains : wall.dataChains).enumerated() {
                let color = Self.colors[i % Self.colors.count]
                for p in chain { ctx.fill(Path(roundedRect: rect(p).insetBy(dx: 1, dy: 1), cornerRadius: 3), with: .color(color.opacity(0.16))) }
                var line = Path()
                line.addLines(chain.map(center))
                ctx.stroke(line, with: .color(color), style: .init(lineWidth: max(1.5, unit * 0.035), lineCap: .round, lineJoin: .round))
                if chain.count > 1 {
                    let a = center(chain[chain.count - 2]), b = center(chain[chain.count - 1])
                    let d: CGFloat = CoreGraphics.atan2(b.y - a.y, b.x - a.x), s = CGFloat(max(5, unit * 0.13))
                    var head = Path()
                    func wing(_ turn: CGFloat) -> CGPoint { CGPoint(x: b.x - CoreGraphics.cos(d + turn) * s, y: b.y - CoreGraphics.sin(d + turn) * s) }
                    head.addLines([wing(-0.45), wing(0.45), b])
                    head.closeSubpath()
                    ctx.fill(head, with: .color(color))
                }
                if let first = chain.first {
                    let c = center(first), r = max(6, unit * 0.17)
                    ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)), with: .color(color))
                    ctx.draw(Text("\(i + 1)").font(.system(size: r * 1.2, weight: .bold)).foregroundColor(.black), at: c)
                }
            }
        }
        .accessibilityLabel("Verkabelungsplan. " + Self.summary(wall))
    }
}

/// Ausgabesignal im Kleinen; Schnitte lassen sich verschieben
struct OutputCanvas: View {
    @EnvironmentObject var app: AppState
    @Binding var selected: UUID?
    @State private var image: CGImage?
    @State private var grab: (id: UUID, x: Double, y: Double)?

    var body: some View {
        let m = app.project.mapping
        GeometryReader { geo in
            let k = min(geo.size.width / Double(m.width), geo.size.height / Double(m.height))
            ZStack(alignment: .topLeading) {
                Color.black
                if let image { Image(decorative: image, scale: 1).resizable() }
                ForEach(m.enabled ? m.slices : []) { s in
                    Rectangle().strokeBorder(selected == s.id ? Look.cyan : .white.opacity(0.4), lineWidth: selected == s.id ? 2 : 1)
                        .contentShape(Rectangle())
                        .frame(width: max(2, s.target.w * k), height: max(2, s.target.h * k))
                        .offset(x: s.target.x * k, y: s.target.y * k)
                        .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                            if grab?.id != s.id { grab = (s.id, s.target.x, s.target.y); selected = s.id }
                            guard let grab, let i = app.project.mapping.slices.firstIndex(where: { $0.id == s.id }), abs(g.translation.width) + abs(g.translation.height) > 3 else { return }
                            app.project.mapping.slices[i].target.x = (grab.x + g.translation.width / k).rounded()
                            app.project.mapping.slices[i].target.y = (grab.y + g.translation.height / k).rounded()
                        }.onEnded { _ in grab = nil })
                }
            }
            .frame(width: Double(m.width) * k, height: Double(m.height) * k)
            .clipped()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .task(id: m) {
            if image != nil { try? await Task.sleep(nanoseconds: 60_000_000) }
            guard !Task.isCancelled else { return }
            let img = await Task.detached(priority: .userInitiated) { TestPattern.make(m) }.value
            if !Task.isCancelled { image = img }
        }
    }
}

struct OutputSettings: View {
    @EnvironmentObject var app: AppState
    @Binding var selected: UUID?
    let showOutput: () -> Void

    var body: some View {
        let m = app.project.mapping
        VStack(alignment: .leading, spacing: 9) {
            Heading("Ausgabesignal")
            Picker("Größe", selection: Binding(get: { "\(m.width)x\(m.height)" }, set: { v in
                let p = v.split(separator: "x").compactMap { Int($0) }
                if p.count == 2 { app.project.mapping.width = p[0]; app.project.mapping.height = p[1] }
            })) {
                ForEach(sizes(m), id: \.0) { Text($0.1).tag($0.0) }
            }
            SizeNote(output: app.output, mapping: m)
            Button("Wand automatisch aufteilen") {
                guard let s = app.project.wall.slices(outputWidth: m.width, outputHeight: m.height) else {
                    app.message = "Die Wand (\(app.project.wall.width) × \(app.project.wall.height) Pixel) passt nicht in \(m.width) × \(m.height).\n\nWähle ein größeres Ausgabesignal oder teile die Wand auf mehrere Rechner auf."
                    return
                }
                app.project.mapping.slices = s
                app.project.mapping.enabled = true
                selected = s.first?.id
                showOutput()
            }.buttonStyle(.borderedProminent).help("Legt die Wand pixelgenau oben links ins Signal und teilt sie bei Bedarf an Modulgrenzen")
            Toggle("Schnitte verwenden", isOn: $app.project.mapping.enabled).help("Aus: Das ganze Bild füllt den Bildschirm")
            Toggle("Testbild ausgeben", isOn: $app.testPattern).help("Zeigt auf dem Ausgabe-Bildschirm Modulnummern statt des Livebilds")
            if app.testPattern { Label("Die Ausgabe zeigt gerade das Testbild.", systemImage: "exclamationmark.triangle.fill").font(.system(size: 11)).foregroundStyle(.yellow) }

            HStack {
                Heading("Schnitte")
                Spacer()
                Button {
                    let s = Slice(name: "Schnitt \(m.slices.count + 1)", target: Area(x: 0, y: 0, w: Double(m.width) / 2, h: Double(m.height) / 2))
                    app.project.mapping.slices.append(s)
                    app.project.mapping.enabled = true
                    selected = s.id
                    showOutput()
                } label: { Image(systemName: "plus") }.buttonStyle(.borderless).help("Schnitt hinzufügen").accessibilityLabel("Schnitt hinzufügen")
            }.padding(.top, 6)
            if m.slices.isEmpty { Text("Noch keine Schnitte.").foregroundStyle(Look.dim) }
            ForEach(m.slices) { s in
                Button { selected = s.id; showOutput() } label: {
                    HStack { Text(s.name).lineLimit(1); Spacer(); Text(verbatim: "\(Int(s.target.w)) × \(Int(s.target.h))").foregroundStyle(Look.dim) }
                        .padding(.horizontal, 8).padding(.vertical, 5).contentShape(Rectangle())
                        .background(RoundedRectangle(cornerRadius: 6).fill(.white.opacity(selected == s.id ? 0.14 : 0.04)))
                }.buttonStyle(.plain)
            }
            if let i = m.slices.firstIndex(where: { $0.id == selected }) { editor(m.slices[i]) }
        }
        .font(.system(size: 12))
    }

    private func sizes(_ m: Mapping) -> [(String, String)] {
        var all = Mapping.sizes
        if !all.contains(where: { $0 == (m.width, m.height) }) { all.append((m.width, m.height)) }
        if let s = app.output.activeScreen, !all.contains(where: { $0 == (s.width, s.height) }) { all.append((s.width, s.height)) }
        return all.map { ("\($0.0)x\($0.1)", "\($0.0) × \($0.1)") }
    }

    @ViewBuilder private func editor(_ s: Slice) -> some View {
        // Über die Kennung binden: Der Schnitt kann beim Neuzeichnen schon entfernt sein
        let b = Binding<Slice>(get: { app.project.mapping.slices.first { $0.id == s.id } ?? s }, set: { v in
            if let i = app.project.mapping.slices.firstIndex(where: { $0.id == s.id }) { app.project.mapping.slices[i] = v }
        })
        TextField("Name", text: b.name).textFieldStyle(.roundedBorder)
        Heading("Position im Signal")
        NumberRow(title: "X", value: b.target.x, range: -8192...8192, unit: "px")
        NumberRow(title: "Y", value: b.target.y, range: -8192...8192, unit: "px")
        NumberRow(title: "Breite", value: b.target.w, range: 1...8192, unit: "px")
        NumberRow(title: "Höhe", value: b.target.h, range: 1...8192, unit: "px")
        Picker("Drehung", selection: b.turn) { Text("0°").tag(0); Text("90°").tag(1); Text("180°").tag(2); Text("270°").tag(3) }
        Heading("Ausschnitt des Livebilds")
        percent("Links", b.source.x, 0...1)
        percent("Oben", b.source.y, 0...1)
        percent("Breite", b.source.w, 0.01...1)
        percent("Höhe", b.source.h, 0.01...1)
        Button("Schnitt entfernen", role: .destructive) { app.project.mapping.slices.removeAll { $0.id == s.id }; selected = nil }
    }
    private func percent(_ t: String, _ v: Binding<Double>, _ r: ClosedRange<Double>) -> some View {
        NumberRow(title: t, value: Binding(get: { v.wrappedValue * 100 }, set: { v.wrappedValue = $0 / 100 }), range: (r.lowerBound * 100)...(r.upperBound * 100), unit: "%", digits: 2)
    }
}

/// Warnt, wenn der Ausgabe-Bildschirm nicht zur geplanten Signalgröße passt
struct SizeNote: View {
    @ObservedObject var output: OutputController
    let mapping: Mapping
    var body: some View {
        if let s = output.activeScreen, s.width != mapping.width || s.height != mapping.height {
            Label("Der Ausgabe-Bildschirm hat \(s.size) Pixel. Pixelgenau ist es nur bei gleicher Größe.", systemImage: "exclamationmark.triangle.fill")
                .font(.system(size: 11)).foregroundStyle(.yellow)
        } else {
            Text("Muss der Auflösung entsprechen, die der LED-Prozessor bekommt.").font(.system(size: 11)).foregroundStyle(Look.dim)
        }
    }
}
