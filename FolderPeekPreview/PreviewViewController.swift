import AppKit
import OSLog
import Quartz
import UniformTypeIdentifiers

final class PreviewViewController: NSViewController, QLPreviewingController {
    private static let logger = Logger(subsystem: "io.github.kmasterii.folder-peek.preview", category: "preview")

    private enum Column {
        static let name = NSUserInterfaceItemIdentifier("name")
        static let size = NSUserInterfaceItemIdentifier("size")
        static let modified = NSUserInterfaceItemIdentifier("modified")
    }

    private let headerIcon = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "文件夹")
    private let summaryLabel = NSTextField(labelWithString: "正在读取当前层")
    private let outlineView = KeyboardOutlineView()
    private let scrollView = NSScrollView()
    private let stateView = PreviewStateView()
    private let detailPane = DetailPaneView()
    private let keyboardSession = PreviewKeyboardSession()

    private let byteFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useAll]
        return formatter
    }()

    private let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        formatter.doesRelativeDateFormatting = true
        return formatter
    }()

    private var rootNodes: [FolderNode] = []
    private var representedFolderURL: URL?
    private var loadToken = UUID()
    private var securityScopedURL: URL?
    private var securityScopeStarted = false

    override func loadView() {
        preferredContentSize = NSSize(width: 1060, height: 640)
        view = SystemBackgroundView(
            color: .windowBackgroundColor,
            frame: NSRect(origin: .zero, size: preferredContentSize)
        )
        buildInterface()
        configureKeyboardSession()
        showLoadingState()
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        keyboardSession.start()
    }

    override func viewDidDisappear() {
        super.viewDidDisappear()
        keyboardSession.stop()
        restoreFinderFocus()
    }

    deinit {
        if securityScopeStarted {
            securityScopedURL?.stopAccessingSecurityScopedResource()
        }
    }

    func preparePreviewOfFile(at url: URL, completionHandler handler: @escaping (Error?) -> Void) {
        let token = UUID()
        loadToken = token
        representedFolderURL = url
        beginSecurityScope(for: url)
        Self.logger.info("Preparing folder preview for \(url.lastPathComponent, privacy: .public)")

        DispatchQueue.main.async {
            self.titleLabel.stringValue = url.lastPathComponent.isEmpty ? url.path : url.lastPathComponent
            self.summaryLabel.stringValue = "正在读取当前层"
            self.headerIcon.image = NSWorkspace.shared.icon(forFile: url.path)
            self.showLoadingState()
        }

        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let snapshot = try DirectorySnapshotLoader.load(directoryURL: url)
                DispatchQueue.main.async {
                    guard self.loadToken == token else { return }
                    self.apply(snapshot: snapshot)
                    Self.logger.info(
                        "Folder preview ready: \(snapshot.entries.count) visible, hasMore=\(snapshot.hasMoreItems)"
                    )
                    handler(nil)
                }
            } catch {
                DispatchQueue.main.async {
                    guard self.loadToken == token else { return }
                    self.apply(error: error)
                    Self.logger.error("Folder preview failed: \(error.localizedDescription, privacy: .public)")
                    handler(nil)
                }
            }
        }
    }

    private func beginSecurityScope(for url: URL) {
        if securityScopeStarted {
            securityScopedURL?.stopAccessingSecurityScopedResource()
        }
        securityScopedURL = url
        securityScopeStarted = url.startAccessingSecurityScopedResource()
        Self.logger.info(
            "Security scope for \(url.lastPathComponent, privacy: .public): started=\(self.securityScopeStarted) readable=\(FileManager.default.isReadableFile(atPath: url.path))"
        )
    }

    private func buildInterface() {
        let header = SystemBackgroundView(color: .windowBackgroundColor)
        header.translatesAutoresizingMaskIntoConstraints = false

        headerIcon.translatesAutoresizingMaskIntoConstraints = false
        headerIcon.imageScaling = .scaleProportionallyUpOrDown
        headerIcon.setAccessibilityLabel("文件夹图标")

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = .systemFont(ofSize: 20, weight: .semibold)
        titleLabel.lineBreakMode = .byTruncatingMiddle
        titleLabel.maximumNumberOfLines = 1

        summaryLabel.translatesAutoresizingMaskIntoConstraints = false
        summaryLabel.font = .systemFont(ofSize: 11)
        summaryLabel.textColor = .secondaryLabelColor
        summaryLabel.lineBreakMode = .byTruncatingTail

        let titleStack = NSStackView(views: [titleLabel, summaryLabel])
        titleStack.translatesAutoresizingMaskIntoConstraints = false
        titleStack.orientation = .vertical
        titleStack.alignment = .leading
        titleStack.spacing = 4

        header.addSubview(headerIcon)
        header.addSubview(titleStack)

        let separator = NSBox()
        separator.translatesAutoresizingMaskIntoConstraints = false
        separator.boxType = .separator

        configureOutlineView()

        let listContainer = NSView()
        listContainer.translatesAutoresizingMaskIntoConstraints = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        stateView.translatesAutoresizingMaskIntoConstraints = false
        listContainer.addSubview(scrollView)
        listContainer.addSubview(stateView)

        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: listContainer.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: listContainer.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: listContainer.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: listContainer.bottomAnchor),
            stateView.leadingAnchor.constraint(equalTo: listContainer.leadingAnchor),
            stateView.trailingAnchor.constraint(equalTo: listContainer.trailingAnchor),
            stateView.topAnchor.constraint(equalTo: listContainer.topAnchor),
            stateView.bottomAnchor.constraint(equalTo: listContainer.bottomAnchor)
        ])

        let splitView = NSSplitView()
        splitView.translatesAutoresizingMaskIntoConstraints = false
        splitView.isVertical = true
        splitView.dividerStyle = .thin
        splitView.addArrangedSubview(listContainer)
        splitView.addArrangedSubview(detailPane)
        splitView.setHoldingPriority(.defaultHigh, forSubviewAt: 1)

        view.addSubview(header)
        view.addSubview(separator)
        view.addSubview(splitView)

        NSLayoutConstraint.activate([
            header.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            header.topAnchor.constraint(equalTo: view.topAnchor),
            header.heightAnchor.constraint(equalToConstant: 72),

            headerIcon.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 18),
            headerIcon.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            headerIcon.widthAnchor.constraint(equalToConstant: 42),
            headerIcon.heightAnchor.constraint(equalToConstant: 42),
            titleStack.leadingAnchor.constraint(equalTo: headerIcon.trailingAnchor, constant: 12),
            titleStack.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -18),
            titleStack.centerYAnchor.constraint(equalTo: header.centerYAnchor),

            separator.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            separator.topAnchor.constraint(equalTo: header.bottomAnchor),

            splitView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            splitView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            splitView.topAnchor.constraint(equalTo: separator.bottomAnchor),
            splitView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            listContainer.widthAnchor.constraint(greaterThanOrEqualToConstant: 430),
            detailPane.widthAnchor.constraint(equalToConstant: 460)
        ])
    }

    private func configureKeyboardSession() {
        keyboardSession.moveUp = { [weak self] in
            _ = self?.moveSelection(by: -1)
        }
        keyboardSession.moveDown = { [weak self] in
            _ = self?.moveSelection(by: 1)
        }
        keyboardSession.moveLeft = { [weak self] in
            _ = self?.handleLeftArrow()
        }
        keyboardSession.moveRight = { [weak self] in
            _ = self?.handleRightArrow()
        }
    }

    private func configureOutlineView() {
        outlineView.headerView = NSTableHeaderView()
        outlineView.rowHeight = 30
        outlineView.intercellSpacing = NSSize(width: 0, height: 0)
        outlineView.selectionHighlightStyle = .regular
        outlineView.usesAlternatingRowBackgroundColors = false
        outlineView.autoresizesOutlineColumn = true
        outlineView.indentationPerLevel = 16
        outlineView.dataSource = self
        outlineView.delegate = self
        outlineView.setAccessibilityLabel("文件夹内容")
        outlineView.handleLeftArrow = { [weak self] in
            self?.handleLeftArrow() ?? false
        }
        outlineView.handleRightArrow = { [weak self] in
            self?.handleRightArrow() ?? false
        }
        outlineView.handleUpArrow = { [weak self] in
            self?.moveSelection(by: -1) ?? false
        }
        outlineView.handleDownArrow = { [weak self] in
            self?.moveSelection(by: 1) ?? false
        }

        let nameColumn = NSTableColumn(identifier: Column.name)
        nameColumn.title = "名称"
        nameColumn.minWidth = 230
        nameColumn.resizingMask = .autoresizingMask

        let sizeColumn = NSTableColumn(identifier: Column.size)
        sizeColumn.title = "大小"
        sizeColumn.width = 92
        sizeColumn.minWidth = 76
        sizeColumn.maxWidth = 120
        sizeColumn.resizingMask = .userResizingMask

        let modifiedColumn = NSTableColumn(identifier: Column.modified)
        modifiedColumn.title = "修改时间"
        modifiedColumn.width = 132
        modifiedColumn.minWidth = 110
        modifiedColumn.maxWidth = 180
        modifiedColumn.resizingMask = .userResizingMask

        outlineView.addTableColumn(nameColumn)
        outlineView.addTableColumn(sizeColumn)
        outlineView.addTableColumn(modifiedColumn)
        outlineView.outlineTableColumn = nameColumn

        scrollView.documentView = outlineView
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = true
        scrollView.backgroundColor = .controlBackgroundColor
    }

    private func showLoadingState() {
        rootNodes = []
        outlineView.reloadData()
        scrollView.isHidden = true
        stateView.isHidden = false
        stateView.showLoading()
        detailPane.showPlaceholder()
    }

    private func apply(snapshot: DirectorySnapshot) {
        rootNodes = snapshot.entries.map { FolderNode(entry: $0) }
        summaryLabel.stringValue = summary(for: snapshot)
        outlineView.reloadData()

        if rootNodes.isEmpty {
            scrollView.isHidden = true
            stateView.isHidden = false
            stateView.showEmpty()
            detailPane.showPlaceholder()
        } else {
            stateView.isHidden = true
            scrollView.isHidden = false
            outlineView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            outlineView.scrollRowToVisible(0)
            if let first = rootNodes.first {
                detailPane.show(entry: first.entry)
            }
        }
    }

    private func apply(error: Error) {
        rootNodes = []
        outlineView.reloadData()
        summaryLabel.stringValue = "读取失败"
        scrollView.isHidden = true
        stateView.isHidden = false
        stateView.showError(error.localizedDescription)
        detailPane.showPlaceholder()
    }

    private func summary(for snapshot: DirectorySnapshot) -> String {
        var segments = ["当前层：\(snapshot.folderCount) 个文件夹，\(snapshot.fileCount) 个文件"]
        if snapshot.visibleFileByteCount > 0 {
            segments.append(byteFormatter.string(fromByteCount: snapshot.visibleFileByteCount))
        }
        if snapshot.hasMoreItems {
            segments.append("已显示 \(snapshot.entries.count) 项，仍有更多")
        }
        return segments.joined(separator: " · ")
    }

    private func loadChildrenIfNeeded(for node: FolderNode) {
        guard node.entry.canExpand else { return }
        guard case .idle = node.loadState else { return }

        node.loadState = .loading
        let token = loadToken
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let snapshot = try DirectorySnapshotLoader.load(directoryURL: node.entry.url)
                DispatchQueue.main.async {
                    guard self.loadToken == token else { return }
                    node.replaceChildren(with: snapshot.entries)
                    self.outlineView.reloadItem(node, reloadChildren: true)
                    self.outlineView.expandItem(node)
                    Self.logger.info(
                        "Expanded \(node.entry.displayName, privacy: .public): \(snapshot.entries.count) visible, hasMore=\(snapshot.hasMoreItems)"
                    )
                }
            } catch {
                DispatchQueue.main.async {
                    guard self.loadToken == token else { return }
                    node.loadState = .failed(error.localizedDescription)
                    self.outlineView.reloadItem(node, reloadChildren: true)
                    Self.logger.error(
                        "Failed to expand \(node.entry.displayName, privacy: .public): \(error.localizedDescription, privacy: .public)"
                    )
                }
            }
        }
    }

    private func makeNameCell(in outlineView: NSOutlineView, node: FolderNode) -> NSTableCellView {
        let identifier = NSUserInterfaceItemIdentifier("nameCell")
        if let reused = outlineView.makeView(withIdentifier: identifier, owner: self) as? NSTableCellView {
            reused.textField?.stringValue = node.entry.displayName
            reused.imageView?.image = icon(for: node.entry)
            reused.toolTip = node.entry.url.path
            return reused
        }

        let cell = NSTableCellView()
        cell.identifier = identifier

        let imageView = NSImageView()
        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.image = icon(for: node.entry)
        imageView.setAccessibilityLabel("\(node.entry.kindDescription)图标")

        let textField = NSTextField(labelWithString: node.entry.displayName)
        textField.translatesAutoresizingMaskIntoConstraints = false
        textField.lineBreakMode = .byTruncatingMiddle
        textField.font = .systemFont(ofSize: 12)

        cell.addSubview(imageView)
        cell.addSubview(textField)
        cell.imageView = imageView
        cell.textField = textField
        cell.toolTip = node.entry.url.path

        NSLayoutConstraint.activate([
            imageView.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
            imageView.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            imageView.widthAnchor.constraint(equalToConstant: 18),
            imageView.heightAnchor.constraint(equalToConstant: 18),
            textField.leadingAnchor.constraint(equalTo: imageView.trailingAnchor, constant: 7),
            textField.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
            textField.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])
        return cell
    }

    private func makeTextCell(in outlineView: NSOutlineView, identifier: NSUserInterfaceItemIdentifier, value: String) -> NSTableCellView {
        if let reused = outlineView.makeView(withIdentifier: identifier, owner: self) as? NSTableCellView {
            reused.textField?.stringValue = value
            return reused
        }

        let cell = NSTableCellView()
        cell.identifier = identifier
        let textField = NSTextField(labelWithString: value)
        textField.translatesAutoresizingMaskIntoConstraints = false
        textField.font = .systemFont(ofSize: 11)
        textField.textColor = .secondaryLabelColor
        textField.lineBreakMode = .byTruncatingTail
        cell.addSubview(textField)
        cell.textField = textField
        NSLayoutConstraint.activate([
            textField.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
            textField.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
            textField.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])
        return cell
    }

    private func icon(for entry: FolderEntry) -> NSImage {
        let workspace = NSWorkspace.shared
        let icon = workspace.icon(forFile: entry.url.path)
        if icon.representations.isEmpty {
            let fallbackType = entry.isDirectory ? UTType.folder : (entry.contentType ?? .data)
            let fallback = workspace.icon(for: fallbackType)
            fallback.size = NSSize(width: 18, height: 18)
            return fallback
        }
        icon.size = NSSize(width: 18, height: 18)
        return icon
    }

    private func selectedNode() -> FolderNode? {
        guard outlineView.selectedRow >= 0 else {
            return nil
        }
        return outlineView.item(atRow: outlineView.selectedRow) as? FolderNode
    }

    private func handleRightArrow() -> Bool {
        guard let node = selectedNode(), node.entry.canExpand else {
            return false
        }

        if outlineView.isItemExpanded(node) {
            if let firstChild = node.children.first {
                selectAndReveal(firstChild)
            }
        } else {
            switch node.loadState {
            case .idle:
                loadChildrenIfNeeded(for: node)
            case .loaded:
                outlineView.expandItem(node)
            case .loading, .failed:
                break
            }
        }
        return true
    }

    private func handleLeftArrow() -> Bool {
        guard let node = selectedNode() else {
            return false
        }

        if outlineView.isItemExpanded(node) {
            outlineView.collapseItem(node)
            return true
        }
        if let parent = node.parent {
            selectAndReveal(parent)
            return true
        }
        return false
    }

    private func moveSelection(by offset: Int) -> Bool {
        guard outlineView.numberOfRows > 0 else {
            return false
        }
        let currentRow = max(outlineView.selectedRow, 0)
        let nextRow = min(max(currentRow + offset, 0), outlineView.numberOfRows - 1)
        outlineView.selectRowIndexes(IndexSet(integer: nextRow), byExtendingSelection: false)
        outlineView.scrollRowToVisible(nextRow)
        if let node = outlineView.item(atRow: nextRow) as? FolderNode {
            Self.logger.info("Keyboard selection moved to \(node.entry.displayName, privacy: .public)")
        }
        return true
    }

    private func selectAndReveal(_ node: FolderNode) {
        let row = outlineView.row(forItem: node)
        guard row >= 0 else {
            return
        }
        outlineView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        outlineView.scrollRowToVisible(row)
    }

    private func restoreFinderFocus(after delay: TimeInterval = 0) {
        let activateFinder: () -> Void = {
            _ = NSRunningApplication
                .runningApplications(withBundleIdentifier: "com.apple.finder")
                .first?
                .activate(options: [])
        }

        if delay > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: activateFinder)
        } else {
            DispatchQueue.main.async(execute: activateFinder)
        }
    }
}

extension PreviewViewController: NSOutlineViewDataSource {
    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        guard let node = item as? FolderNode else {
            return rootNodes.count
        }
        return node.children.count
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        guard let node = item as? FolderNode else {
            return rootNodes[index]
        }
        return node.children[index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        (item as? FolderNode)?.entry.canExpand ?? false
    }
}

extension PreviewViewController: NSOutlineViewDelegate {
    func outlineView(_ outlineView: NSOutlineView, shouldExpandItem item: Any) -> Bool {
        if let node = item as? FolderNode {
            loadChildrenIfNeeded(for: node)
        }
        return true
    }

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let node = item as? FolderNode, let identifier = tableColumn?.identifier else {
            return nil
        }

        switch identifier {
        case Column.name:
            return makeNameCell(in: outlineView, node: node)
        case Column.size:
            let value = node.entry.byteCount.map { byteFormatter.string(fromByteCount: $0) } ?? "—"
            return makeTextCell(in: outlineView, identifier: NSUserInterfaceItemIdentifier("sizeCell"), value: value)
        case Column.modified:
            let value = node.entry.modificationDate.map { dateFormatter.string(from: $0) } ?? "—"
            return makeTextCell(in: outlineView, identifier: NSUserInterfaceItemIdentifier("dateCell"), value: value)
        default:
            return nil
        }
    }

    func outlineViewSelectionDidChange(_ notification: Notification) {
        let row = outlineView.selectedRow
        guard row >= 0, let node = outlineView.item(atRow: row) as? FolderNode else {
            detailPane.showPlaceholder()
            return
        }
        detailPane.show(entry: node.entry)
    }
}
