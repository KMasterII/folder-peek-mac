import AppKit
import Foundation

struct SpreadsheetPreviewModel {
    let sheetName: String
    let rows: [[String]]
    let columnCount: Int
    let isTruncated: Bool
}

enum SpreadsheetPreviewLoader {
    enum LoaderError: LocalizedError {
        case missingWorkbook
        case missingWorksheet
        case malformedWorkbook

        var errorDescription: String? {
            switch self {
            case .missingWorkbook:
                return "表格中缺少工作簿信息"
            case .missingWorksheet:
                return "表格中没有可预览的工作表"
            case .malformedWorkbook:
                return "表格结构无法解析"
            }
        }
    }

    private static let maximumRows = 200
    private static let maximumColumns = 50

    static func load(url: URL) throws -> SpreadsheetPreviewModel {
        let entries = try ZIPArchiveReader.readEntries(at: url) { path in
            path == "xl/workbook.xml" ||
                path == "xl/_rels/workbook.xml.rels" ||
                path == "xl/sharedStrings.xml" ||
                path.hasPrefix("xl/worksheets/") && path.hasSuffix(".xml")
        }

        guard let workbookData = entries["xl/workbook.xml"] else {
            throw LoaderError.missingWorkbook
        }

        let workbookParser = WorkbookXMLParser()
        try workbookParser.parse(workbookData)
        guard let firstSheet = workbookParser.firstSheet else {
            throw LoaderError.missingWorksheet
        }

        var worksheetPath = "xl/worksheets/sheet1.xml"
        if let relationshipData = entries["xl/_rels/workbook.xml.rels"] {
            let relationshipParser = WorkbookRelationshipsXMLParser()
            try relationshipParser.parse(relationshipData)
            if let target = relationshipParser.targets[firstSheet.relationshipID] {
                worksheetPath = normalizeWorksheetPath(target)
            }
        }

        guard let worksheetData = entries[worksheetPath] else {
            throw LoaderError.missingWorksheet
        }

        var sharedStrings: [String] = []
        if let sharedStringsData = entries["xl/sharedStrings.xml"] {
            let sharedStringParser = SharedStringsXMLParser()
            try sharedStringParser.parse(sharedStringsData)
            sharedStrings = sharedStringParser.values
        }

        let worksheetParser = WorksheetXMLParser(
            sharedStrings: sharedStrings,
            maximumRows: maximumRows,
            maximumColumns: maximumColumns
        )
        try worksheetParser.parse(worksheetData)

        return SpreadsheetPreviewModel(
            sheetName: firstSheet.name,
            rows: worksheetParser.rows,
            columnCount: worksheetParser.columnCount,
            isTruncated: worksheetParser.isTruncated
        )
    }

    private static func normalizeWorksheetPath(_ target: String) -> String {
        var value = target.replacingOccurrences(of: "\\", with: "/")
        while value.hasPrefix("../") {
            value.removeFirst(3)
        }
        if value.hasPrefix("/xl/") {
            value.removeFirst()
            return value
        }
        if value.hasPrefix("xl/") {
            return value
        }
        return "xl/\(value)"
    }
}

final class SpreadsheetPreviewView: NSView, NSTableViewDataSource, NSTableViewDelegate {
    private let sheetLabel = NSTextField(labelWithString: "")
    private let tableView = NSTableView()
    private let scrollView = NSScrollView()
    private let footerLabel = NSTextField(labelWithString: "")
    private var model: SpreadsheetPreviewModel?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false

        sheetLabel.translatesAutoresizingMaskIntoConstraints = false
        sheetLabel.font = .systemFont(ofSize: 12, weight: .semibold)
        sheetLabel.lineBreakMode = .byTruncatingMiddle

        footerLabel.translatesAutoresizingMaskIntoConstraints = false
        footerLabel.font = .systemFont(ofSize: 10)
        footerLabel.textColor = .secondaryLabelColor

        tableView.dataSource = self
        tableView.delegate = self
        tableView.headerView = NSTableHeaderView()
        tableView.rowHeight = 24
        tableView.intercellSpacing = .zero
        tableView.gridStyleMask = [.solidHorizontalGridLineMask, .solidVerticalGridLineMask]
        tableView.usesAlternatingRowBackgroundColors = true
        tableView.allowsColumnResizing = true
        tableView.allowsMultipleSelection = false

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .bezelBorder

        addSubview(sheetLabel)
        addSubview(scrollView)
        addSubview(footerLabel)

        NSLayoutConstraint.activate([
            sheetLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            sheetLabel.trailingAnchor.constraint(equalTo: trailingAnchor),
            sheetLabel.topAnchor.constraint(equalTo: topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: sheetLabel.bottomAnchor, constant: 6),
            scrollView.bottomAnchor.constraint(equalTo: footerLabel.topAnchor, constant: -5),
            footerLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            footerLabel.trailingAnchor.constraint(equalTo: trailingAnchor),
            footerLabel.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        nil
    }

    func show(model: SpreadsheetPreviewModel) {
        self.model = model
        sheetLabel.stringValue = model.sheetName
        footerLabel.stringValue = model.isTruncated ? "仅显示前 200 行、50 列" : ""
        rebuildColumns(count: model.columnCount)
        tableView.reloadData()
        scrollView.contentView.scroll(to: .zero)
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        model?.rows.count ?? 0
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let model, let tableColumn else { return nil }
        let identifier = tableColumn.identifier
        let cell = (tableView.makeView(withIdentifier: identifier, owner: self) as? NSTableCellView) ?? makeCell(identifier: identifier)

        if identifier.rawValue == "row-number" {
            cell.textField?.stringValue = String(row + 1)
            cell.textField?.alignment = .right
            cell.textField?.textColor = .secondaryLabelColor
        } else if let column = Int(identifier.rawValue), row < model.rows.count {
            let values = model.rows[row]
            cell.textField?.stringValue = column < values.count ? values[column] : ""
            cell.textField?.alignment = .left
            cell.textField?.textColor = .labelColor
        }
        return cell
    }

    private func rebuildColumns(count: Int) {
        for column in tableView.tableColumns {
            tableView.removeTableColumn(column)
        }

        let rowColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("row-number"))
        rowColumn.title = "#"
        rowColumn.width = 42
        rowColumn.minWidth = 42
        rowColumn.maxWidth = 52
        rowColumn.resizingMask = []
        tableView.addTableColumn(rowColumn)

        for index in 0..<max(count, 1) {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(String(index)))
            column.title = excelColumnName(index)
            column.width = 120
            column.minWidth = 70
            column.maxWidth = 320
            tableView.addTableColumn(column)
        }
    }

    private func makeCell(identifier: NSUserInterfaceItemIdentifier) -> NSTableCellView {
        let cell = NSTableCellView()
        cell.identifier = identifier
        let label = NSTextField(labelWithString: "")
        label.translatesAutoresizingMaskIntoConstraints = false
        label.font = .systemFont(ofSize: 11)
        label.lineBreakMode = .byTruncatingTail
        cell.addSubview(label)
        cell.textField = label
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 5),
            label.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -5),
            label.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])
        return cell
    }

    private func excelColumnName(_ zeroBasedIndex: Int) -> String {
        var value = zeroBasedIndex + 1
        var result = ""
        while value > 0 {
            value -= 1
            result.insert(Character(UnicodeScalar(65 + value % 26)!), at: result.startIndex)
            value /= 26
        }
        return result
    }
}

private final class WorkbookXMLParser: NSObject, XMLParserDelegate {
    struct Sheet {
        let name: String
        let relationshipID: String
    }

    private(set) var firstSheet: Sheet?

    func parse(_ data: Data) throws {
        let parser = XMLParser(data: data)
        parser.delegate = self
        guard parser.parse() else {
            throw parser.parserError ?? SpreadsheetPreviewLoader.LoaderError.malformedWorkbook
        }
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        guard firstSheet == nil, elementName == "sheet" || qName?.hasSuffix(":sheet") == true else { return }
        let relationshipID = attributeDict["r:id"] ?? attributeDict["id"] ?? ""
        firstSheet = Sheet(name: attributeDict["name"] ?? "工作表 1", relationshipID: relationshipID)
    }
}

private final class WorkbookRelationshipsXMLParser: NSObject, XMLParserDelegate {
    private(set) var targets: [String: String] = [:]

    func parse(_ data: Data) throws {
        let parser = XMLParser(data: data)
        parser.delegate = self
        guard parser.parse() else {
            throw parser.parserError ?? SpreadsheetPreviewLoader.LoaderError.malformedWorkbook
        }
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        guard elementName == "Relationship" else { return }
        if let identifier = attributeDict["Id"], let target = attributeDict["Target"] {
            targets[identifier] = target
        }
    }
}

private final class SharedStringsXMLParser: NSObject, XMLParserDelegate {
    private(set) var values: [String] = []
    private var insideStringItem = false
    private var insideText = false
    private var currentValue = ""

    func parse(_ data: Data) throws {
        let parser = XMLParser(data: data)
        parser.delegate = self
        guard parser.parse() else {
            throw parser.parserError ?? SpreadsheetPreviewLoader.LoaderError.malformedWorkbook
        }
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        if elementName == "si" {
            insideStringItem = true
            currentValue = ""
        } else if insideStringItem, elementName == "t" {
            insideText = true
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if insideText {
            currentValue += string
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if elementName == "t" {
            insideText = false
        } else if elementName == "si" {
            values.append(currentValue)
            insideStringItem = false
        }
    }
}

private final class WorksheetXMLParser: NSObject, XMLParserDelegate {
    private let sharedStrings: [String]
    private let maximumRows: Int
    private let maximumColumns: Int
    private var cells: [Int: [Int: String]] = [:]
    private var currentRow = 0
    private var currentColumn = 0
    private var currentType = ""
    private var currentValue = ""
    private var collectingValue = false
    private var collectingInlineText = false
    private var sawRowsBeyondLimit = false
    private var sawColumnsBeyondLimit = false

    private(set) var rows: [[String]] = []
    private(set) var columnCount = 0

    var isTruncated: Bool {
        sawRowsBeyondLimit || sawColumnsBeyondLimit
    }

    init(sharedStrings: [String], maximumRows: Int, maximumColumns: Int) {
        self.sharedStrings = sharedStrings
        self.maximumRows = maximumRows
        self.maximumColumns = maximumColumns
    }

    func parse(_ data: Data) throws {
        let parser = XMLParser(data: data)
        parser.delegate = self
        guard parser.parse() else {
            throw parser.parserError ?? SpreadsheetPreviewLoader.LoaderError.malformedWorkbook
        }

        guard let lastRow = cells.keys.max() else {
            rows = []
            return
        }
        let maximumSeenRow = min(lastRow, maximumRows - 1)
        rows = (0...maximumSeenRow).map { rowIndex in
            (0..<max(columnCount, 1)).map { columnIndex in
                cells[rowIndex]?[columnIndex] ?? ""
            }
        }
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        switch elementName {
        case "row":
            if let number = Int(attributeDict["r"] ?? "") {
                currentRow = max(number - 1, 0)
            }
            if currentRow >= maximumRows {
                sawRowsBeyondLimit = true
            }
        case "c":
            currentType = attributeDict["t"] ?? ""
            currentValue = ""
            if let reference = attributeDict["r"] {
                currentColumn = columnIndex(from: reference)
            }
            if currentColumn >= maximumColumns {
                sawColumnsBeyondLimit = true
            }
        case "v":
            collectingValue = true
        case "t":
            if currentType == "inlineStr" {
                collectingInlineText = true
            }
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if collectingValue || collectingInlineText {
            currentValue += string
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        switch elementName {
        case "v":
            collectingValue = false
        case "t":
            collectingInlineText = false
        case "c":
            if currentRow < maximumRows, currentColumn < maximumColumns {
                let resolved = resolve(value: currentValue, type: currentType)
                cells[currentRow, default: [:]][currentColumn] = String(resolved.prefix(500))
                columnCount = max(columnCount, currentColumn + 1)
            }
        case "row":
            currentRow += 1
        default:
            break
        }
    }

    private func resolve(value: String, type: String) -> String {
        switch type {
        case "s":
            guard let index = Int(value), sharedStrings.indices.contains(index) else { return value }
            return sharedStrings[index]
        case "b":
            return value == "1" ? "TRUE" : "FALSE"
        default:
            return value
        }
    }

    private func columnIndex(from reference: String) -> Int {
        var result = 0
        var foundLetter = false
        for scalar in reference.uppercased().unicodeScalars {
            guard scalar.value >= 65, scalar.value <= 90 else { break }
            foundLetter = true
            result = result * 26 + Int(scalar.value - 64)
        }
        return foundLetter ? max(result - 1, 0) : 0
    }
}
