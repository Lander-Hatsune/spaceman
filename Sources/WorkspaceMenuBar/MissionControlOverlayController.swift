import AppKit
import WorkspaceCore

final class MissionControlOverlayController {
    private let store: WorkspaceStore
    private let automationService: MissionControlAutomationService
    private var panels: [Int: NSPanel] = [:]
    private var timer: Timer?
    private var wasVisible = false
    private var appliedStyle: OverlayStyle?
    private var appliedFontSize: OverlayFontSize?

    init(store: WorkspaceStore, automationService: MissionControlAutomationService) {
        self.store = store
        self.automationService = automationService
    }

    func start() {
        timer?.invalidate()
        let t = Timer(timeInterval: 0.15, repeats: true) { [weak self] _ in
            self?.tick()
        }
        timer = t
        RunLoop.main.add(t, forMode: .common)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        hideOverlays()
    }

    private func tick() {
        let visible = automationService.isMissionControlVisible()
        if visible {
            updateOverlays()
        } else if wasVisible {
            hideOverlays()
        }
        wasVisible = visible
    }

    private func updateOverlays() {
        guard store.settings.overlayEnabled else {
            if !panels.isEmpty { hideOverlays() }
            return
        }

        let style = store.settings.overlayStyle
        let fontSize = store.settings.overlayFontSize

        if style != appliedStyle || fontSize != appliedFontSize {
            hideOverlays()
            appliedStyle = style
            appliedFontSize = fontSize
        }

        let labelFrames = automationService.desktopLabelFrames()
        guard !labelFrames.isEmpty else { return }

        let mainScreen = NSScreen.screens.first!
        let mainScreenHeight = mainScreen.frame.height
        var seenIndices = Set<Int>()

        for entry in labelFrames {
            seenIndices.insert(entry.index)

            guard entry.frame.height > 30 else {
                panels[entry.index]?.orderOut(nil)
                continue
            }

            let workspace = store.workspace(for: entry.index)
            let name = workspace?.displayName ?? Workspace.defaultName(for: entry.index)

            let textFrame = textLabelFrame(from: entry.frame, fontSize: fontSize)

            let appKitFrame = CGRect(
                x: textFrame.origin.x,
                y: mainScreenHeight - textFrame.origin.y - textFrame.height,
                width: textFrame.width,
                height: textFrame.height
            )

            if let panel = panels[entry.index] {
                panel.setFrame(appKitFrame, display: false)
                updateLabel(in: panel, text: name)
                if !panel.isVisible {
                    panel.orderFrontRegardless()
                }
            } else {
                let panel = makePanel(frame: appKitFrame, text: name, style: style, fontSize: fontSize)
                panels[entry.index] = panel
                panel.orderFrontRegardless()
            }
        }

        for index in panels.keys where !seenIndices.contains(index) {
            panels[index]?.orderOut(nil)
            panels.removeValue(forKey: index)
        }
    }

    private func textLabelFrame(from buttonFrame: CGRect, fontSize: OverlayFontSize) -> CGRect {
        let textHeight = fontSize.panelHeight
        let width = max(buttonFrame.width, 80)
        let xOffset = (width - buttonFrame.width) / 2
        return CGRect(
            x: buttonFrame.origin.x - xOffset,
            y: buttonFrame.origin.y + buttonFrame.height,
            width: width,
            height: textHeight
        )
    }

    private func hideOverlays() {
        for panel in panels.values {
            panel.orderOut(nil)
        }
        panels.removeAll()
    }

    private func makePanel(frame: CGRect, text: String, style: OverlayStyle, fontSize: OverlayFontSize) -> NSPanel {
        let panel = NSPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false

        let contentFrame = CGRect(origin: .zero, size: frame.size)

        let container: NSView
        switch style {
        case .glass:
            let effectView = NSVisualEffectView(frame: contentFrame)
            effectView.material = .popover
            effectView.blendingMode = .behindWindow
            effectView.state = .active
            effectView.wantsLayer = true
            effectView.layer?.cornerRadius = 4
            effectView.layer?.masksToBounds = true
            effectView.alphaValue = 0.75
            container = effectView
        case .darkPill:
            let view = NSView(frame: contentFrame)
            view.wantsLayer = true
            view.layer?.backgroundColor = NSColor(white: 0.1, alpha: 0.95).cgColor
            view.layer?.cornerRadius = 4
            container = view
        case .textOnly:
            let view = NSView(frame: contentFrame)
            view.wantsLayer = true
            container = view
        }

        let label = VerticallyCenteredTextField(frame: contentFrame)
        label.isEditable = false
        label.isBezeled = false
        label.drawsBackground = false
        label.alignment = .center
        label.lineBreakMode = .byTruncatingTail
        label.textColor = .white
        label.stringValue = text
        label.autoresizingMask = [.width, .height]

        switch style {
        case .textOnly:
            label.font = .systemFont(ofSize: fontSize.pointSize, weight: .semibold)
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.9)
            shadow.shadowOffset = NSSize(width: 0, height: -1)
            shadow.shadowBlurRadius = 3
            label.shadow = shadow
        case .darkPill, .glass:
            label.font = .systemFont(ofSize: fontSize.pointSize, weight: .medium)
        }

        container.addSubview(label)
        panel.contentView = container

        return panel
    }

    private func updateLabel(in panel: NSPanel, text: String) {
        guard let container = panel.contentView,
              let label = container.subviews.first as? NSTextField else {
            return
        }
        if label.stringValue != text {
            label.stringValue = text
        }
    }
}

private final class VerticallyCenteredTextFieldCell: NSTextFieldCell {
    override func titleRect(forBounds rect: NSRect) -> NSRect {
        var titleRect = super.titleRect(forBounds: rect)
        let textSize = attributedStringValue.boundingRect(
            with: NSSize(width: titleRect.width, height: .greatestFiniteMagnitude),
            options: .usesLineFragmentOrigin
        ).size
        titleRect.origin.y = rect.origin.y + (rect.height - textSize.height) / 2
        titleRect.size.height = textSize.height
        return titleRect
    }

    override func drawInterior(withFrame cellFrame: NSRect, in controlView: NSView) {
        super.drawInterior(withFrame: titleRect(forBounds: cellFrame), in: controlView)
    }
}

private final class VerticallyCenteredTextField: NSTextField {
    override class var cellClass: AnyClass? {
        get { VerticallyCenteredTextFieldCell.self }
        set {}
    }
}
