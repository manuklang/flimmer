import SwiftUI

struct SliderRow: View {
    let title: String
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1
    var unit = "%"
    var body: some View {
        VStack(spacing: 1) {
            HStack {
                Text(title).font(.system(size: 12))
                Spacer()
                Text("\(Int((value * 100).rounded())) \(unit)").font(.system(size: 11).monospacedDigit()).foregroundStyle(Look.dim)
            }
            Slider(value: $value, in: range).controlSize(.small).accessibilityLabel(title)
        }
    }
}

struct InspectorView: View {
    @EnvironmentObject var app: AppState
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                SelectedClipSettings()
                Divider().padding(.vertical, 2)
                LayerSettings(index: app.layerIndex)
            }.padding(14)
        }
        .frame(maxHeight: .infinity)
        .panel()
    }
}

/// Der gewählte Clip. Steht neben dem Raster und in den Einstellungen.
struct SelectedClipSettings: View {
    @EnvironmentObject var app: AppState
    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            if let cell = app.selection, let clip = app.project[cell] {
                // Bindung mit Rückfall, falls der Clip beim Neuzeichnen gerade entfernt wurde
                ClipSettings(clip: Binding(get: { app.project[cell] ?? clip }, set: { if app.project[cell] != nil { app.project[cell] = $0 } }), cell: cell)
            } else {
                Heading("Clip")
                Text("Klicke im Raster auf einen Clip, um ihn einzustellen.").font(.system(size: 12)).foregroundStyle(Look.dim)
            }
        }
    }
}

struct ClipSettings: View {
    @EnvironmentObject var app: AppState
    @Binding var clip: Clip
    let cell: CellRef

    var body: some View {
        Heading("Clip")
        TextField("Name", text: $clip.name).textFieldStyle(.roundedBorder)
        if clip.source.isMissing {
            Label("Datei nicht gefunden", systemImage: "exclamationmark.triangle.fill").font(.system(size: 12)).foregroundStyle(.yellow)
            Button("Datei suchen…") { app.relink(cell) }
        }
        if let g = clip.source.generator {
            if g == .text {
                TextField("Text", text: $clip.params.text, axis: .vertical).lineLimit(1...4).textFieldStyle(.roundedBorder)
                Picker("Stil", selection: $clip.params.textStyle) { ForEach(TextStyle.allCases) { Text($0.title).tag($0) } }
            }
            Picker("Farben", selection: $clip.params.palette) { ForEach(Palette.allCases) { Text($0.title).tag($0) } }
            SliderRow(title: amountTitle(g), value: $clip.params.amount)
            SliderRow(title: "Tempo", value: $clip.params.speed, range: 0...3)
            SliderRow(title: "Größe", value: $clip.params.scale, range: 0.3...2.5)
            SliderRow(title: "Hintergrund", value: $clip.params.background).help("0 % lässt untere Ebenen durchscheinen, 100 % deckt sie schwarz ab")
            if g == .smoke {
                Toggle("Von allein qualmen", isOn: $clip.params.auto)
                Text("Male mit gedrückter Maus in Vorschau oder Livebild.").font(.system(size: 11)).foregroundStyle(Look.dim)
            }
        } else {
            Picker("Bewegung", selection: $clip.params.motion) { ForEach(MediaAnimation.allCases) { Text($0.title).tag($0) } }
            if [.pulse, .float, .glitch].contains(clip.params.motion) { SliderRow(title: "Stärke", value: $clip.params.amount) }
            SliderRow(title: "Größe", value: $clip.params.scale, range: 0.1...3)
            Toggle("Bild füllen", isOn: $clip.params.fill).help("Schneidet Ränder ab, statt schwarze Balken zu zeigen")
            if clip.source.isLiveInput {
                Toggle("Auf den Kopf stellen", isOn: Binding(get: { clip.params.flip ?? false }, set: { clip.params.flip = $0 ? true : nil })).help("Falls das andere Programm falsch herum sendet")
            }
            SliderRow(title: "Tempo", value: $clip.params.speed, range: 0...3)
            if clip.source.isVideo { SliderRow(title: "Ton", value: $clip.params.volume) }
        }
        Button("Einstellungen zurücksetzen") {
            var p = Params()
            p.text = clip.params.text
            p.textStyle = clip.params.textStyle
            p.palette = clip.source.generator?.defaultPalette ?? .neon
            clip.params = p
        }.buttonStyle(.link).font(.system(size: 12))
    }

    private func amountTitle(_ g: Generator) -> String {
        switch g {
        case .bubbles: return "Menge"
        case .matrix: return "Dichte"
        case .smoke: return "Wirbel"
        default: return "Stärke"
        }
    }
}

struct LayerSettings: View {
    @EnvironmentObject var app: AppState
    let index: Int
    var body: some View {
        let layer = $app.project.layers[index]
        Heading("Ebene \(index + 1)")
        Picker("Mischen", selection: layer.blend) { ForEach(BlendMode.allCases) { Text($0.title).tag($0) } }
        SliderRow(title: "Deckkraft", value: layer.opacity)
        SliderRow(title: "Neon", value: layer.neon)
        SliderRow(title: "Glitch", value: layer.glitch)
        SliderRow(title: "Strobo", value: layer.strobe)
        if layer.wrappedValue.strobe > 0 {
            Picker("Blitze je Schlag", selection: layer.strobeRate) {
                Text("½").tag(0.5); Text("1").tag(1.0); Text("2").tag(2.0); Text("4").tag(4.0)
            }.pickerStyle(.segmented)
            Label("Schnelle Blitze können epileptische Anfälle auslösen. Warne dein Publikum.", systemImage: "exclamationmark.triangle")
                .font(.system(size: 11)).foregroundStyle(Look.dim)
        }
        if layer.wrappedValue.hasEffects {
            Button("Effekte aus") {
                var l = layer.wrappedValue
                l.neon = 0; l.glitch = 0; l.strobe = 0
                layer.wrappedValue = l
            }.buttonStyle(.link).font(.system(size: 12))
        }
    }
}
