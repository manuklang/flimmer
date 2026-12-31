import Foundation
import Metal

/// Bild von außen, das wie ein Video in einem Clip läuft
protocol LiveInput: AnyObject {
    var texture: MTLTexture? { get }
    /// Zeile 0 der Textur ist unten
    var upsideDown: Bool { get }
    /// Render-Thread: neuestes Bild holen
    func refresh()
    func close()
}

/// Syphon tauscht Bilder zwischen Programmen auf demselben Mac aus, ohne sie zu kopieren
enum Syphon {
    struct Server: Hashable { var app: String; var name: String
        var title: String { name.isEmpty ? app : app.isEmpty ? name : "\(app) – \(name)" }
    }
    static func servers() -> [Server] {
        var seen = Set<Server>()
        return SyphonInput.servers.map { Server(app: $0["app"] ?? "", name: $0["name"] ?? "") }.filter { seen.insert($0).inserted }.sorted { $0.title < $1.title }
    }

    /// Verbindet sich von selbst neu, wenn das andere Programm neu startet
    final class Receiver: LiveInput {
        private let server: Server, device: MTLDevice
        private let lock = NSLock()
        private var client: SyphonInput?
        private var closed = false, searching = false
        private var next = 0.0
        private(set) var texture: MTLTexture?
        let upsideDown = true

        init(_ s: Server, device: MTLDevice) { server = s; self.device = device }

        func refresh() {
            lock.lock(); let c = client; lock.unlock()
            if let c, c.isValid { if let t = c.currentFrame() { texture = t }; return }
            let now = ProcessInfo.processInfo.systemUptime
            lock.lock(); defer { lock.unlock() }
            guard !searching, !closed, now >= next else { return }
            next = now + 0.5
            searching = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                let new = SyphonInput(app: self.server.app, name: self.server.name, device: self.device)
                self.lock.lock()
                self.searching = false
                let old = self.client
                self.client = self.closed ? nil : new
                let unused = self.closed ? new : old
                self.lock.unlock()
                unused?.stop()
            }
        }
        func close() {
            lock.lock(); let c = client; client = nil; closed = true; lock.unlock()
            c?.stop()
        }
    }
}
