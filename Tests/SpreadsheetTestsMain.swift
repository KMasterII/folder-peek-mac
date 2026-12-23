import Foundation

private enum SpreadsheetTestFailure: Error, CustomStringConvertible {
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
        throw SpreadsheetTestFailure.failed(message)
    }
}

@main
enum SpreadsheetTestsMain {
    static func main() throws {
        guard CommandLine.arguments.count == 2 else {
            throw SpreadsheetTestFailure.failed("缺少 XLSX 测试文件")
        }

        let url = URL(fileURLWithPath: CommandLine.arguments[1])
        let model = try SpreadsheetPreviewLoader.load(url: url)

        try expect(model.sheetName == "测试工作表", "应解析第一个工作表名称")
        try expect(model.rows.count == 2, "应解析两行数据")
        try expect(model.columnCount == 2, "应解析两列数据")
        try expect(model.rows[0] == ["名称", "数量"], "应同时解析共享字符串和内联字符串")
        try expect(model.rows[1] == ["苹果", "3"], "应解析字符串索引和数值")
        try expect(!model.isTruncated, "小型工作表不应标记为截断")

        print("Folder Peek spreadsheet tests passed")
    }
}
