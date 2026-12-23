import Foundation
import UniformTypeIdentifiers

enum CloudAvailability: Equatable {
    case local
    case current
    case downloaded
    case notDownloaded

    var displayName: String? {
        switch self {
        case .local:
            return nil
        case .current:
            return "已与 iCloud 同步"
        case .downloaded:
            return "已下载到本机"
        case .notDownloaded:
            return "仅在 iCloud 中"
        }
    }
}

struct FolderEntry {
    let url: URL
    let displayName: String
    let isDirectory: Bool
    let isSymbolicLink: Bool
    let byteCount: Int64?
    let modificationDate: Date?
    let contentType: UTType?
    let cloudAvailability: CloudAvailability

    var canExpand: Bool {
        isDirectory && !isSymbolicLink
    }

    var kindDescription: String {
        if isSymbolicLink {
            return "符号链接"
        }
        if isDirectory {
            return "文件夹"
        }
        return contentType?.localizedDescription ?? "文件"
    }
}

struct DirectorySnapshot {
    let directoryURL: URL
    let entries: [FolderEntry]
    let folderCount: Int
    let fileCount: Int
    let visibleFileByteCount: Int64
    let hasMoreItems: Bool
}

final class FolderNode: NSObject {
    enum LoadState {
        case idle
        case loading
        case loaded
        case failed(String)
    }

    let entry: FolderEntry
    weak var parent: FolderNode?
    var children: [FolderNode] = []
    var loadState: LoadState = .idle

    init(entry: FolderEntry, parent: FolderNode? = nil) {
        self.entry = entry
        self.parent = parent
        super.init()
    }

    func replaceChildren(with entries: [FolderEntry]) {
        children = entries.map { FolderNode(entry: $0, parent: self) }
        loadState = .loaded
    }
}
