import AppKit
import OSLog
import PDFKit
import UniformTypeIdentifiers

final class DetailPaneView: NSView {
    private static let logger = Logger(subsystem: "io.github.kmasterii.folder-peek.preview", category: "content-preview")
    private static let maximumTextBytes = 2 * 1_024 * 1_024

    private let previewContainer = NSView()
    private let imageView = NSImageView()
    private let textScrollView = NSScrollView()
    private let textView = NSTextView()
    private let pdfView = PDFView()
    private let spreadsheetView = SpreadsheetPreviewView()
    private let progressIndicator = NSProgressIndicator()
    private let titleLabel = NSTextField(wrappingLabelWithString: "")
    private let kindLabel = NSTextField(labelWithString: "")
    private let sizeLabel = NSTextField(labelWithString: "")
    private let dateLabel = NSTextField(wrappingLabelWithString: "")
    private let cloudLabel = NSTextField(wrappingLabelWithString: "")
    private let hintLabel = NSTextField(wrappingLabelWithString: "")

    private let byteFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useAll]
        return formatter
    }()

    private let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    private var previewGeneration = UUID()
    private(set) var representedURL: URL?
    private(set) var hasContentPreview = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false

        previewContainer.translatesAutoresizingMaskIntoConstraints = false

        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        imageView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        imageView.setAccessibilityLabel("所选项目内容预览")

        textView.isEditable = false
        textView.isSelectable = true
        textView.isRichText = false
        textView.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        textView.textColor = .labelColor
        textView.backgroundColor = .textBackgroundColor
        textView.textContainerInset = NSSize(width: 10, height: 10)
        textView.isHorizontallyResizable = true
        textView.isVerticallyResizable = true
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = false
        textView.textContainer?.containerSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )

        textScrollView.translatesAutoresizingMaskIntoConstraints = false
        textScrollView.documentView = textView
        textScrollView.hasVerticalScroller = true
        textScrollView.hasHorizontalScroller = true
        textScrollView.autohidesScrollers = true
        textScrollView.borderType = .bezelBorder

        pdfView.translatesAutoresizingMaskIntoConstraints = false
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.displaysPageBreaks = true

        spreadsheetView.translatesAutoresizingMaskIntoConstraints = false

        progressIndicator.translatesAutoresizingMaskIntoConstraints = false
        progressIndicator.style = .spinning
        progressIndicator.controlSize = .regular
        progressIndicator.isDisplayedWhenStopped = false

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = .systemFont(ofSize: 14, weight: .semibold)
        titleLabel.maximumNumberOfLines = 2
        titleLabel.lineBreakMode = .byTruncatingMiddle
        titleLabel.alignment = .center

        for label in [kindLabel, sizeLabel, dateLabel, cloudLabel, hintLabel] {
            label.translatesAutoresizingMaskIntoConstraints = false
            label.font = .systemFont(ofSize: 11)
            label.textColor = .secondaryLabelColor
            label.alignment = .center
            label.maximumNumberOfLines = 2
        }

        cloudLabel.textColor = .systemBlue
        hintLabel.stringValue = "选择一个项目查看预览"

        let metadataStack = NSStackView(views: [kindLabel, sizeLabel, dateLabel, cloudLabel])
        metadataStack.translatesAutoresizingMaskIntoConstraints = false
        metadataStack.orientation = .vertical
        metadataStack.alignment = .centerX
        metadataStack.spacing = 5

        let infoStack = NSStackView(views: [titleLabel, metadataStack, hintLabel])
        infoStack.translatesAutoresizingMaskIntoConstraints = false
        infoStack.orientation = .vertical
        infoStack.alignment = .centerX
        infoStack.spacing = 8

        for contentView in [imageView, textScrollView, pdfView, spreadsheetView] {
            previewContainer.addSubview(contentView)
            NSLayoutConstraint.activate([
                contentView.leadingAnchor.constraint(equalTo: previewContainer.leadingAnchor),
                contentView.trailingAnchor.constraint(equalTo: previewContainer.trailingAnchor),
                contentView.topAnchor.constraint(equalTo: previewContainer.topAnchor),
                contentView.bottomAnchor.constraint(equalTo: previewContainer.bottomAnchor)
            ])
        }
        previewContainer.addSubview(progressIndicator)
        addSubview(previewContainer)
        addSubview(infoStack)

        NSLayoutConstraint.activate([
            previewContainer.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            previewContainer.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            previewContainer.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            previewContainer.bottomAnchor.constraint(equalTo: infoStack.topAnchor, constant: -12),
            previewContainer.heightAnchor.constraint(greaterThanOrEqualToConstant: 300),
            progressIndicator.centerXAnchor.constraint(equalTo: previewContainer.centerXAnchor),
            progressIndicator.centerYAnchor.constraint(equalTo: previewContainer.centerYAnchor),
            titleLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 360),
            metadataStack.widthAnchor.constraint(lessThanOrEqualToConstant: 360),
            hintLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 360),
            infoStack.centerXAnchor.constraint(equalTo: centerXAnchor),
            infoStack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 18),
            infoStack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -18),
            infoStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16)
        ])

        showPlaceholder()
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        dirtyRect.fill()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    func showPlaceholder() {
        previewGeneration = UUID()
        representedURL = nil
        hasContentPreview = false
        progressIndicator.stopAnimation(nil)
        hideContentViews()
        showImage(
            NSImage(systemSymbolName: "doc.text.magnifyingglass", accessibilityDescription: nil),
            scaling: .scaleNone,
            tintColor: .tertiaryLabelColor
        )
        titleLabel.stringValue = ""
        kindLabel.stringValue = ""
        sizeLabel.stringValue = ""
        dateLabel.stringValue = ""
        cloudLabel.stringValue = ""
        hintLabel.stringValue = "选择一个项目查看预览"
        hintLabel.isHidden = false
    }

    func show(entry: FolderEntry) {
        let generation = UUID()
        previewGeneration = generation
        representedURL = entry.url
        hasContentPreview = false
        progressIndicator.stopAnimation(nil)
        hideContentViews()
        hintLabel.isHidden = true
        titleLabel.stringValue = entry.displayName
        kindLabel.stringValue = entry.kindDescription
        sizeLabel.stringValue = entry.byteCount.map { byteFormatter.string(fromByteCount: $0) } ?? ""
        dateLabel.stringValue = entry.modificationDate.map { "修改于 \(dateFormatter.string(from: $0))" } ?? ""
        cloudLabel.stringValue = entry.cloudAvailability.displayName ?? ""
        setAccessibilityLabel("\(entry.displayName)，\(entry.kindDescription)")

        let fallback = NSWorkspace.shared.icon(forFile: entry.url.path)
        fallback.size = NSSize(width: 128, height: 128)
        showImage(fallback, scaling: .scaleNone)

        guard !entry.isDirectory else { return }
        guard entry.cloudAvailability != .notDownloaded else {
            showHint("下载到本机后可预览内容")
            return
        }

        let fileExtension = entry.url.pathExtension.lowercased()
        if fileExtension == "xlsx" {
            loadSpreadsheet(at: entry.url, generation: generation)
        } else if entry.contentType?.conforms(to: .image) == true || isKnownImageExtension(fileExtension) {
            loadImage(at: entry.url, generation: generation)
        } else if entry.contentType?.conforms(to: .pdf) == true || fileExtension == "pdf" {
            loadPDF(at: entry.url, generation: generation)
        } else if entry.contentType?.conforms(to: .text) == true || isKnownTextExtension(fileExtension) {
            loadText(at: entry.url, generation: generation)
        } else {
            showHint("当前版本暂不支持此格式的内嵌内容预览")
        }
    }

    private func loadImage(at url: URL, generation: UUID) {
        startLoading()
        DispatchQueue.global(qos: .userInitiated).async {
            let image = NSImage(contentsOf: url)
            DispatchQueue.main.async {
                guard self.isCurrent(url: url, generation: generation) else { return }
                self.finishLoading()
                guard let image else {
                    self.showHint("图片内容读取失败")
                    return
                }
                self.hideContentViews()
                self.showImage(image, scaling: .scaleProportionallyUpOrDown)
                self.markContentReady()
            }
        }
    }

    private func loadText(at url: URL, generation: UUID) {
        startLoading()
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try Self.readText(at: url) }
            DispatchQueue.main.async {
                guard self.isCurrent(url: url, generation: generation) else { return }
                self.finishLoading()
                switch result {
                case .success(let text):
                    self.hideContentViews()
                    self.textView.string = text
                    self.textView.scrollToBeginningOfDocument(nil)
                    self.textScrollView.isHidden = false
                    self.markContentReady()
                case .failure:
                    self.showHint("文本内容读取失败")
                }
            }
        }
    }

    private func loadPDF(at url: URL, generation: UUID) {
        startLoading()
        DispatchQueue.global(qos: .userInitiated).async {
            let document = PDFDocument(url: url)
            DispatchQueue.main.async {
                guard self.isCurrent(url: url, generation: generation) else { return }
                self.finishLoading()
                guard let document else {
                    self.showHint("PDF 内容读取失败")
                    return
                }
                self.hideContentViews()
                self.pdfView.document = document
                self.pdfView.isHidden = false
                self.markContentReady()
            }
        }
    }

    private func loadSpreadsheet(at url: URL, generation: UUID) {
        startLoading()
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try SpreadsheetPreviewLoader.load(url: url) }
            DispatchQueue.main.async {
                guard self.isCurrent(url: url, generation: generation) else { return }
                self.finishLoading()
                switch result {
                case .success(let model):
                    self.hideContentViews()
                    self.spreadsheetView.show(model: model)
                    self.spreadsheetView.isHidden = false
                    self.markContentReady()
                case .failure(let error):
                    Self.logger.error(
                        "Spreadsheet preview failed for \(url.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)"
                    )
                    self.showHint("表格内容读取失败")
                }
            }
        }
    }

    private func startLoading() {
        progressIndicator.startAnimation(nil)
    }

    private func finishLoading() {
        progressIndicator.stopAnimation(nil)
    }

    private func markContentReady() {
        hasContentPreview = true
        hintLabel.isHidden = true
    }

    private func hideContentViews() {
        imageView.isHidden = true
        textScrollView.isHidden = true
        pdfView.isHidden = true
        spreadsheetView.isHidden = true
    }

    private func showImage(_ image: NSImage?, scaling: NSImageScaling, tintColor: NSColor? = nil) {
        imageView.image = image
        imageView.imageScaling = scaling
        imageView.contentTintColor = tintColor
        imageView.isHidden = false
    }

    private func showHint(_ text: String) {
        hintLabel.stringValue = text
        hintLabel.isHidden = false
    }

    private func isCurrent(url: URL, generation: UUID) -> Bool {
        previewGeneration == generation && representedURL == url
    }

    private func isKnownTextExtension(_ fileExtension: String) -> Bool {
        [
            "txt", "md", "markdown", "json", "xml", "yaml", "yml", "csv", "log",
            "swift", "m", "mm", "h", "c", "cc", "cpp", "js", "ts", "tsx", "jsx",
            "py", "rb", "go", "rs", "java", "kt", "sh", "zsh", "bash", "css", "html"
        ].contains(fileExtension)
    }

    private func isKnownImageExtension(_ fileExtension: String) -> Bool {
        ["png", "jpg", "jpeg", "gif", "webp", "heic", "heif", "tif", "tiff", "bmp"].contains(fileExtension)
    }

    private static func readText(at url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let data = try handle.read(upToCount: maximumTextBytes + 1) ?? Data()
        let isTruncated = data.count > maximumTextBytes
        let visibleData = isTruncated ? data.prefix(maximumTextBytes) : data[...]
        let decoded = String(data: Data(visibleData), encoding: .utf8)
            ?? String(data: Data(visibleData), encoding: .utf16)
            ?? String(data: Data(visibleData), encoding: .isoLatin1)
            ?? ""
        return isTruncated ? decoded + "\n\n……仅显示前 2 MB" : decoded
    }
}
