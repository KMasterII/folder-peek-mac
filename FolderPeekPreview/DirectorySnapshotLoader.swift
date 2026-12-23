import Foundation
import UniformTypeIdentifiers

enum DirectorySnapshotLoader {
    static let defaultLimit = 500

    private static let resourceKeys: Set<URLResourceKey> = [
        .localizedNameKey,
        .isDirectoryKey,
        .isSymbolicLinkKey,
        .fileSizeKey,
        .contentModificationDateKey,
        .contentTypeKey,
        .isUbiquitousItemKey,
        .ubiquitousItemDownloadingStatusKey
    ]

    static func load(
        directoryURL: URL,
        limit: Int = defaultLimit,
        fileManager: FileManager = .default
    ) throws -> DirectorySnapshot {
        precondition(limit > 0, "Directory listing limit must be positive")

        var enumerationError: Error?
        guard let enumerator = fileManager.enumerator(
            at: directoryURL,
            includingPropertiesForKeys: Array(resourceKeys),
            options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants, .skipsPackageDescendants],
            errorHandler: { _, error in
                enumerationError = error
                return false
            }
        ) else {
            throw CocoaError(.fileReadNoPermission, userInfo: [NSFilePathErrorKey: directoryURL.path])
        }

        var allEntries: [FolderEntry] = []
        allEntries.reserveCapacity(limit)

        var folderCount = 0
        var fileCount = 0
        var visibleFileByteCount: Int64 = 0
        var hasMoreItems = false

        while let childURL = enumerator.nextObject() as? URL {
            if allEntries.count == limit {
                hasMoreItems = true
                break
            }

            let values = try? childURL.resourceValues(forKeys: resourceKeys)
            let isDirectory = values?.isDirectory ?? childURL.hasDirectoryPath
            let isSymbolicLink = values?.isSymbolicLink ?? false
            let byteCount = isDirectory ? nil : Int64(values?.fileSize ?? 0)

            if isDirectory {
                folderCount += 1
            } else {
                fileCount += 1
                visibleFileByteCount += byteCount ?? 0
            }

            allEntries.append(
                FolderEntry(
                    url: childURL,
                    displayName: values?.localizedName ?? childURL.lastPathComponent,
                    isDirectory: isDirectory,
                    isSymbolicLink: isSymbolicLink,
                    byteCount: byteCount,
                    modificationDate: values?.contentModificationDate,
                    contentType: values?.contentType,
                    cloudAvailability: cloudAvailability(from: values)
                )
            )
        }

        if allEntries.isEmpty, let enumerationError {
            throw enumerationError
        }

        allEntries.sort(by: compareEntries)

        return DirectorySnapshot(
            directoryURL: directoryURL,
            entries: allEntries,
            folderCount: folderCount,
            fileCount: fileCount,
            visibleFileByteCount: visibleFileByteCount,
            hasMoreItems: hasMoreItems
        )
    }

    private static func compareEntries(_ lhs: FolderEntry, _ rhs: FolderEntry) -> Bool {
        if lhs.isDirectory != rhs.isDirectory {
            return lhs.isDirectory
        }
        return lhs.displayName.localizedStandardCompare(rhs.displayName) == .orderedAscending
    }

    private static func cloudAvailability(from values: URLResourceValues?) -> CloudAvailability {
        guard values?.isUbiquitousItem == true else {
            return .local
        }

        switch values?.ubiquitousItemDownloadingStatus {
        case .current?:
            return .current
        case .downloaded?:
            return .downloaded
        default:
            return .notDownloaded
        }
    }
}
