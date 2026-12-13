import AppKit

/// Shows toasts: stacks them at the chosen corner, queues the overflow, dismisses them on a timer (paused while
/// the pointer is over one) or on a click.
final class ToastCenter {
    private final class Entry {
        let panel: ToastPanel
        var timer: Timer?
        init(panel: ToastPanel) { self.panel = panel }
    }

    private let settings: () -> Settings
    private var visible: [Entry] = []  // newest first
    private var queue: [ToastContent] = []
    private let margin: CGFloat = 18
    private let gap: CGFloat = 10

    init(settings: @escaping () -> Settings) {
        self.settings = settings
    }

    /// Shows a batch of toasts (one sound per batch). Does nothing while muted.
    func show(_ toasts: [ToastContent], force: Bool = false) {
        guard !toasts.isEmpty else { return }
        let s = settings()
        if s.muted && !force { return }
        queue.append(contentsOf: toasts)
        if !s.sound.isEmpty {
            NSSound(named: NSSound.Name(s.sound))?.play()
        }
        pump()
    }

    func dismissAll() {
        queue.removeAll()
        for e in visible { close(e, animated: true) }
        visible.removeAll()
    }

    /// The options changed: re-place what's on screen.
    func settingsChanged() {
        pump()
        layout(animated: true)
    }

    private func pump() {
        let s = settings()
        while visible.count < max(1, s.maxVisible), !queue.isEmpty {
            present(queue.removeFirst(), s)
        }
        layout(animated: true)
    }

    private func present(_ content: ToastContent, _ s: Settings) {
        let view = ToastView(content: content)
        let panel = ToastPanel(view: view)
        let entry = Entry(panel: panel)
        view.onClick = { [weak self, weak entry] in
            guard let self, let entry else { return }
            self.dismiss(entry)
        }
        view.onHover = { [weak self, weak entry] inside in
            guard let self, let entry else { return }
            if inside {
                entry.timer?.invalidate()
                entry.timer = nil
            } else {
                self.startTimer(entry, seconds: max(3, self.settings().durationSeconds / 2))
            }
        }
        visible.insert(entry, at: 0)
        panel.alphaValue = 0
        panel.setFrame(frames()[0], display: false)
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            panel.animator().alphaValue = 1
        }
        startTimer(entry, seconds: s.durationSeconds)
    }

    private func startTimer(_ entry: Entry, seconds: Double) {
        entry.timer?.invalidate()
        entry.timer = nil
        guard seconds > 0 else { return }
        entry.timer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self, weak entry] _ in
            guard let self, let entry else { return }
            self.dismiss(entry)
        }
    }

    private func dismiss(_ entry: Entry) {
        guard let i = visible.firstIndex(where: { $0 === entry }) else { return }
        visible.remove(at: i)
        close(entry, animated: true)
        pump()
    }

    private func close(_ entry: Entry, animated: Bool) {
        entry.timer?.invalidate()
        entry.timer = nil
        let panel = entry.panel
        guard animated else { panel.orderOut(nil); return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.16
            panel.animator().alphaValue = 0
        }, completionHandler: {
            panel.orderOut(nil)
        })
    }

    /// Frames for the visible toasts, newest first: the newest sits at the chosen corner, older ones stack away
    /// from it.
    private func frames() -> [NSRect] {
        let s = settings()
        let screen = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        var out: [NSRect] = []
        var offset: CGFloat = 0
        for e in visible {
            let size = e.panel.frame.size
            let x: CGFloat
            switch s.position {
            case .topLeft, .bottomLeft: x = screen.minX + margin
            case .topRight, .bottomRight: x = screen.maxX - margin - size.width
            case .topCenter: x = screen.midX - size.width / 2
            }
            let y = s.position.isTop
                ? screen.maxY - margin - offset - size.height
                : screen.minY + margin + offset
            out.append(NSRect(origin: NSPoint(x: x.rounded(), y: y.rounded()), size: size))
            offset += size.height + gap
        }
        return out
    }

    private func layout(animated: Bool) {
        let rects = frames()
        for (e, r) in zip(visible, rects) where e.panel.frame != r {
            if animated && e.panel.isVisible {
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.18
                    e.panel.animator().setFrame(r, display: true)
                }
            } else {
                e.panel.setFrame(r, display: true)
            }
        }
    }
}
