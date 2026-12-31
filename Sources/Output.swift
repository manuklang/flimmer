import AppKit
import SwiftUI

/// NSView mit Metal-Fläche. In den Monitoren malt die Maus Rauch.
final class MetalView: NSView {
    private let surface: Surface
    private let engine: Engine
    private let paints: Bool
    private var lastPoint: SIMD2<Float>?
    private var observer: NSObjectProtocol?

    init(_ kind: Surface.Kind, engine: Engine, paints: Bool) {
        surface = Surface(kind, device: engine.gpu.device)
        self.engine = engine
        self.paints = paints
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
    }
    required init?(coder: NSCoder) { fatalError() }

    override func makeBackingLayer() -> CALayer { surface.layer }

    override func viewWillMove(toWindow w: NSWindow?) {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        surface.visible = false
        engine.detach(surface)
    }
    override func viewDidMoveToWindow() {
        guard let window else { return }
        observer = NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
            self?.updateVisibility()
        }
        engine.attach(surface)
        resize()
        updateVisibility()
    }
    private func updateVisibility() { surface.visible = (window?.occlusionState.contains(.visible) ?? false) && bounds.width > 1 }
    private func resize() {
        let k = window?.backingScaleFactor ?? 2
        surface.layer.contentsScale = k
        surface.layer.drawableSize = CGSize(width: max(1, bounds.width * k), height: max(1, bounds.height * k))
        updateVisibility()
    }
    override func setFrameSize(_ s: NSSize) { super.setFrameSize(s); resize() }
    override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); resize() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    private func point(_ e: NSEvent) -> SIMD2<Float> {
        let p = convert(e.locationInWindow, from: nil)
        return SIMD2(Float(p.x / max(1, bounds.width)), Float(1 - p.y / max(1, bounds.height)))
    }
    override func mouseDown(with e: NSEvent) { lastPoint = point(e) }
    override func mouseDragged(with e: NSEvent) {
        guard paints, let l = lastPoint else { return }
        let p = point(e)
        lastPoint = p
        engine.add(Stroke(at: p, delta: p - l, live: surface.kind == .live))
    }
    override func mouseUp(with e: NSEvent) { lastPoint = nil }
}

struct MonitorView: NSViewRepresentable {
    let kind: Surface.Kind
    let engine: Engine
    func makeNSView(context: Context) -> MetalView { MetalView(kind, engine: engine, paints: true) }
    func updateNSView(_ v: MetalView, context: Context) {}
}

private final class OutputWindow: NSWindow {
    var onEscape: () -> Void = {}
    override var canBecomeKey: Bool { true }
    override func keyDown(with e: NSEvent) { if e.keyCode == 53 { onEscape() } else { super.keyDown(with: e) } }
}

/// Randlose Vollbild-Ausgabe auf einem gewählten Bildschirm
@MainActor
final class OutputController: ObservableObject {
    struct Screen: Identifiable, Equatable { let id: CGDirectDisplayID; let name: String; let width: Int; let height: Int; let isMain: Bool
        var size: String { "\(width) × \(height)" }
    }
    var activeScreen: Screen? { screens.first { $0.id == active } }
    @Published private(set) var screens: [Screen] = []
    @Published private(set) var active: CGDirectDisplayID?
    private let engine: Engine
    private var window: OutputWindow?
    private var awake: NSObjectProtocol?

    init(engine: Engine) {
        self.engine = engine
        refresh()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    private static func id(_ s: NSScreen) -> CGDirectDisplayID {
        (s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }
    private func refresh() {
        screens = NSScreen.screens.enumerated().map { i, s in
            Screen(id: Self.id(s), name: s.localizedName,
                   width: Int(s.frame.width * s.backingScaleFactor), height: Int(s.frame.height * s.backingScaleFactor), isMain: i == 0)
        }
        guard let active else { return }
        if let s = NSScreen.screens.first(where: { Self.id($0) == active }) { window?.setFrame(s.frame, display: true) } else { close() }
    }

    /// Bevorzugt einen zweiten Bildschirm
    func toggle() {
        if active != nil { close() } else if let s = screens.first(where: { !$0.isMain }) ?? screens.first { open(s.id) }
    }

    func open(_ id: CGDirectDisplayID) {
        close()
        guard let screen = NSScreen.screens.first(where: { Self.id($0) == id }) else { return }
        let w = OutputWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.backgroundColor = .black
        w.level = .screenSaver
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        w.onEscape = { [weak self] in self?.close() }
        let box = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        let view = MetalView(.output, engine: engine, paints: false)
        view.frame = box.bounds
        view.autoresizingMask = [.width, .height]
        box.addSubview(view)
        w.contentView = box
        w.setFrame(screen.frame, display: true)
        if screen == NSScreen.screens.first { w.makeKeyAndOrderFront(nil) } else { w.orderFrontRegardless() }
        window = w
        active = id
        awake = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleDisplaySleepDisabled], reason: "Live-Ausgabe")
    }

    func close() {
        window?.orderOut(nil)
        window?.contentView = nil
        window = nil
        active = nil
        if let awake { ProcessInfo.processInfo.endActivity(awake) }
        awake = nil
    }
}
