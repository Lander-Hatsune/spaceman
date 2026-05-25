import AppKit
import WorkspaceCore

final class SwitchHUDController {
    private let store: WorkspaceStore
    private let automationService: MissionControlAutomationService
    private var panel: NSPanel?
    private var dismissWorkItem: DispatchWorkItem?

    init(store: WorkspaceStore, automationService: MissionControlAutomationService) {
        self.store = store
        self.automationService = automationService
    }

    func show(name: String) {
        guard store.settings.switchHUDEnabled else { return }
        guard !automationService.isMissionControlVisible() else { return }

        dismissWorkItem?.cancel()
        dismissWorkItem = nil

        if panel == nil {
            panel = makePanel()
        }
        guard let panel else { return }

        updatePanel(panel, name: name)
        panel.alphaValue = 1
        panel.orderFrontRegardless()

        let workItem = DispatchWorkItem { [weak self] in
            self?.fadeOut()
        }
        dismissWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7, execute: workItem)
    }

    private func fadeOut() {
        guard let panel else { return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.3
            panel.animator().alphaValue = 0
        } completionHandler: {
            panel.orderOut(nil)
        }
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: .zero,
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
        return panel
    }

    private func updatePanel(_ panel: NSPanel, name: String) {
        let style = store.settings.overlayStyle
        let fontSize = store.settings.overlayFontSize
        let hudFontSize = fontSize.pointSize * 2

        let weight: NSFont.Weight = style == .textOnly ? .semibold : .medium
        let font = NSFont.systemFont(ofSize: hudFontSize, weight: weight)
        let textSize = (name as NSString).size(withAttributes: [.font: font])

        let panelWidth = textSize.width + 80
        let panelHeight = textSize.height + 32

        let screen = NSScreen.main ?? NSScreen.screens[0]
        let screenFrame = screen.frame
        let panelX = screenFrame.midX - panelWidth / 2
        let panelY = screenFrame.midY - panelHeight / 2
        let panelFrame = CGRect(x: panelX, y: panelY, width: panelWidth, height: panelHeight)
        panel.setFrame(panelFrame, display: false)

        let contentFrame = CGRect(origin: .zero, size: panelFrame.size)

        let container: NSView
        switch style {
        case .glass:
            let effectView = NSVisualEffectView(frame: contentFrame)
            effectView.material = .popover
            effectView.blendingMode = .behindWindow
            effectView.state = .active
            effectView.wantsLayer = true
            effectView.layer?.cornerRadius = panelHeight / 2
            effectView.layer?.masksToBounds = true
            effectView.alphaValue = 0.85
            container = effectView
        case .darkPill:
            let view = NSView(frame: contentFrame)
            view.wantsLayer = true
            view.layer?.backgroundColor = NSColor(white: 0.1, alpha: 0.9).cgColor
            view.layer?.cornerRadius = panelHeight / 2
            container = view
        case .textOnly:
            let view = NSView(frame: contentFrame)
            view.wantsLayer = true
            container = view
        }

        let label = NSTextField(frame: contentFrame)
        label.isEditable = false
        label.isBezeled = false
        label.drawsBackground = false
        label.alignment = .center
        label.lineBreakMode = .byTruncatingTail
        label.textColor = .white
        label.font = font
        label.stringValue = name
        label.autoresizingMask = [.width, .height]

        if style == .textOnly {
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.9)
            shadow.shadowOffset = NSSize(width: 0, height: -1)
            shadow.shadowBlurRadius = 4
            label.shadow = shadow
        }

        container.addSubview(label)
        panel.contentView = container
    }
}
