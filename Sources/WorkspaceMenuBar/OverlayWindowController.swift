import AppKit
import WorkspaceCore

final class OverlayWindowController {
    private let store: WorkspaceStore
    private let automationService: MissionControlAutomationService
    private var panels: [NSPanel] = []
    private var timer: Timer?

    init(store: WorkspaceStore, automationService: MissionControlAutomationService) {
        self.store = store
        self.automationService = automationService
    }

    func start() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        hide()
    }

    func showBriefly() {
        show()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let self, !self.automationService.isMissionControlVisible() else {
                return
            }
            self.hide()
        }
    }

    func hide() {
        panels.forEach { $0.orderOut(nil) }
        panels.removeAll()
    }

    private func tick() {
        guard store.settings.missionControlOverlayEnabled else {
            hide()
            return
        }

        if automationService.isMissionControlVisible() {
            show()
        } else {
            hide()
        }
    }

    private func show() {
        let screens = NSScreen.screens
        if panels.count != screens.count {
            hide()
            panels = screens.map(makePanel)
        }

        for (panel, screen) in zip(panels, screens) {
            let frame = overlayFrame(for: screen)
            if panel.frame != frame {
                panel.setFrame(frame, display: true)
            }
            if let contentView = panel.contentView as? OverlayContentView {
                contentView.workspaces = store.workspaces
                contentView.currentIndex = store.currentIndex
                contentView.needsDisplay = true
            }
            if !panel.isVisible {
                panel.orderFrontRegardless()
            }
        }
    }

    private func makePanel(for screen: NSScreen) -> NSPanel {
        let panel = NSPanel(
            contentRect: overlayFrame(for: screen),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.contentView = OverlayContentView(workspaces: store.workspaces, currentIndex: store.currentIndex)
        return panel
    }

    private func overlayFrame(for screen: NSScreen) -> CGRect {
        let height: CGFloat = 56
        return CGRect(
            x: screen.frame.minX + 16,
            y: screen.frame.maxY - 122,
            width: screen.frame.width - 32,
            height: height
        )
    }
}

private final class OverlayContentView: NSView {
    var workspaces: [Workspace]
    var currentIndex: Int

    init(workspaces: [Workspace], currentIndex: Int) {
        self.workspaces = workspaces
        self.currentIndex = currentIndex
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard !workspaces.isEmpty else {
            return
        }

        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let background = (isDark ? NSColor.black : NSColor.white).withAlphaComponent(0.72)
        let textColor = isDark ? NSColor.white : NSColor.black
        let mutedTextColor = textColor.withAlphaComponent(0.68)
        let gap: CGFloat = 8
        let maxItemWidth: CGFloat = 190
        let itemWidth = min(maxItemWidth, (bounds.width - gap * CGFloat(workspaces.count - 1)) / CGFloat(workspaces.count))
        let totalWidth = itemWidth * CGFloat(workspaces.count) + gap * CGFloat(workspaces.count - 1)
        var x = max(0, (bounds.width - totalWidth) / 2)

        for workspace in workspaces {
            let rect = CGRect(x: x, y: 6, width: itemWidth, height: bounds.height - 12)
            let isCurrent = workspace.index == currentIndex
            let fill = isCurrent
                ? (NSColor(hex: workspace.colorHex) ?? NSColor.controlAccentColor).withAlphaComponent(0.88)
                : background
            let stroke = isCurrent ? NSColor.white.withAlphaComponent(0.65) : textColor.withAlphaComponent(0.14)

            let path = NSBezierPath(roundedRect: rect, xRadius: 8, yRadius: 8)
            fill.setFill()
            path.fill()
            stroke.setStroke()
            path.lineWidth = 1
            path.stroke()

            let title = "\(workspace.index). \(workspace.displayName)"
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            paragraph.lineBreakMode = .byTruncatingTail
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 14, weight: isCurrent ? .semibold : .medium),
                .foregroundColor: isCurrent ? NSColor.white : mutedTextColor,
                .paragraphStyle: paragraph
            ]
            let textRect = rect.insetBy(dx: 8, dy: 13)
            title.draw(in: textRect, withAttributes: attributes)

            x += itemWidth + gap
        }
    }
}
