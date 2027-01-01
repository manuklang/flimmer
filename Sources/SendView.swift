import AppKit
import SwiftUI

/// Bereich „Senden“: Livebild an andere Programme, ins lokale Netz und ins Internet
struct SendScreen: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Circle().fill(Look.live).frame(width: 7, height: 7)
                    Text(app.blackout ? "Live – Blackout" : "Live").font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Text(verbatim: "\(app.project.height * 16 / 9) × \(app.project.height)").font(.system(size: 12)).foregroundStyle(Look.dim)
                }
                MonitorView(kind: .live, engine: app.engine).aspectRatio(16 / 9, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Look.live.opacity(0.45)))
                Text("Alle drei Wege senden dieses Bild. Sie laufen gleichzeitig und unabhängig vom Ausgabe-Bildschirm.").font(.system(size: 12)).foregroundStyle(Look.dim)
                Spacer(minLength: 0)
            }.padding(14).frame(maxWidth: .infinity, maxHeight: .infinity).panel()
            ScrollView { SendSettings().padding(14) }.frame(width: 320).frame(maxHeight: .infinity).panel()
        }
    }
}

/// Livestream, Syphon und NDI. Steht im Bereich „Senden“ und in den Einstellungen.
struct SendSettings: View {
    @EnvironmentObject var app: AppState
    @State private var showKey = false

    private static let services = [("YouTube", "rtmps://a.rtmps.youtube.com/live2"), ("Twitch", "rtmp://live.twitch.tv/app"), ("Facebook", "rtmps://live-api-s.facebook.com:443/rtmp")]
    private static let rates = [2500, 4500, 6000, 9000, 15000, 25000, 35000]

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            stream
            Divider().padding(.vertical, 6)
            syphon
            Divider().padding(.vertical, 6)
            ndi
        }
        .font(.system(size: 12))
        .onAppear { app.loadStreamKey() }
    }

    // MARK: Stream

    @ViewBuilder private var stream: some View {
        Heading("Livestream")
        Group {
            Picker("Dienst", selection: Binding(get: { Self.services.first { $0.1 == app.stream.server }?.1 ?? "" }, set: { app.stream.server = $0 })) {
                ForEach(Self.services, id: \.1) { Text($0.0).tag($0.1) }
                Text("Eigener Server").tag("")
            }
            TextField("Serveradresse", text: $app.stream.server, prompt: Text(verbatim: "rtmp://server/app")).textFieldStyle(.roundedBorder)
            HStack {
                if showKey { TextField("Streamschlüssel", text: $app.stream.key, prompt: Text("Streamschlüssel")) } else { SecureField("Streamschlüssel", text: $app.stream.key, prompt: Text("Streamschlüssel")) }
                Button { showKey.toggle() } label: { Image(systemName: showKey ? "eye.slash" : "eye") }.buttonStyle(.borderless)
                    .accessibilityLabel(showKey ? "Schlüssel verbergen" : "Schlüssel zeigen")
            }.textFieldStyle(.roundedBorder)
            Text("Den Schlüssel findest du beim Dienst unter den Livestream-Einstellungen. Er bleibt im Schlüsselbund dieses Macs.").font(.system(size: 11)).foregroundStyle(Look.dim).fixedSize(horizontal: false, vertical: true)
            Picker("Bildgröße", selection: $app.stream.height) { ForEach(Project.sizes, id: \.0) { Text($0.1).tag($0.0) } }
                .onChange(of: app.stream.height) { app.stream.kbps = Self.rate(for: $0) }
                .help("Unabhängig vom Livebild: Flimmer rechnet den Stream passend um")
            if app.stream.height > 1080 {
                note("YouTube nimmt \(app.stream.height == 2160 ? "4K" : "1440p") an. Twitch und Facebook sind für höchstens 1080p gedacht.")
            }
            Picker("Datenrate", selection: $app.stream.kbps) {
                ForEach(Self.rates.contains(app.stream.kbps) ? Self.rates : Self.rates + [app.stream.kbps], id: \.self) { Text(verbatim: "\($0) kbit/s").tag($0) }
            }.help("Dein Internet sollte im Upload etwa das Doppelte schaffen")
        }.disabled(app.streaming)
        Toggle("Ton vom Audioeingang", isOn: $app.stream.sound).help("Eingang aus den Systemeinstellungen unter Ton. Aus: Der Stream ist stumm.")
        if app.streaming {
            Button("Stream beenden") { app.stopStream() }.buttonStyle(.borderedProminent).tint(Look.live)
        } else {
            Button("Stream starten") { app.startStream() }.buttonStyle(.borderedProminent).disabled(app.stream.problem != nil)
        }
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            let s = app.engine.outputs.streamer.status
            VStack(alignment: .leading, spacing: 6) {
                switch s.state {
                case .off: note(app.stream.server.isEmpty ? "Wähle einen Dienst und trage den Schlüssel ein." : app.stream.problem ?? "Bereit. Es wird noch nichts gesendet.")
                case .connecting: note("Verbindet…")
                case .waiting(let why): warn(why + " Nächster Versuch in wenigen Sekunden.")
                case .live(let since):
                    Text("Auf Sendung seit \(Self.time(since)), \(s.kbps) kbit/s").foregroundStyle(Look.live)
                    if s.dropped > 0 { warn("\(s.dropped) Bilder ausgelassen, weil das Internet zu langsam ist. Eine kleinere Datenrate hilft.") }
                }
                if app.streaming, app.stream.sound {
                    ProgressView(value: min(1, Double(app.engine.outputs.streamer.sound.level))).tint(Look.cyan).accessibilityLabel("Tonpegel")
                }
            }
        }
    }
    /// Übliche Datenrate für H.264 mit 30 Bildern je Sekunde
    static func rate(for height: Int) -> Int { height >= 2160 ? 35000 : height >= 1440 ? 15000 : height >= 1080 ? 6000 : 4500 }
    static func time(_ d: Date) -> String {
        let s = max(0, Int(Date().timeIntervalSince(d)))
        return s < 3600 ? String(format: "%d:%02d", s / 60, s % 60) : String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
    }

    // MARK: Syphon und NDI

    @ViewBuilder private var syphon: some View {
        Heading("Syphon")
        Toggle("An Programme auf diesem Mac", isOn: $app.syphonOn)
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            note(!app.syphonOn ? "Für OBS, Resolume, MadMapper, VDMX und andere." : app.engine.outputs.syphonInUse ? "Ein Programm empfängt das Bild." : "Wartet. Wähle im anderen Programm die Quelle „Flimmer – Livebild“.")
        }
    }

    @ViewBuilder private var ndi: some View {
        Heading("NDI®")
        Toggle("An Geräte im Netzwerk", isOn: $app.ndiOn)
        TimelineView(.periodic(from: .now, by: 2)) { _ in
            VStack(alignment: .leading, spacing: 6) {
                if app.ndiOn {
                    let n = app.engine.outputs.ndiViewers
                    note(n == 0 ? "Wartet. Die Quelle heißt „Flimmer“ mit dem Namen dieses Macs davor." : n == 1 ? "1 Empfänger ist verbunden." : "\(n) Empfänger sind verbunden.")
                } else if NDI.library == nil {
                    note("Dafür brauchst du die kostenlose NDI-Laufzeit. Nach dem Installieren geht es ohne Neustart weiter.")
                    Link("NDI-Laufzeit laden", destination: NDI.download)
                } else { note("Am besten über Netzwerkkabel, nicht über WLAN.") }
            }
        }
        Text("NDI® ist eine eingetragene Marke der Vizrt NDI AB. [ndi.video](https://ndi.video)").font(.system(size: 10)).foregroundStyle(Look.dim)
    }

    private func note(_ s: String) -> some View { Text(s).font(.system(size: 11)).foregroundStyle(Look.dim).fixedSize(horizontal: false, vertical: true) }
    private func warn(_ s: String) -> some View { Label(s, systemImage: "exclamationmark.triangle.fill").font(.system(size: 11)).foregroundStyle(.yellow).fixedSize(horizontal: false, vertical: true) }
}

/// Zustand des Streams in der Kopfzeile
struct StreamBadge: View {
    @EnvironmentObject var app: AppState
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            if case .live(let since) = app.engine.outputs.streamer.status.state {
                Label("Stream \(SendSettings.time(since))", systemImage: "circle.fill").foregroundStyle(Look.live)
            } else { Label("Stream getrennt", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.yellow) }
        }.font(.system(size: 11).monospacedDigit()).help("Zustand deines Livestreams")
    }
}

/// Fügt Syphon- und NDI-Quellen zur Mediathek hinzu
struct InputButton: View {
    @EnvironmentObject var app: AppState
    @State private var open = false
    var body: some View {
        Button { open = true } label: { Label("Syphon oder NDI…", systemImage: "dot.radiowaves.left.and.right").frame(maxWidth: .infinity) }
            .controlSize(.small).help("Livebild aus einem anderen Programm oder aus dem Netz als Clip")
            .popover(isPresented: $open, arrowEdge: .trailing) {
                TimelineView(.periodic(from: .now, by: 1)) { _ in list }.padding(14).frame(width: 290)
            }
    }
    @ViewBuilder private var list: some View {
        let syphon = Syphon.servers(), ndi = NDI.sources()
        VStack(alignment: .leading, spacing: 8) {
            Heading("Syphon: Programme auf diesem Mac")
            if syphon.isEmpty { empty("Gerade sendet kein Programm.") }
            ForEach(syphon, id: \.self) { s in row(s.title) { add(Clip(syphon: s)) } }
            Heading("NDI®: Geräte im Netzwerk").padding(.top, 6)
            if NDI.library == nil {
                empty("Die kostenlose NDI-Laufzeit fehlt.")
                Link("NDI-Laufzeit laden", destination: NDI.download)
            } else if ndi.isEmpty { empty("Sucht…") }
            ForEach(ndi, id: \.self) { s in row(s) { add(Clip(ndi: s)) } }
        }.font(.system(size: 12))
    }
    private func empty(_ s: String) -> some View { Text(s).foregroundStyle(Look.dim) }
    private func row(_ s: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Label(s, systemImage: "plus").lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()) }.buttonStyle(.borderless)
    }
    private func add(_ c: Clip) {
        if !app.project.library.contains(where: { $0.source == c.source }) { app.project.library.append(c) }
        open = false
    }
}
