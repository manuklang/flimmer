import Metal
import AVFoundation
import AppKit
import SwiftUI
import UniformTypeIdentifiers

extension UTType { static let flimmer = UTType(exportedAs: "de.flimmer.project", conformingTo: .json) }

@MainActor
final class AppState: ObservableObject {
    @Published var project: Project { didSet { if project != oldValue { dirty = true; push(); scheduleAutosave() } } }
    @Published var selection: CellRef? { didSet { if let s = selection { layerIndex = s.layer }; push() } }
    @Published var layerIndex = 0
    @Published var blackout = false { didSet { push() } }
    enum Screen: String, CaseIterable, Identifiable { case mix = "Mischen", wall = "LED-Wand", light = "Licht", send = "Senden"; var id: String { rawValue } }
    @Published var screen = Screen.mix
    @Published var settingsTab = SettingsTab.mix
    // Ansicht der LED-Wand: Hauptfenster und Einstellungen zeigen denselben Schnitt
    @Published var wallTab = WallScreen.Tab.data
    @Published var slice: UUID?
    @Published var warping = false
    @Published var testPattern = false { didSet { push() } }
    /// Gehört zum Rechner, nicht zum Projekt: Eine fremde Datei soll nicht ungefragt Lampen schalten
    @Published var sending = false { didSet { applyLight(); if !demo { UserDefaults.standard.set(sending, forKey: "dmx") } } }
    @Published var lightsOff = false { didSet { applyLight() } }
    @Published var useUSB = false { didSet { applyLight(); store(useUSB, "dmxUSB") } }
    @Published var usb = USBAdapter() { didSet { applyLight(); store(try? JSONEncoder().encode(usb), "dmxAdapter") } }

    // Livebild an andere Programme und ins Netz. Gehört ebenfalls zum Rechner.
    @Published var syphonOn = false { didSet {
        guard syphonOn != oldValue else { return }
        if !engine.outputs.setSyphon(syphonOn) { syphonOn = false; message = "Syphon ließ sich nicht starten." }
        store(syphonOn, "syphon"); stayAwake()
    } }
    @Published var ndiOn = false { didSet {
        guard ndiOn != oldValue else { return }
        if !engine.outputs.setNDI(ndiOn) { ndiOn = false; message = "Für NDI fehlt die kostenlose NDI-Laufzeit. Du kannst sie unter „Senden“ laden." }
        store(ndiOn, "ndi"); stayAwake()
    } }
    @Published private(set) var streaming = false
    @Published var stream = StreamSettings() { didSet {
        store(stream.server, "streamServer"); store(stream.kbps, "streamKbps"); store(stream.sound, "streamSound"); store(stream.height, "streamHeight")
        if stream.sound != oldValue.sound { applySound() }
    } }
    private var keyLoaded = false
    private var awake: NSObjectProtocol?
    @Published var directStart = UserDefaults.standard.bool(forKey: "directStart") { didSet { if !demo { UserDefaults.standard.set(directStart, forKey: "directStart") } } }
    @Published var fileURL: URL?
    @Published var message: String?
    @Published private(set) var dirty = false
    let engine: Engine
    let output: OutputController
    private var tempo = TapTempo()
    private var autosave: DispatchWorkItem?
    private let demo: Bool

    private static let autosaveURL: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Flimmer")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("Autosave.flimmer")
    }()

    init(demo: Bool) throws {
        self.demo = demo
        var p = Self.fresh()
        var note: String?
        var restored = false
        if demo {
            p.layers[0].active = 0; p.layers[1].active = 1; p.layers[2].active = 1
            p.wall.columns = 12; p.wall.rows = 2
            p.mapping.slices = p.wall.slices(outputWidth: 1920, outputHeight: 1080) ?? []
            p.mapping.enabled = true
            for i in 0..<10 {
                let c = FixtureProfile.all[i < 8 ? 1 : 5].channels
                let a = p.lighting.freeAddress(count: c.count, from: 0)
                p.lighting.fixtures.append(Fixture(name: i < 8 ? "PAR \(i + 1)" : "Moving Head \(i - 7)", channels: c, address: a.address, group: i < 8 ? i / 4 : 2))
            }
            p.lighting.groups[0].mode = .picture
            p.lighting.groups[1].mode = .rainbow
            p.lighting.groups[2].motion = .circle
        } else if let data = try? Data(contentsOf: Self.autosaveURL) {
            do { p = try Project.decode(data); restored = true } catch {
                // Defekten Stand aufheben statt überschreiben
                let keep = Self.autosaveURL.deletingPathExtension().appendingPathExtension("defekt.flimmer")
                try? FileManager.default.removeItem(at: keep)
                try? FileManager.default.moveItem(at: Self.autosaveURL, to: keep)
                note = "Der letzte Stand war nicht lesbar. Flimmer startet mit dem Startprojekt. Die alte Datei liegt hier:\n\(keep.path)"
            }
        }
        project = p
        engine = try Engine(.init(project: p, preview: nil))
        output = OutputController(engine: engine)
        message = note
        if restored {
            fileURL = UserDefaults.standard.string(forKey: "file").map { URL(fileURLWithPath: $0) }
            dirty = UserDefaults.standard.bool(forKey: "dirty")
        }
        if demo { selection = CellRef(layer: 0, column: 3) }
        push()
        engine.start()
        guard !demo else { return }
        let d = UserDefaults.standard
        if let a = d.data(forKey: "dmxAdapter").flatMap({ try? JSONDecoder().decode(USBAdapter.self, from: $0) }) { usb = a }
        useUSB = d.bool(forKey: "dmxUSB")
        sending = d.bool(forKey: "dmx")
        stream = StreamSettings(server: d.string(forKey: "streamServer") ?? "", key: "", kbps: d.object(forKey: "streamKbps") as? Int ?? 6000, sound: d.bool(forKey: "streamSound"),
                                height: Project.sizes.map(\.0).first { $0 == d.integer(forKey: "streamHeight") } ?? 1080)
        // Beobachter greifen in init nicht, deshalb erst danach einschalten
        let on = (d.bool(forKey: "syphon"), d.bool(forKey: "ndi"))
        DispatchQueue.main.async { [self] in
            if on.0 { syphonOn = true }
            if on.1, NDI.library != nil { ndiOn = true }
        }
    }

    private func store(_ v: Any?, _ key: String) { if !demo { UserDefaults.standard.set(v, forKey: key) } }
    private func applyLight() { engine.light.set(sending: sending, dark: lightsOff, usb: useUSB ? usb : nil) }

    // MARK: Stream

    /// Erst wenn der Schlüssel gebraucht wird, weil macOS dabei nach dem Schlüsselbund fragen kann
    func loadStreamKey() {
        guard !keyLoaded, !demo else { return }
        keyLoaded = true
        if stream.key.isEmpty { stream.key = KeyStore.load() }
    }
    func startStream() {
        guard !streaming else { return }
        if let p = stream.problem { message = p; return }
        if !demo { KeyStore.save(stream.key) }
        streaming = true
        engine.outputs.setStream(stream)
        applySound()
        stayAwake()
    }
    func stopStream() {
        guard streaming else { return }
        streaming = false
        engine.outputs.setStream(nil)
        applySound()
        stayAwake()
    }
    private func applySound() {
        let sound = engine.outputs.streamer.sound
        guard streaming, stream.sound else { sound.stop(); return }
        AVCaptureDevice.requestAccess(for: .audio) { ok in
            Task { @MainActor [weak self] in
                guard let self, self.streaming, self.stream.sound else { return }
                if !ok { self.stream.sound = false; self.message = "Flimmer darf den Ton nicht aufnehmen. Erlaube es unter Systemeinstellungen → Datenschutz & Sicherheit → Mikrofon." }
                else if let p = sound.listen() { self.stream.sound = false; self.message = p }
            }
        }
    }
    /// Ohne das drosselt macOS die App, sobald ihr Fenster verdeckt ist
    private func stayAwake() {
        let wanted = streaming || syphonOn || ndiOn
        if wanted, awake == nil { awake = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: "Livebild wird gesendet") }
        if !wanted, let a = awake { ProcessInfo.processInfo.endActivity(a); awake = nil }
    }

    private func push() { engine.update(.init(project: project, preview: selection, blackout: blackout, testPattern: testPattern)) }

    // MARK: Clips

    var selectedClip: Clip? { selection.flatMap { project[$0] } }

    func isLive(_ r: CellRef) -> Bool { project.layers[r.layer].active == r.column && project[r] != nil }

    func select(_ r: CellRef) {
        guard project[r] != nil else { layerIndex = r.layer; return }
        selection = r
        if directStart { launch(r) }
    }

    func launch(_ r: CellRef) {
        guard let clip = project[r] else { return }
        if clip.source.isMissing {
            message = "„\(clip.name)“ wurde nicht gefunden:\n\(clip.source.path ?? "")\n\nWähle die Datei rechts unter „Datei suchen“ neu aus."
            return
        }
        project.layers[r.layer].active = r.column
    }
    func launchSelection() { if let s = selection { launch(s) } }
    func launchColumn(_ c: Int) {
        for l in project.layers.indices where project.layers[l].clips[c] != nil { launch(CellRef(layer: l, column: c)) }
    }
    func stop(_ layer: Int) { project.layers[layer].active = nil }

    func put(_ clip: Clip, at r: CellRef) {
        project[r] = clip.copy()
        selection = r
    }
    func remove(_ r: CellRef) {
        if project.layers[r.layer].active == r.column { project.layers[r.layer].active = nil }
        project[r] = nil
        if selection == r { selection = nil }
    }
    func move(_ from: CellRef, to: CellRef) {
        guard from != to, let clip = project[from] else { return }
        var p = project
        let other = p[to]
        p[from] = other
        p[to] = clip
        // Was auf Sendung ist, bleibt auf Sendung – nur an neuer Stelle
        if from.layer == to.layer {
            let active = p.layers[from.layer].active
            if active == from.column { p.layers[from.layer].active = to.column }
            else if active == to.column { p.layers[from.layer].active = from.column }
        } else {
            if p.layers[from.layer].active == from.column { p.layers[from.layer].active = nil }
            if p.layers[to.layer].active == to.column { p.layers[to.layer].active = nil }
        }
        project = p
        selection = to
    }

    // MARK: Mediathek

    /// Nimmt Dateien auf und meldet, was nicht unterstützt wird
    @discardableResult
    func importFiles(_ urls: [URL]) -> [Clip] {
        var clips: [Clip] = [], refused: [String] = []
        for u in urls {
            guard let c = Clip(file: u) else { refused.append(u.lastPathComponent); continue }
            clips.append(c)
            if !project.library.contains(where: { $0.source == c.source }) { project.library.append(c) }
        }
        if !refused.isEmpty {
            message = "Nicht unterstützt: \(refused.joined(separator: ", "))\n\nMöglich sind Videos (MOV, MP4, M4V) und Bilder (PNG, JPG, HEIC, TIFF, GIF, BMP, WebP)."
        }
        return clips
    }
    func pickFiles(images: Bool = false, multiple: Bool = true) -> [URL] {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = multiple
        panel.allowedContentTypes = images ? [.image] : [.image, .mpeg4Movie, .quickTimeMovie, .appleProtectedMPEG4Video, UTType(filenameExtension: "m4v")].compactMap { $0 }
        return panel.runModal() == .OK ? panel.urls : []
    }
    func pickLogo() {
        guard let url = pickFiles(images: true, multiple: false).first, var c = importFiles([url]).first else { return }
        c.params.motion = .float
        c.params.scale = 0.6
        let l = Project.layerCount - 1
        guard let col = project.layers[l].clips.firstIndex(where: { $0 == nil }) else {
            message = "Ebene \(l + 1) ist voll. Das Logo liegt in der Mediathek; ziehe es auf ein freies Feld."
            return
        }
        put(c, at: CellRef(layer: l, column: col))
    }
    func relink(_ r: CellRef) {
        guard let clip = project[r], let url = pickFiles(images: clip.source.isImage, multiple: false).first else { return }
        guard let s = Source(file: url) else { importFiles([url]); return }
        // Alle Clips mit derselben Datei mitnehmen
        var p = project
        for l in p.layers.indices { for c in 0..<Layer.columns where p.layers[l].clips[c]?.source == clip.source { p.layers[l].clips[c]!.source = s } }
        for i in p.library.indices where p.library[i].source == clip.source { p.library[i].source = s }
        project = p
    }

    /// Inhalt eines Drag & Drop: „gen:fire“, „lib:<UUID>“, „cell:1:4“ oder Dateien
    func drop(_ providers: [NSItemProvider], at cell: CellRef?) -> Bool {
        let files = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        if !files.isEmpty {
            Task {
                var urls: [URL] = []
                for f in files {
                    let url: URL? = await withCheckedContinuation { done in _ = f.loadObject(ofClass: URL.self) { u, _ in done.resume(returning: u) } }
                    if let url { urls.append(url) }
                }
                let clips = importFiles(urls)
                guard let cell else { return }
                for (i, c) in clips.enumerated() where cell.column + i < Layer.columns {
                    let r = CellRef(layer: cell.layer, column: cell.column + i)
                    // Weitere Dateien füllen nur freie Felder
                    if i == 0 || project[r] == nil { put(c, at: r) }
                }
            }
            return true
        }
        guard let cell, let text = providers.first(where: { $0.canLoadObject(ofClass: String.self) }) else { return false }
        _ = text.loadObject(ofClass: String.self) { s, _ in
            guard let s else { return }
            Task { @MainActor in self.drop(token: s, at: cell) }
        }
        return true
    }
    private func drop(token: String, at cell: CellRef) {
        let parts = token.split(separator: ":").map(String.init)
        guard parts.count >= 2 else { return }
        switch parts[0] {
        case "gen": if let g = Generator(rawValue: parts[1]) { put(Clip(g), at: cell) }
        case "lib": if let c = project.library.first(where: { $0.id.uuidString == parts[1] }) { put(c, at: cell) }
        case "cell":
            if parts.count == 3, let l = Int(parts[1]), let c = Int(parts[2]), project.layers.indices.contains(l), (0..<Layer.columns).contains(c) {
                move(CellRef(layer: l, column: c), to: cell)
            }
        default: break
        }
    }

    // MARK: Tempo

    func tap() {
        engine.resetBeat()
        if let bpm = tempo.tap(at: ProcessInfo.processInfo.systemUptime) { project.bpm = bpm }
    }

    // MARK: Projektdateien

    var title: String { (fileURL?.deletingPathExtension().lastPathComponent ?? "Unbenannt") + (dirty ? " – bearbeitet" : "") }

    private func mayReplace() -> Bool {
        guard dirty else { return true }
        let a = NSAlert()
        a.messageText = "Änderungen sichern?"
        a.informativeText = "Das aktuelle Projekt hat ungesicherte Änderungen. Ohne Sichern gehen sie verloren."
        a.addButton(withTitle: "Sichern")
        a.addButton(withTitle: "Abbrechen")
        a.addButton(withTitle: "Nicht sichern")
        switch a.runModal() {
        case .alertFirstButtonReturn: return save()
        case .alertThirdButtonReturn: return true
        default: return false
        }
    }
    private func replace(_ p: Project, url: URL?) {
        selection = nil
        project = p
        fileURL = url
        dirty = false
        writeAutosave()
    }
    func new() { if mayReplace() { replace(Self.fresh(), url: nil) } }
    /// Startprojekt, in 4K auf Macs mit Apple-Chip
    private static func fresh() -> Project {
        var p = Project.starter()
        if MTLCreateSystemDefaultDevice()?.supportsFamily(.apple7) == true { p.height = 2160 }
        return p
    }
    func openPanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.flimmer]
        if panel.runModal() == .OK, let u = panel.url { open(u) }
    }
    func open(_ url: URL) {
        do {
            let p = try Project.decode(Data(contentsOf: url))
            if mayReplace() { replace(p, url: url) }
        } catch { message = "„\(url.lastPathComponent)“ ließ sich nicht öffnen.\n\n\(error.localizedDescription)" }
    }
    @discardableResult
    func save(as newName: Bool = false) -> Bool {
        var target = newName ? nil : fileURL
        if target == nil {
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.flimmer]
            panel.nameFieldStringValue = fileURL?.lastPathComponent ?? "Mein Set.flimmer"
            guard panel.runModal() == .OK else { return false }
            target = panel.url
        }
        guard let target else { return false }
        do {
            try project.encoded().write(to: target, options: .atomic)
            fileURL = target
            dirty = false
            writeAutosave()
            return true
        } catch {
            message = "Sichern fehlgeschlagen.\n\n\(error.localizedDescription)"
            return false
        }
    }
    private func scheduleAutosave() {
        autosave?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.writeAutosave() }
        autosave = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: w)
    }
    func writeAutosave() {
        guard !demo else { return }
        do { try project.encoded().write(to: Self.autosaveURL, options: .atomic) } catch { NSLog("Flimmer: Autosave: \(error)") }
        UserDefaults.standard.set(fileURL?.path, forKey: "file")
        UserDefaults.standard.set(dirty, forKey: "dirty")
    }
}
