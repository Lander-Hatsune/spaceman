# Workspace Manager 调试报告 - 2026-05-13

## 范围

这次只做重建、安装和基础功能验证。快捷键切换暂不作为验收范围，切换动作只验证 MenuBar 菜单点击路径。

环境：

- macOS app 目标：`WorkspaceManager.app`
- 安装路径：`/Applications/WorkspaceManager.app`
- 仓库路径：`/Users/lander/Projects/workspace-mgr`
- 测试时系统检测到的用户 Space 数量：4
- Accessibility 权限：测试时 app 可用

## 构建与安装结果

执行命令：

```sh
make test
make clean && make build
make install
```

结果：

- `WorkspaceCoreUnitTests` 全部通过。
- `WorkspaceMenuBar` release 构建成功。
- `WorkspaceSwitcherHelper` release 构建成功。
- app bundle 已生成到 `build/WorkspaceManager.app`。
- app bundle 已安装到 `/Applications/WorkspaceManager.app`。
- 本地签名成功，签名身份为 `Workspace Manager Local Code Signing`。
- 安装版 app 可作为 `LSUIElement` 菜单栏进程启动。

## 运行验证

### MenuBar 可见性

安装版 app 在 Accessibility 树里能看到一个菜单栏项：

- Accessibility 描述：`Workspace Manager: B`
- 测试开始时当前 workspace：第 2 个，名称为 `B`

菜单可以正常展开，包含 workspace 切换、重命名、添加、删除、同步、Mission Control、设置和退出等菜单项。

### MenuBar 点击切换

通过 Accessibility 自动化点击 MenuBar 菜单项验证：

- 点击 `1. A` 后，系统当前 Space 变为第 1 个。
- 点击 `2. B` 后，系统当前 Space 变为第 2 个。
- 手动执行 `Resync Workspaces` 后，点击 `4. Workspace 4`，系统当前 Space 变为第 4 个。
- 再点击 `2. B`，系统当前 Space 变回第 2 个。

同时直接验证了 app bundle 内的 helper：

- `/Applications/WorkspaceManager.app/Contents/MacOS/WorkspaceSwitcherHelper 1` 退出码为 0，并切到 Space 1。
- `/Applications/WorkspaceManager.app/Contents/MacOS/WorkspaceSwitcherHelper 2` 退出码为 0，并切回 Space 2。

结论：只要 workspace 列表已经和系统 Space 数量同步，MenuBar 点击切换主路径可用。

### Settings 窗口

点击 `Settings...` 可以打开 `Workspace Manager Settings` 窗口。打开和关闭窗口后 app 进程仍正常存活。

### 本轮未测试

以下项目会修改用户的系统 Space，或超出本轮“只看 MenuBar 点击切换”的范围，因此没有执行：

- Add Workspace
- Delete Current Workspace
- 快捷键注册与快捷键切换
- Mission Control overlay 的视觉位置

## 发现的问题

### 1. MenuBar workspace 列表可能过期

观察到的状态：

- macOS 实际有 4 个用户 Space。
- Workspace Manager 持久化列表一开始只有 3 个 workspace。
- 执行 `Resync Workspaces` 前，MenuBar 菜单只显示 1-3，因此无法从菜单点击切到第 4 个 Space。
- 执行 `Resync Workspaces` 后，列表立即补齐 `4. Workspace 4`。
- 重启安装版 app 后，4 个 workspace 的列表能正确持久化。

相关代码：

- `MenuBarController.refresh()` 会在重建菜单前调用 `manager.syncCurrentWorkspaceIndex()`。
- `WorkspaceManager.syncCurrentWorkspaceIndex()` 只同步当前 index，不会对齐 `store.workspaces.count` 和系统实时 Space 数量。
- `WorkspaceManager.resyncWorkspaces()` 有数量同步逻辑，但只在手动点击 Resync 或 add/delete 后调用。

影响：

- 如果用户在 app 外部新增、删除或调整 Space，MenuBar 菜单可能一直显示旧列表，直到手动 Resync。
- 新增出来的 Space 即使 helper 能切换，MenuBar 里也没有可点击入口。

修复方案：

1. 新增一个轻量同步方法，同时同步 live snapshot 的 Space 数量和当前 index。
2. 在启动、status item 刷新、切换成功后调用该同步方法。
3. 继续使用 `WorkspaceStore.resync(spaceCount:)`，按 index 尽量保留已有名称。
4. 定时同步路径必须是被动读取，不应在 private live snapshot 不可用时自动打开 Mission Control。
5. 为 snapshot 到 store 的同步逻辑补测试或引入可注入 seam。

建议实现形态：

```swift
func syncFromLiveSnapshot() {
    guard let snapshot = missionControlService.passiveDetectedSpaceSnapshot() else {
        return
    }
    if snapshot.count != store.workspaces.count {
        store.resync(spaceCount: snapshot.count)
    }
    if (1...store.workspaces.count).contains(snapshot.currentIndex),
       snapshot.currentIndex != store.currentIndex {
        store.setCurrentIndex(snapshot.currentIndex)
    }
}
```

重点是 `passiveDetectedSpaceSnapshot()`：它只应使用 live/private configuration reader，不应触发 Mission Control UI。

### 2. MenuBar 点击切换被限制在 9 个 workspace 以内

代码观察：

- `MenuBarController` 对 workspace 菜单项设置了 `workspace.index <= 9` 的启用限制。
- 这个限制对快捷键有意义，但对 MenuBar 点击没有必要。
- helper 接受任意正整数目标 index，只要系统 live snapshot 中存在该 Space。

影响：

- 如果用户有超过 9 个 Space，菜单会显示第 10 个及之后的条目，但这些条目不可点击。

修复方案：

1. 移除 MenuBar 菜单项上的 `workspace.index <= 9` 限制。
2. 快捷键模型仍可暂时保持 1-9。
3. 增加一个菜单项启用状态检查，覆盖 workspace index 大于 9 的情况。

### 3. 当前仍会默认注册全局快捷键

代码观察：

- `AppDelegate` 总是实例化 `ShortcutManager`。
- `WorkspaceSettings.defaultShortcuts` 默认配置了 workspace 1-9、重命名、Mission Control 和 resync 快捷键。

影响：

- 即使当前阶段只要求 MenuBar 点击切换，全局快捷键仍可能触发。
- 这会干扰 MenuBar 主路径调试，也可能和用户已有快捷键冲突。

修复方案：

1. 增加显式设置，例如 `shortcutsEnabled`，当前阶段默认 `false`。
2. 只有开启该设置时才实例化 `ShortcutManager`。
3. 设置界面里的快捷键编辑区在当前阶段应禁用，或明确标记为未启用。
4. 快捷键切换作为独立轮次再恢复和测试。

### 4. Add/Delete 与 overlay 仍属于高风险自动化路径

代码观察：

- Add/Delete 依赖 Mission Control 的 Accessibility 元素标签。
- Overlay 位置依赖 Mission Control 可见状态和屏幕几何。

影响：

- 这些能力会受 macOS 版本、系统语言、显示器布局和 Mission Control UI 变化影响。

修复方案：

1. 继续保持 Accessibility 权限门禁。
2. 为 zh-CN 和 en-US 系统界面分别补手工测试清单或脚本。
3. Add/Delete 失败时暴露更具体的缺失 AX 元素信息，便于定位。
4. 在 MenuBar 切换稳定后，再单独做 add/delete 和 overlay 加固。

## 建议补丁顺序

1. 修复被动 Space 数量同步，保证 MenuBar 列表自动跟随系统 Space。
2. 允许 MenuBar 点击切换第 10 个及之后的 workspace。
3. 用显式设置 gate 全局快捷键，当前 MenuBar-only 阶段默认关闭。
4. 增加 snapshot sync 和菜单项启用状态的聚焦测试。
5. 单独做 add/delete 与 overlay 的手工验证和加固。

## 当前结论

MenuBar 点击切换在列表已同步时可用。本轮发现的主要问题不是 helper 切换失败，而是 workspace 列表和系统 Space 数量之间缺少自动同步。

## 追加：Mission Control 与菜单栏重叠问题

现象：

- 通过 MenuBar 切到另一个 workspace 后，能进入目标 workspace 的某个窗口。
- 但左上角系统菜单栏可能出现当前窗口和前台 app 不一致、菜单文字重叠的视觉状态。
- 再打开 Mission Control 时，顶部 Spaces 区域和 overlay/菜单栏层级会出现明显叠加。

判断：

- 直接用 `WorkspaceSwitcherHelper` 调用私有 `CGSManagedDisplaySetCurrentSpace` 能快速切 Space，但它绕过了 Dock/SystemUIServer 的常规 Space 切换状态机。
- 原来的窗口激活逻辑在切换后按 CGS 返回的目标 Space window id 顺序选窗口，这个顺序不一定等于当前屏幕视觉上的最前窗口，容易造成“菜单栏属于 A app，但屏幕上看到的是 B app 窗口”的混合状态。
- Mission Control overlay 使用 `.screenSaver` 级别的透明 `NSPanel`，并设置为跨 Space 显示；在 Mission Control 里它会盖在系统自己的 Spaces strip 上，放大重叠感。

已做的临时修复：

1. MenuBar 里会触发 Space/Mission Control 的动作统一延迟到菜单关闭后执行，减少菜单跟踪态和系统切换动画交叠。
2. 切换后激活窗口改为按 `CGWindowListCopyWindowInfo(.optionOnScreenOnly)` 的当前屏幕前后顺序挑选目标 Space 的最前普通窗口，再激活其 app，降低菜单栏和窗口不一致的概率。
3. 当前 MenuBar-only 阶段禁用了 Mission Control overlay 的自动启动和 `Open Mission Control` 后的 `showBriefly()`，避免高层级透明 panel 叠到 Mission Control 顶部。

进一步修复：

- MenuBar workspace 切换不再调用 `WorkspaceSwitcherHelper` / `CGSManagedDisplaySetCurrentSpace`。
- 新路径改为：打开 Mission Control，查找 Dock Accessibility 树里的 `桌面N` / `Desktop N` 按钮，并执行 `AXPress`。
- 这让 Dock/Mission Control 自己完成“退出到桌面 N”的状态切换，因此三指/四指手势、Mission Control 顶部当前桌面、CGS snapshot 三者会保持一致。
- 验证结果：从 workspace 4 切到 `A` 后，`currentIndex=1`；再打开 Mission Control，顶部高亮 `桌面1`，不再显示原 workspace 4。

仍需后续验证/加固：

- `CGSManagedDisplaySetCurrentSpace` 仍保留在 helper 内，但主 MenuBar 切换路径已不再使用它。后续可以删除 helper，或作为显式的实验性快速模式保留。
- 当前机器上直接用 Swift `CGEvent` 发 Control+左右不稳定，不能作为默认跳转实现；外部 `System Events` 也受当前前台 app/系统快捷键状态影响，不宜直接替代。
- Mission Control AX 路径依赖系统界面文案，目前覆盖了 `桌面N`、`Desktop N`、`Space N`、`空间N`。后续需要在英文系统和多显示器配置下继续验证。
