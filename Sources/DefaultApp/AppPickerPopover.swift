import AppKit

/// 使用系统 popover 展示应用选择器，提供展开动画、搜索及完整的键盘路径。
final class AppPickerPopover: NSPopover {
    init(title: String, current: AppCandidate?, onSelect: @escaping (AppCandidate) -> Void) {
        super.init()
        behavior = .transient
        animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let controller = AppPickerController(title: title, current: current)
        controller.onSelect = { [weak self] candidate in
            self?.close()
            onSelect(candidate)
        }
        contentViewController = controller
        contentSize = NSSize(width: 340, height: 420)
    }

    func loadCandidates(_ candidates: [AppCandidate]) {
        (contentViewController as? AppPickerController)?.loadCandidates(candidates)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

private final class AppPickerController: NSViewController, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {
    var onSelect: ((AppCandidate) -> Void)?

    private let pickerTitle: String
    private var allCandidates: [AppCandidate] = []
    private let currentID: String?
    private var candidates: [AppCandidate] = []
    private let searchField = NSSearchField()
    private let tableView = PickerTableView()
    private let emptyLabel = NSTextField(labelWithString: "正在读取已安装的应用…")
    private var isLoading = true

    init(title: String, current: AppCandidate?) {
        pickerTitle = title
        currentID = current?.id
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 340, height: 420))
        let title = NSTextField(labelWithString: "\(pickerTitle) · 选择默认应用")
        title.font = .systemFont(ofSize: 13, weight: .semibold)
        searchField.placeholderString = "搜索应用名称或标识符"
        searchField.setAccessibilityLabel("搜索已安装的应用")
        searchField.sendsSearchStringImmediately = true
        searchField.target = self
        searchField.action = #selector(filterChanged)
        searchField.delegate = self

        tableView.headerView = nil
        tableView.rowHeight = 36
        tableView.intercellSpacing = .zero
        tableView.style = .fullWidth
        tableView.backgroundColor = .clear
        tableView.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        tableView.addTableColumn(NSTableColumn(identifier: .init("app")))
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.action = #selector(chooseSelected)
        tableView.onConfirm = { [weak self] in self?.chooseSelected() }
        tableView.onCancel = { [weak self] in self?.dismissPicker() }
        tableView.setAccessibilityLabel("候选应用，勾选项为当前默认应用")

        let scrollView = NSScrollView()
        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        emptyLabel.textColor = .secondaryLabelColor
        emptyLabel.font = .systemFont(ofSize: 13)
        emptyLabel.isHidden = false

        for child in [title, searchField, scrollView, emptyLabel] {
            child.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(child)
        }
        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: view.topAnchor, constant: 16),
            title.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            title.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -16),
            searchField.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 12),
            searchField.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            searchField.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            searchField.heightAnchor.constraint(equalToConstant: 28),
            scrollView.topAnchor.constraint(equalTo: searchField.bottomAnchor, constant: 10),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -8),
            emptyLabel.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor),
        ])
        searchField.nextKeyView = tableView
        tableView.nextKeyView = searchField
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        view.window?.makeFirstResponder(searchField)
        if let index = candidates.firstIndex(where: { $0.id == currentID }) {
            tableView.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
            tableView.scrollRowToVisible(index)
        }
    }

    func loadCandidates(_ candidates: [AppCandidate]) {
        allCandidates = candidates
        isLoading = false
        filterChanged()
    }

    @objc private func filterChanged() {
        guard !isLoading else {
            emptyLabel.stringValue = "正在读取已安装的应用…"
            emptyLabel.isHidden = false
            return
        }
        let text = searchField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        candidates = allCandidates.filter {
            text.isEmpty || $0.name.localizedCaseInsensitiveContains(text) || $0.id.localizedCaseInsensitiveContains(text)
        }
        tableView.deselectAll(nil)
        tableView.reloadData()
        emptyLabel.stringValue = allCandidates.isEmpty ? "未找到已安装的应用" : "没有匹配的应用"
        emptyLabel.isHidden = !candidates.isEmpty
        if !candidates.isEmpty {
            let preferredIndex = candidates.firstIndex(where: { $0.id == currentID }) ?? 0
            tableView.selectRowIndexes(IndexSet(integer: preferredIndex), byExtendingSelection: false)
            tableView.scrollRowToVisible(preferredIndex)
        }
    }

    @objc private func chooseSelected() {
        guard candidates.indices.contains(tableView.selectedRow) else { return }
        onSelect?(candidates[tableView.selectedRow])
    }

    private func dismissPicker() {
        dismiss(nil)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        switch commandSelector {
        case #selector(NSResponder.moveDown(_:)):
            guard !candidates.isEmpty else { return true }
            if tableView.selectedRow < 0 {
                tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            }
            view.window?.makeFirstResponder(tableView)
            return true
        case #selector(NSResponder.insertNewline(_:)):
            chooseSelected()
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            dismissPicker()
            return true
        default:
            return false
        }
    }

    func numberOfRows(in tableView: NSTableView) -> Int { candidates.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let candidate = candidates[row]
        let cell = NSTableCellView()
        let icon = NSImageView(image: candidate.icon())
        let name = NSTextField(labelWithString: candidate.name)
        let checkmark = NSImageView()
        checkmark.image = candidate.id == currentID
            ? NSImage(systemSymbolName: "checkmark", accessibilityDescription: "当前默认应用") : nil
        checkmark.contentTintColor = .controlAccentColor
        name.font = .systemFont(ofSize: 13)
        name.lineBreakMode = .byTruncatingTail
        for child in [icon, name, checkmark] {
            child.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(child)
        }
        cell.textField = name
        cell.imageView = icon
        cell.toolTip = candidate.id
        cell.setAccessibilityElement(true)
        cell.setAccessibilityLabel("\(candidate.name)\(candidate.id == currentID ? "，当前默认应用" : "")")
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 8),
            icon.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 22),
            icon.heightAnchor.constraint(equalToConstant: 22),
            name.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 10),
            name.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            name.trailingAnchor.constraint(lessThanOrEqualTo: checkmark.leadingAnchor, constant: -8),
            checkmark.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -10),
            checkmark.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            checkmark.widthAnchor.constraint(equalToConstant: 16),
        ])
        return cell
    }
}

private final class PickerTableView: NSTableView {
    var onConfirm: (() -> Void)?
    var onCancel: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 36, 49: onConfirm?()
        case 53: onCancel?()
        default: super.keyDown(with: event)
        }
    }
}
