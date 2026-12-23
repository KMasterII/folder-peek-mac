import AppKit

final class PreviewStateView: NSView {
    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let detailLabel = NSTextField(wrappingLabelWithString: "")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false

        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.contentTintColor = .secondaryLabelColor

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        titleLabel.alignment = .center

        detailLabel.translatesAutoresizingMaskIntoConstraints = false
        detailLabel.font = .systemFont(ofSize: 11)
        detailLabel.textColor = .secondaryLabelColor
        detailLabel.alignment = .center
        detailLabel.maximumNumberOfLines = 3
        detailLabel.preferredMaxLayoutWidth = 320

        let stack = NSStackView(views: [iconView, titleLabel, detailLabel])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 8
        stack.setCustomSpacing(12, after: iconView)
        addSubview(stack)

        NSLayoutConstraint.activate([
            iconView.widthAnchor.constraint(equalToConstant: 40),
            iconView.heightAnchor.constraint(equalToConstant: 40),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -24)
        ])
    }

    required init?(coder: NSCoder) {
        nil
    }

    func showLoading() {
        iconView.image = NSImage(systemSymbolName: "folder", accessibilityDescription: nil)
        titleLabel.stringValue = "正在读取当前层"
        detailLabel.stringValue = "大目录会渐进呈现，不会递归扫描子文件夹。"
        setAccessibilityLabel("正在读取文件夹当前层")
    }

    func showEmpty() {
        iconView.image = NSImage(systemSymbolName: "folder", accessibilityDescription: nil)
        titleLabel.stringValue = "这个文件夹是空的"
        detailLabel.stringValue = "没有可显示的非隐藏项目。"
        setAccessibilityLabel("这个文件夹没有可显示的项目")
    }

    func showError(_ message: String) {
        iconView.image = NSImage(systemSymbolName: "exclamationmark.folder", accessibilityDescription: nil)
        iconView.contentTintColor = .systemOrange
        titleLabel.stringValue = "无法读取这个文件夹"
        detailLabel.stringValue = message
        setAccessibilityLabel("无法读取这个文件夹，\(message)")
    }
}

