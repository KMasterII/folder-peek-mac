import AppKit

final class KeyboardOutlineView: NSOutlineView {
    var handleLeftArrow: (() -> Bool)?
    var handleRightArrow: (() -> Bool)?
    var handleUpArrow: (() -> Bool)?
    var handleDownArrow: (() -> Bool)?
    override var acceptsFirstResponder: Bool {
        false
    }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 123:
            if handleLeftArrow?() == true {
                return
            }
        case 124:
            if handleRightArrow?() == true {
                return
            }
        case 125:
            if handleDownArrow?() == true {
                return
            }
        case 126:
            if handleUpArrow?() == true {
                return
            }
        default:
            break
        }

        super.keyDown(with: event)
    }
}
