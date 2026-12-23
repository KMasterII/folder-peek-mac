import CoreFoundation
import Foundation

private enum PreviewKeyboardDarwinName {
    static let opened = "io.github.kmasterii.folder-peek.preview.keyboard.opened"
    static let heartbeat = "io.github.kmasterii.folder-peek.preview.keyboard.heartbeat"
    static let closed = "io.github.kmasterii.folder-peek.preview.keyboard.closed"
    static let moveUp = "io.github.kmasterii.folder-peek.preview.keyboard.move-up"
    static let moveDown = "io.github.kmasterii.folder-peek.preview.keyboard.move-down"
    static let moveLeft = "io.github.kmasterii.folder-peek.preview.keyboard.move-left"
    static let moveRight = "io.github.kmasterii.folder-peek.preview.keyboard.move-right"
}

private func previewKeyboardDarwinCallback(
    _ center: CFNotificationCenter?,
    _ observer: UnsafeMutableRawPointer?,
    _ name: CFNotificationName?,
    _ object: UnsafeRawPointer?,
    _ userInfo: CFDictionary?
) {
    guard let observer, let name else {
        return
    }
    let hub = Unmanaged<PreviewKeyboardDarwinHub>.fromOpaque(observer).takeUnretainedValue()
    let rawName = name.rawValue as String
    DispatchQueue.main.async {
        MainActor.assumeIsolated {
            hub.handleCommand(named: rawName)
        }
    }
}

@MainActor
private final class PreviewKeyboardDarwinHub {
    static let shared = PreviewKeyboardDarwinHub()

    weak var activeSession: PreviewKeyboardSession?
    private let darwinCenter = CFNotificationCenterGetDarwinNotifyCenter()

    private init() {
        let observer = Unmanaged.passUnretained(self).toOpaque()
        for name in [
            PreviewKeyboardDarwinName.moveUp,
            PreviewKeyboardDarwinName.moveDown,
            PreviewKeyboardDarwinName.moveLeft,
            PreviewKeyboardDarwinName.moveRight
        ] {
            CFNotificationCenterAddObserver(
                darwinCenter,
                observer,
                previewKeyboardDarwinCallback,
                name as CFString,
                nil,
                .deliverImmediately
            )
        }
    }

    func activate(_ session: PreviewKeyboardSession) {
        activeSession = session
    }

    func deactivate(_ session: PreviewKeyboardSession) {
        if activeSession === session {
            activeSession = nil
        }
    }

    fileprivate func handleCommand(named name: String) {
        guard let activeSession, activeSession.isActive else {
            return
        }
        switch name {
        case PreviewKeyboardDarwinName.moveUp:
            activeSession.moveUp?()
        case PreviewKeyboardDarwinName.moveDown:
            activeSession.moveDown?()
        case PreviewKeyboardDarwinName.moveLeft:
            activeSession.moveLeft?()
        case PreviewKeyboardDarwinName.moveRight:
            activeSession.moveRight?()
        default:
            break
        }
    }
}

@MainActor
final class PreviewKeyboardSession {
    var moveUp: (() -> Void)?
    var moveDown: (() -> Void)?
    var moveLeft: (() -> Void)?
    var moveRight: (() -> Void)?

    private let darwinCenter = CFNotificationCenterGetDarwinNotifyCenter()
    private var heartbeatTimer: Timer?
    private(set) var isActive = false

    deinit {
        heartbeatTimer?.invalidate()
    }

    func start() {
        guard !isActive else {
            return
        }
        isActive = true
        PreviewKeyboardDarwinHub.shared.activate(self)
        post(PreviewKeyboardDarwinName.opened)
        heartbeatTimer = Timer.scheduledTimer(withTimeInterval: 0.75, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.post(PreviewKeyboardDarwinName.heartbeat)
            }
        }
    }

    func stop() {
        guard isActive else {
            return
        }
        isActive = false
        heartbeatTimer?.invalidate()
        heartbeatTimer = nil
        PreviewKeyboardDarwinHub.shared.deactivate(self)
        post(PreviewKeyboardDarwinName.closed)
    }

    private func post(_ name: String) {
        CFNotificationCenterPostNotification(
            darwinCenter,
            CFNotificationName(rawValue: name as CFString),
            nil,
            nil,
            true
        )
    }
}
