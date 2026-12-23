import AppKit

final class SystemBackgroundView: NSView {
    private let fillColor: NSColor

    init(color: NSColor, frame: NSRect = .zero) {
        fillColor = color
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) {
        nil
    }

    override var isOpaque: Bool {
        fillColor.alphaComponent == 1
    }

    override func draw(_ dirtyRect: NSRect) {
        fillColor.setFill()
        dirtyRect.fill()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}

