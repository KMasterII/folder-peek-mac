import Foundation

private enum TestFailure: Error, CustomStringConvertible {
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
        throw TestFailure.failed(message)
    }
}

@main
enum CoreTestsMain {
    static func main() throws {
        let fileManager = FileManager.default
        let root = fileManager.temporaryDirectory
            .appendingPathComponent("folder-peek-core-tests-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: root) }

        try fileManager.createDirectory(at: root.appendingPathComponent("B Folder"), withIntermediateDirectories: false)
        try fileManager.createDirectory(at: root.appendingPathComponent("A Folder"), withIntermediateDirectories: false)
        try Data("alpha".utf8).write(to: root.appendingPathComponent("a.txt"))
        try Data("zulu".utf8).write(to: root.appendingPathComponent("z.txt"))
        try Data("hidden".utf8).write(to: root.appendingPathComponent(".hidden.txt"))
        try fileManager.createSymbolicLink(
            at: root.appendingPathComponent("folder-link"),
            withDestinationURL: root.appendingPathComponent("A Folder")
        )

        let complete = try DirectorySnapshotLoader.load(directoryURL: root, limit: 20)
        try expect(complete.entries.count == 5, "隐藏文件不应进入统计")
        try expect(complete.folderCount == 2, "应识别两个真实文件夹")
        try expect(complete.fileCount == 3, "符号链接应按非目录项目统计")
        try expect(!complete.hasMoreItems, "完整读取不应标记为还有更多")
        try expect(complete.entries.map(\.displayName).prefix(2) == ["A Folder", "B Folder"], "文件夹应优先并按名称排序")
        try expect(complete.entries[2].displayName == "a.txt", "文件应在文件夹之后按名称排序")

        guard let link = complete.entries.first(where: { $0.displayName == "folder-link" }) else {
            throw TestFailure.failed("应发现符号链接")
        }
        try expect(link.isSymbolicLink, "应标记符号链接")
        try expect(!link.canExpand, "符号链接不能在预览中递归展开")

        let limited = try DirectorySnapshotLoader.load(directoryURL: root, limit: 3)
        try expect(limited.entries.count == 3, "限制应裁剪可见项目")
        try expect(limited.hasMoreItems, "裁剪结果应标记为还有更多")
        try expect(limited.folderCount + limited.fileCount == 3, "截断统计只能描述已读取项目")

        let empty = root.appendingPathComponent("Empty", isDirectory: true)
        try fileManager.createDirectory(at: empty, withIntermediateDirectories: false)
        let emptySnapshot = try DirectorySnapshotLoader.load(directoryURL: empty)
        try expect(emptySnapshot.entries.isEmpty, "空文件夹应返回空列表")
        try expect(!emptySnapshot.hasMoreItems, "空文件夹不应标记为还有更多")

        print("Folder Peek core tests passed")
    }
}
