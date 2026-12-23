import AppKit
import ServiceManagement

@main
enum FolderPeekApp {
    @MainActor
    static func main() {
        DuplicateInstanceGuard.exitIfAnotherInstanceIsRunning()

        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.delegate = delegate
        application.setActivationPolicy(.accessory)
        application.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let menuController = MenuBarController()
    private let previewKeyboardBridge = HostPreviewKeyboardBridge()
    private var statusItem: NSStatusItem?
    private var statusMenu: NSMenu?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        menuController.enableLaunchAtLoginIfNeeded()
        installStatusItem()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menuController.refreshStatus()
        populate(menu)
    }

    private func installStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu(title: "文件夹预览")
        menu.autoenablesItems = false
        menu.delegate = self

        if let button = item.button {
            button.image = MenuBarIcon.makeImage()
            button.imagePosition = .imageOnly
            button.imageScaling = .scaleProportionallyDown
            button.toolTip = "文件夹预览"
            button.setAccessibilityLabel("文件夹预览")
        }

        populate(menu)
        item.menu = menu
        statusMenu = menu
        statusItem = item
    }

    private func populate(_ menu: NSMenu) {
        menu.removeAllItems()

        let enabledItem = NSMenuItem(title: "文件夹空格预览已启用", action: nil, keyEquivalent: "")
        enabledItem.image = NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: nil)
        enabledItem.isEnabled = false
        menu.addItem(enabledItem)

        let hintItem = NSMenuItem(title: "选中文件夹后按空格即可预览", action: nil, keyEquivalent: "")
        hintItem.isEnabled = false
        menu.addItem(hintItem)

        menu.addItem(.separator())

        let launchItem = NSMenuItem(
            title: "开机启动",
            action: #selector(toggleLaunchAtLogin(_:)),
            keyEquivalent: ""
        )
        launchItem.target = self
        launchItem.state = menuController.isLaunchAtLoginRegistered ? .on : .off
        launchItem.isEnabled = true
        menu.addItem(launchItem)

        let launchDetailItem = NSMenuItem(title: menuController.launchAtLoginDetail, action: nil, keyEquivalent: "")
        launchDetailItem.isEnabled = false
        menu.addItem(launchDetailItem)

        if menuController.requiresApproval {
            addActionItem("前往系统设置批准…", action: #selector(openLoginItemsSettings), to: menu)
        }

        if let statusMessage = menuController.statusMessage {
            let errorItem = NSMenuItem(title: statusMessage, action: nil, keyEquivalent: "")
            errorItem.isEnabled = false
            menu.addItem(errorItem)
        }

        menu.addItem(.separator())
        addActionItem("打开 Finder", action: #selector(openFinder), to: menu)
        addActionItem("打开登录项设置…", action: #selector(openLoginItemsSettings), to: menu)

        menu.addItem(.separator())

        let privacyItem = NSMenuItem(title: "本地只读 · 无网络访问", action: nil, keyEquivalent: "")
        privacyItem.isEnabled = false
        menu.addItem(privacyItem)

        let quitItem = NSMenuItem(title: "退出文件夹预览", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        quitItem.isEnabled = true
        menu.addItem(quitItem)
    }

    private func addActionItem(_ title: String, action: Selector, to menu: NSMenu) {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.isEnabled = true
        menu.addItem(item)
    }

    @objc
    private func toggleLaunchAtLogin(_ sender: NSMenuItem) {
        menuController.setLaunchAtLoginEnabled(!menuController.isLaunchAtLoginRegistered)
        if let statusMenu {
            populate(statusMenu)
        }
    }

    @objc
    private func openFinder() {
        menuController.openFinder()
    }

    @objc
    private func openLoginItemsSettings() {
        menuController.openLoginItemsSettings()
    }

    @objc
    private func quit() {
        NSApp.terminate(nil)
    }
}

enum MenuBarIcon {
    static func makeImage() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { _ in
            NSColor.black.setStroke()

            let folder = NSBezierPath()
            folder.lineWidth = 1.55
            folder.lineJoinStyle = .round
            folder.lineCapStyle = .round
            folder.move(to: NSPoint(x: 1.6, y: 4.0))
            folder.line(to: NSPoint(x: 1.6, y: 13.1))
            folder.curve(
                to: NSPoint(x: 3.1, y: 14.6),
                controlPoint1: NSPoint(x: 1.6, y: 14.0),
                controlPoint2: NSPoint(x: 2.2, y: 14.6)
            )
            folder.line(to: NSPoint(x: 6.0, y: 14.6))
            folder.line(to: NSPoint(x: 7.7, y: 12.8))
            folder.line(to: NSPoint(x: 14.9, y: 12.8))
            folder.curve(
                to: NSPoint(x: 16.4, y: 11.3),
                controlPoint1: NSPoint(x: 15.8, y: 12.8),
                controlPoint2: NSPoint(x: 16.4, y: 12.2)
            )
            folder.line(to: NSPoint(x: 16.4, y: 7.0))
            folder.stroke()

            let lens = NSBezierPath(ovalIn: NSRect(x: 7.1, y: 3.1, width: 6.5, height: 6.5))
            lens.lineWidth = 1.65
            lens.stroke()

            let handle = NSBezierPath()
            handle.lineWidth = 1.65
            handle.lineCapStyle = .round
            handle.move(to: NSPoint(x: 12.5, y: 4.2))
            handle.line(to: NSPoint(x: 16.2, y: 0.8))
            handle.stroke()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "文件夹预览"
        return image
    }
}

enum DuplicateInstanceGuard {
    static func exitIfAnotherInstanceIsRunning(
        bundleIdentifier: String? = Bundle.main.bundleIdentifier,
        currentPID: pid_t = ProcessInfo.processInfo.processIdentifier
    ) {
        guard let bundleIdentifier, !bundleIdentifier.isEmpty else {
            return
        }

        let hasOtherInstance = NSRunningApplication
            .runningApplications(withBundleIdentifier: bundleIdentifier)
            .contains { $0.processIdentifier != currentPID }

        if hasOtherInstance {
            Foundation.exit(0)
        }
    }
}

@MainActor
final class MenuBarController {
    private(set) var loginItemStatus: SMAppService.Status
    private(set) var statusMessage: String?

    private let loginItem = SMAppService.mainApp

    init() {
        loginItemStatus = loginItem.status
    }

    var isLaunchAtLoginRegistered: Bool {
        switch loginItemStatus {
        case .enabled, .requiresApproval:
            return true
        case .notRegistered, .notFound:
            return false
        @unknown default:
            return false
        }
    }

    var requiresApproval: Bool {
        loginItemStatus == .requiresApproval
    }

    var launchAtLoginDetail: String {
        switch loginItemStatus {
        case .enabled:
            return "开机启动已启用"
        case .requiresApproval:
            return "开机启动等待系统批准"
        case .notRegistered:
            return "开机启动未启用"
        case .notFound:
            return "当前安装位置不支持开机启动"
        @unknown default:
            return "开机启动状态未知"
        }
    }

    func enableLaunchAtLoginIfNeeded() {
        refreshStatus()
        guard loginItemStatus == .notRegistered else {
            return
        }
        setLaunchAtLoginEnabled(true)
    }

    func setLaunchAtLoginEnabled(_ enabled: Bool) {
        statusMessage = nil
        do {
            if enabled {
                try loginItem.register()
            } else {
                try loginItem.unregister()
            }
        } catch {
            statusMessage = error.localizedDescription
        }
        refreshStatus()
    }

    func refreshStatus() {
        loginItemStatus = loginItem.status
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    func openFinder() {
        NSWorkspace.shared.open(URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true))
    }
}
