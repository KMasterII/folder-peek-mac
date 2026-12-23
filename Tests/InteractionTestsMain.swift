import AppKit
import Foundation

private enum InteractionTestFailure: Error, CustomStringConvertible {
    case failed(String)

    var description: String {
        switch self {
        case .failed(let message):
            return message
        }
    }
}

private func expect(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    guard condition() else {
        throw InteractionTestFailure.failed(message)
    }
}

private func waitUntil(timeout: TimeInterval = 3, condition: () -> Bool) -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if condition() {
            return true
        }
        RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.03))
    }
    return condition()
}

private func findOutlineView(in view: NSView) -> KeyboardOutlineView? {
    if let outlineView = view as? KeyboardOutlineView {
        return outlineView
    }
    for child in view.subviews {
        if let outlineView = findOutlineView(in: child) {
            return outlineView
        }
    }
    return nil
}

private func findDetailPane(in view: NSView) -> DetailPaneView? {
    if let detailPane = view as? DetailPaneView {
        return detailPane
    }
    for child in view.subviews {
        if let detailPane = findDetailPane(in: child) {
            return detailPane
        }
    }
    return nil
}

@main
enum InteractionTestsMain {
    static func main() throws {
        let fileManager = FileManager.default
        let root = fileManager.temporaryDirectory
            .appendingPathComponent("folder-peek-interaction-tests-\(UUID().uuidString)", isDirectory: true)
        let childFolder = root.appendingPathComponent("A Folder", isDirectory: true)
        try fileManager.createDirectory(at: childFolder, withIntermediateDirectories: true)
        try Data("nested".utf8).write(to: childFolder.appendingPathComponent("nested.txt"))
        try Data("root".utf8).write(to: root.appendingPathComponent("b.txt"))
        defer { try? fileManager.removeItem(at: root) }

        _ = NSApplication.shared
        let controller = PreviewViewController()
        controller.loadView()

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 820, height: 560),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = controller
        window.makeKeyAndOrderFront(nil)

        var completed = false
        controller.preparePreviewOfFile(at: root) { _ in
            completed = true
        }
        try expect(waitUntil { completed }, "文件夹预览未完成加载")

        guard let outlineView = findOutlineView(in: controller.view) else {
            throw InteractionTestFailure.failed("没有找到内容树")
        }
        guard let detailPane = findDetailPane(in: controller.view) else {
            throw InteractionTestFailure.failed("没有找到内容预览区域")
        }
        try expect(!outlineView.acceptsFirstResponder, "Quick Look 内容树不能声明第一响应者")
        try expect(outlineView.selectedRow == 0, "加载后应选中第一项")
        try expect(!detailPane.hasContentPreview, "选中文件夹时不应显示文件内容预览")

        guard let firstCell = outlineView.view(atColumn: 0, row: 0, makeIfNecessary: true) as? NSTableCellView else {
            throw InteractionTestFailure.failed("无法读取第一行名称单元格")
        }
        try expect(firstCell.imageView?.image != nil, "名称列应显示文件或文件夹图标")

        try expect(outlineView.handleRightArrow?() == true, "右方向键处理器不可用")
        try expect(waitUntil { outlineView.numberOfRows == 3 }, "右方向键没有展开文件夹")

        try expect(outlineView.handleRightArrow?() == true, "右方向键处理器不可用")
        try expect(outlineView.selectedRow == 1, "再次按右方向键应进入第一个子项")

        try expect(outlineView.handleLeftArrow?() == true, "左方向键处理器不可用")
        try expect(outlineView.selectedRow == 0, "左方向键应返回父文件夹")

        try expect(outlineView.handleLeftArrow?() == true, "左方向键处理器不可用")
        try expect(waitUntil { outlineView.numberOfRows == 2 }, "再次按左方向键应收起文件夹")

        try expect(outlineView.handleDownArrow?() == true, "下方向键处理器不可用")
        try expect(outlineView.selectedRow == 1, "下方向键应移动到下一项")
        try expect(
            detailPane.representedURL?.standardizedFileURL == root.appendingPathComponent("b.txt").standardizedFileURL,
            "内容区域应预览当前选中的文件"
        )
        try expect(waitUntil(timeout: 8) { detailPane.hasContentPreview }, "系统未生成所选文件的内容预览")
        try expect(outlineView.handleUpArrow?() == true, "上方向键处理器不可用")
        try expect(outlineView.selectedRow == 0, "上方向键应移动到上一项")
        try expect(!detailPane.hasContentPreview, "返回文件夹时应退出文件内容预览")

        window.orderOut(nil)
        print("Folder Peek list interaction tests passed")
    }
}
