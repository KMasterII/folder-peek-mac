import Carbon
import CoreFoundation
import Foundation
import OSLog

private enum PreviewKeyboardDarwinName {
    static let opened = "io.github.kmasterii.folder-peek.preview.keyboard.opened"
    static let heartbeat = "io.github.kmasterii.folder-peek.preview.keyboard.heartbeat"
    static let closed = "io.github.kmasterii.folder-peek.preview.keyboard.closed"
    static let moveUp = "io.github.kmasterii.folder-peek.preview.keyboard.move-up"
    static let moveDown = "io.github.kmasterii.folder-peek.preview.keyboard.move-down"
    static let moveLeft = "io.github.kmasterii.folder-peek.preview.keyboard.move-left"
    static let moveRight = "io.github.kmasterii.folder-peek.preview.keyboard.move-right"
}

private func hostPreviewKeyboardDarwinCallback(
    _ center: CFNotificationCenter?,
    _ observer: UnsafeMutableRawPointer?,
    _ name: CFNotificationName?,
    _ object: UnsafeRawPointer?,
    _ userInfo: CFDictionary?
) {
    guard let observer, let name else {
        return
    }
    let bridge = Unmanaged<HostPreviewKeyboardBridge>.fromOpaque(observer).takeUnretainedValue()
    let rawName = name.rawValue as String
    DispatchQueue.main.async {
        bridge.handleDarwinNotification(named: rawName)
    }
}

final class HostPreviewKeyboardBridge {
    private static let logger = Logger(subsystem: "io.github.kmasterii.folder-peek", category: "preview-keyboard")
    private static let hotKeySignature: OSType = 0x46504B59

    private struct HotKeyDefinition {
        let id: UInt32
        let keyCode: UInt32
        let darwinName: String
    }

    private let hotKeyDefinitions = [
        HotKeyDefinition(id: 1, keyCode: UInt32(kVK_UpArrow), darwinName: PreviewKeyboardDarwinName.moveUp),
        HotKeyDefinition(id: 2, keyCode: UInt32(kVK_DownArrow), darwinName: PreviewKeyboardDarwinName.moveDown),
        HotKeyDefinition(id: 3, keyCode: UInt32(kVK_LeftArrow), darwinName: PreviewKeyboardDarwinName.moveLeft),
        HotKeyDefinition(id: 4, keyCode: UInt32(kVK_RightArrow), darwinName: PreviewKeyboardDarwinName.moveRight)
    ]

    private let darwinCenter = CFNotificationCenterGetDarwinNotifyCenter()
    private var lastHeartbeat: Date?
    private var hotKeyReferences: [UInt32: EventHotKeyRef] = [:]
    private var eventHandlerReference: EventHandlerRef?
    private var expirationTimer: Timer?

    init() {
        observePreviewLifecycle()
        installCarbonEventHandler()
        expirationTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.expireInactivePreview()
        }
    }

    deinit {
        expirationTimer?.invalidate()
        unregisterHotKeys()
        if let eventHandlerReference {
            RemoveEventHandler(eventHandlerReference)
        }
    }

    fileprivate func handleDarwinNotification(named name: String) {
        switch name {
        case PreviewKeyboardDarwinName.opened, PreviewKeyboardDarwinName.heartbeat:
            lastHeartbeat = Date()
            registerHotKeysIfNeeded()
        case PreviewKeyboardDarwinName.closed:
            lastHeartbeat = nil
            unregisterHotKeys()
        default:
            break
        }
    }

    private func observePreviewLifecycle() {
        let observer = Unmanaged.passUnretained(self).toOpaque()
        for name in [
            PreviewKeyboardDarwinName.opened,
            PreviewKeyboardDarwinName.heartbeat,
            PreviewKeyboardDarwinName.closed
        ] {
            CFNotificationCenterAddObserver(
                darwinCenter,
                observer,
                hostPreviewKeyboardDarwinCallback,
                name as CFString,
                nil,
                .deliverImmediately
            )
        }
    }

    private func expireInactivePreview() {
        guard let lastHeartbeat else {
            return
        }
        if Date().timeIntervalSince(lastHeartbeat) > 2.5 {
            self.lastHeartbeat = nil
            unregisterHotKeys()
        }
    }

    private func installCarbonEventHandler() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let callback: EventHandlerUPP = { _, event, userData in
            guard let event, let userData else {
                return OSStatus(eventNotHandledErr)
            }
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            guard status == noErr else {
                return status
            }
            let bridge = Unmanaged<HostPreviewKeyboardBridge>.fromOpaque(userData).takeUnretainedValue()
            bridge.handleHotKey(id: hotKeyID.id)
            return noErr
        }

        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            1,
            &eventType,
            Unmanaged.passUnretained(self).toOpaque(),
            &eventHandlerReference
        )
        if status != noErr {
            Self.logger.error("Unable to install preview hot-key handler: \(status)")
        }
    }

    private func registerHotKeysIfNeeded() {
        guard hotKeyReferences.isEmpty else {
            return
        }

        for definition in hotKeyDefinitions {
            var reference: EventHotKeyRef?
            let identifier = EventHotKeyID(signature: Self.hotKeySignature, id: definition.id)
            let status = RegisterEventHotKey(
                definition.keyCode,
                0,
                identifier,
                GetApplicationEventTarget(),
                0,
                &reference
            )
            if status == noErr, let reference {
                hotKeyReferences[definition.id] = reference
            } else {
                Self.logger.error("Unable to register preview hot key \(definition.id): \(status)")
            }
        }
        Self.logger.info("Preview keyboard bridge active with \(self.hotKeyReferences.count) keys")
    }

    private func unregisterHotKeys() {
        guard !hotKeyReferences.isEmpty else {
            return
        }
        hotKeyReferences.values.forEach { UnregisterEventHotKey($0) }
        hotKeyReferences.removeAll()
        Self.logger.info("Preview keyboard bridge inactive")
    }

    private func handleHotKey(id: UInt32) {
        guard lastHeartbeat != nil,
              let definition = hotKeyDefinitions.first(where: { $0.id == id }) else {
            return
        }
        postDarwinNotification(named: definition.darwinName)
    }

    private func postDarwinNotification(named name: String) {
        CFNotificationCenterPostNotification(
            darwinCenter,
            CFNotificationName(rawValue: name as CFString),
            nil,
            nil,
            true
        )
    }
}
