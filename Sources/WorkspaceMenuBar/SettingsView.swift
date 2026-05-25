import AppKit
import SwiftUI
import WorkspaceCore

struct SettingsView: View {
    @ObservedObject var store: WorkspaceStore
    @ObservedObject var permissionManager: AccessibilityPermissionManager
    let manager: WorkspaceManager

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                Divider()
                workspaceList
                Divider()
                displaySettings
                Divider()
                shortcutSettings
                Divider()
                permissionSection
            }
            .padding(20)
        }
        .frame(minWidth: 680, minHeight: 400)
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Spaceman")
                    .font(.title2.weight(.semibold))
                Text("Custom names for macOS Spaces")
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Resync") {
                manager.resyncWorkspaces()
            }
            .disabled(!permissionManager.isTrusted)
        }
    }

    private var workspaceList: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Workspaces")
                .font(.headline)

            List {
                ForEach(store.workspaces) { workspace in
                    WorkspaceRow(store: store, workspaceID: workspace.id)
                }
            }
            .frame(minHeight: 210)
        }
    }

    private var displaySettings: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Display")
                .font(.headline)

            Picker("Menu-bar title", selection: settingsBinding(\.titleStyle)) {
                ForEach(MenuBarTitleStyle.allCases) { style in
                    Text(style.label).tag(style)
                }
            }
            .pickerStyle(.segmented)

            Divider()

            Text("Mission Control Overlay")
                .font(.headline)

            Toggle("Show workspace name overlays", isOn: settingsBinding(\.overlayEnabled))

            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Style")
                        .foregroundStyle(.secondary)
                    Picker("Style", selection: settingsBinding(\.overlayStyle)) {
                        ForEach(OverlayStyle.allCases) { style in
                            Text(style.label).tag(style)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Font size")
                        .foregroundStyle(.secondary)
                    Picker("Font size", selection: settingsBinding(\.overlayFontSize)) {
                        ForEach(OverlayFontSize.allCases) { size in
                            Text(size.label).tag(size)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
            }

            Divider()

            Text("Switch HUD")
                .font(.headline)

            Toggle("Show workspace name on switch", isOn: settingsBinding(\.switchHUDEnabled))

            Divider()

            Text("Switching")
                .font(.headline)

            Picker("Strategy", selection: settingsBinding(\.switchingStrategy)) {
                ForEach(SwitchingStrategy.allCases) { strategy in
                    Text(strategy.label).tag(strategy)
                }
            }
            .pickerStyle(.radioGroup)

            Text(store.settings.switchingStrategy.hint)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var shortcutSettings: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Keyboard Shortcuts")
                .font(.headline)

            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                ForEach(ShortcutAction.allCases) { action in
                    GridRow {
                        Text(action.label)
                            .foregroundStyle(.secondary)
                        TextField("control+option+1", text: shortcutBinding(for: action))
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 180)
                    }
                }
            }
        }
    }

    private var permissionSection: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Accessibility Permission")
                    .font(.headline)
                Text(permissionManager.isTrusted ? "Enabled" : "Required for switching, resync, add/delete, overlays, and shortcuts.")
                    .foregroundStyle(permissionManager.isTrusted ? .green : .secondary)
            }
            Spacer()
            Button("Refresh") {
                _ = permissionManager.refresh()
            }
            Button("Open System Settings") {
                permissionManager.openAccessibilitySettings()
            }
        }
    }

    private func settingsBinding<Value>(_ keyPath: WritableKeyPath<WorkspaceSettings, Value>) -> Binding<Value> {
        Binding(
            get: { store.settings[keyPath: keyPath] },
            set: { value in
                var settings = store.settings
                settings[keyPath: keyPath] = value
                store.updateSettings(settings)
            }
        )
    }

    private func shortcutBinding(for action: ShortcutAction) -> Binding<String> {
        Binding(
            get: { store.settings.shortcuts[action] ?? "" },
            set: { store.updateShortcut(action: action, shortcut: $0) }
        )
    }
}

private struct WorkspaceRow: View {
    @ObservedObject var store: WorkspaceStore
    let workspaceID: UUID

    var body: some View {
        if let workspace = currentWorkspace {
            HStack(spacing: 10) {
                Text("\(workspace.index)")
                    .font(.system(.body, design: .monospaced).weight(.semibold))
                    .frame(width: 28, alignment: .trailing)

                TextField("Name", text: nameBinding)
                    .textFieldStyle(.roundedBorder)
            }
            .padding(.vertical, 3)
        }
    }

    private var currentWorkspace: Workspace? {
        store.workspaces.first { $0.id == workspaceID }
    }

    private var nameBinding: Binding<String> {
        Binding(
            get: { currentWorkspace?.name ?? "" },
            set: { newValue in update { $0.name = newValue } }
        )
    }

    private func update(_ mutate: (inout Workspace) -> Void) {
        guard var workspace = currentWorkspace else {
            return
        }
        mutate(&workspace)
        store.updateWorkspace(workspace)
    }
}
