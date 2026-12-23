import Foundation

private typealias ArchivePointer = OpaquePointer
private typealias ArchiveEntryPointer = OpaquePointer

@_silgen_name("archive_read_new")
private func archiveReadNew() -> ArchivePointer?

@_silgen_name("archive_read_support_filter_all")
private func archiveReadSupportFilterAll(_ archive: ArchivePointer?) -> Int32

@_silgen_name("archive_read_support_format_zip")
private func archiveReadSupportFormatZIP(_ archive: ArchivePointer?) -> Int32

@_silgen_name("archive_read_open_filename")
private func archiveReadOpenFilename(
    _ archive: ArchivePointer?,
    _ filename: UnsafePointer<CChar>?,
    _ blockSize: Int
) -> Int32

@_silgen_name("archive_read_next_header")
private func archiveReadNextHeader(
    _ archive: ArchivePointer?,
    _ entry: UnsafeMutablePointer<ArchiveEntryPointer?>?
) -> Int32

@_silgen_name("archive_entry_pathname")
private func archiveEntryPathname(_ entry: ArchiveEntryPointer?) -> UnsafePointer<CChar>?

@_silgen_name("archive_entry_size")
private func archiveEntrySize(_ entry: ArchiveEntryPointer?) -> Int64

@_silgen_name("archive_read_data")
private func archiveReadData(
    _ archive: ArchivePointer?,
    _ buffer: UnsafeMutableRawPointer?,
    _ size: Int
) -> Int

@_silgen_name("archive_read_data_skip")
private func archiveReadDataSkip(_ archive: ArchivePointer?) -> Int32

@_silgen_name("archive_error_string")
private func archiveErrorString(_ archive: ArchivePointer?) -> UnsafePointer<CChar>?

@_silgen_name("archive_read_free")
private func archiveReadFree(_ archive: ArchivePointer?) -> Int32

enum ZIPArchiveReader {
    enum ReaderError: LocalizedError {
        case cannotCreateArchive
        case cannotOpen(String)
        case cannotRead(String)
        case entryTooLarge(String)
        case archiveTooLarge

        var errorDescription: String? {
            switch self {
            case .cannotCreateArchive:
                return "无法创建压缩包读取器"
            case .cannotOpen(let detail):
                return "无法打开表格压缩包：\(detail)"
            case .cannotRead(let detail):
                return "无法读取表格内容：\(detail)"
            case .entryTooLarge(let path):
                return "表格内部文件过大：\(path)"
            case .archiveTooLarge:
                return "表格预览数据过大"
            }
        }
    }

    static func readEntries(
        at url: URL,
        where shouldRead: (String) -> Bool,
        maximumEntryBytes: Int = 16 * 1_024 * 1_024,
        maximumTotalBytes: Int = 48 * 1_024 * 1_024
    ) throws -> [String: Data] {
        guard let archive = archiveReadNew() else {
            throw ReaderError.cannotCreateArchive
        }
        defer { _ = archiveReadFree(archive) }

        _ = archiveReadSupportFilterAll(archive)
        _ = archiveReadSupportFormatZIP(archive)

        let openResult = url.withUnsafeFileSystemRepresentation { path in
            archiveReadOpenFilename(archive, path, 64 * 1_024)
        }
        guard openResult == 0 else {
            throw ReaderError.cannotOpen(errorMessage(for: archive))
        }

        var result: [String: Data] = [:]
        var totalBytes = 0

        while true {
            var entry: ArchiveEntryPointer?
            let headerResult = archiveReadNextHeader(archive, &entry)
            if headerResult == 1 {
                break
            }
            guard headerResult == 0 else {
                throw ReaderError.cannotRead(errorMessage(for: archive))
            }

            guard let pathPointer = archiveEntryPathname(entry) else {
                _ = archiveReadDataSkip(archive)
                continue
            }
            let path = String(cString: pathPointer)
            guard shouldRead(path) else {
                _ = archiveReadDataSkip(archive)
                continue
            }

            let declaredSize = archiveEntrySize(entry)
            if declaredSize > Int64(maximumEntryBytes) {
                throw ReaderError.entryTooLarge(path)
            }

            var data = Data()
            if declaredSize > 0 {
                data.reserveCapacity(Int(declaredSize))
            }
            var buffer = [UInt8](repeating: 0, count: 64 * 1_024)

            while true {
                let bytesRead = buffer.withUnsafeMutableBytes { bytes in
                    archiveReadData(archive, bytes.baseAddress, bytes.count)
                }
                if bytesRead == 0 {
                    break
                }
                guard bytesRead > 0 else {
                    throw ReaderError.cannotRead(errorMessage(for: archive))
                }
                if data.count + bytesRead > maximumEntryBytes {
                    throw ReaderError.entryTooLarge(path)
                }
                data.append(buffer, count: bytesRead)
            }

            totalBytes += data.count
            guard totalBytes <= maximumTotalBytes else {
                throw ReaderError.archiveTooLarge
            }
            result[path] = data
        }

        return result
    }

    private static func errorMessage(for archive: ArchivePointer?) -> String {
        guard let pointer = archiveErrorString(archive) else {
            return "未知错误"
        }
        return String(cString: pointer)
    }
}
