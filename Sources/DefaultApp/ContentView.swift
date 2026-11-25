import AppKit

final class ContentView: NSView {
    private var model: AppModel?

    private let searchField = NSSearchField()
    private let discardButton = NSButton(title: "撤销更改", target: nil, action: nil)
    private let applyButton = NSButton(title: "应用更改", target: nil, action: nil)
    private let scrollView = NSScrollView()
    private let tableView = TypeTableView()
    private let titleLabel = NSTextField(labelWithString: "全部类型")
    private let subtitleLabel = NSTextField(labelWithString: "选择一项即可更改它的默认打开应用")
    private let emptyLabel = NSTextField(labelWithString: "没有匹配的类型\n试试其他关键词，或切换侧边栏分类")
    private let statusIcon = NSImageView()
    private let statusLabel = NSTextField(labelWithString: "")

    private var statusResetWorkItem: DispatchWorkItem?
    private var appPicker: AppPickerPopover?

    private var rows: [FileType] = []
    private var currentCategory: FileType.Category = .all
    private var showsSchemes = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        build()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func build() {
        wantsLayer = true
        layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor

        searchField.translatesAutoresizingMaskIntoConstraints = false
        searchField.placeholderString = "搜索扩展名、类型或应用"
        searchField.setAccessibilityLabel("搜索扩展名、类型或当前默认应用")
        searchField.font = NSFont.systemFont(ofSize: 13)
        searchField.sendsWholeSearchString = false
        searchField.target = self
        searchField.action = #selector(searchChanged)

        discardButton.translatesAutoresizingMaskIntoConstraints = false
        discardButton.bezelStyle = .rounded
        discardButton.controlSize = .large
        discardButton.font = NSFont.systemFont(ofSize: 12.5)
        discardButton.target = self
        discardButton.action = #selector(discardClicked)
        discardButton.isEnabled = false
        discardButton.setAccessibilityLabel("撤销所有尚未应用的更改")

        applyButton.translatesAutoresizingMaskIntoConstraints = false
        applyButton.bezelStyle = .rounded
        applyButton.controlSize = .large
        applyButton.font = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
        applyButton.target = self
        applyButton.action = #selector(applyClicked)
        applyButton.isEnabled = false
        applyButton.setAccessibilityLabel("将暂存的更改应用到系统默认应用")

        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.headerView = nil
        tableView.setAccessibilityLabel("默认应用列表")
        tableView.rowHeight = 44
        tableView.intercellSpacing = NSSize(width: 0, height: 0)
        tableView.selectionHighlightStyle = .regular
        tableView.backgroundColor = .clear
        tableView.usesAlternatingRowBackgroundColors = false
        tableView.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.action = #selector(rowClicked)
        tableView.onActivate = { [weak self] row in
            self?.activateRow(row)
        }
        tableView.allowsEmptySelection = true
        // 关键：行内所有子控件都不能拦截鼠标，否则点击落不到表格上。
        tableView.style = .fullWidth
        tableView.selectionHighlightStyle = .none

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("main"))
        column.resizingMask = .autoresizingMask
        column.width = 600
        tableView.addTableColumn(column)

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.contentInsets = NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)

        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        emptyLabel.font = NSFont.systemFont(ofSize: 13)
        emptyLabel.textColor = .secondaryLabelColor
        emptyLabel.alignment = .center
        emptyLabel.maximumNumberOfLines = 2
        emptyLabel.lineBreakMode = .byWordWrapping
        emptyLabel.isHidden = true

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = NSFont.systemFont(ofSize: 20, weight: .semibold)
        titleLabel.textColor = .labelColor

        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        subtitleLabel.font = NSFont.systemFont(ofSize: 12, weight: .regular)
        subtitleLabel.textColor = .secondaryLabelColor

        statusIcon.translatesAutoresizingMaskIntoConstraints = false
        statusIcon.imageScaling = .scaleProportionallyDown
        statusIcon.setContentHuggingPriority(.required, for: .horizontal)
        statusIcon.setAccessibilityElement(false)

        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        statusLabel.font = NSFont.systemFont(ofSize: 12)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.lineBreakMode = .byTruncatingTail
        statusLabel.setAccessibilityElement(true)
        statusLabel.setAccessibilityRole(.staticText)

        addSubview(searchField)
        addSubview(discardButton)
        addSubview(applyButton)
        addSubview(scrollView)
        addSubview(emptyLabel)

        let toolbar = NSStackView()
        toolbar.translatesAutoresizingMaskIntoConstraints = false
        toolbar.orientation = .horizontal
        toolbar.alignment = .centerY
        toolbar.spacing = 8
        toolbar.addArrangedSubview(searchField)
        toolbar.addArrangedSubview(discardButton)
        toolbar.addArrangedSubview(applyButton)
        // 搜索框占据剩余宽度，按钮保持自身大小。
        toolbar.setCustomSpacing(0, after: searchField)
        searchField.setContentHuggingPriority(.defaultLow, for: .horizontal)
        discardButton.setContentHuggingPriority(.required, for: .horizontal)
        applyButton.setContentHuggingPriority(.required, for: .horizontal)
        addSubview(toolbar)
        addSubview(titleLabel)
        addSubview(subtitleLabel)
        addSubview(statusIcon)
        addSubview(statusLabel)

        NSLayoutConstraint.activate([
            searchField.heightAnchor.constraint(equalToConstant: 28),

            titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 46),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 3),
            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),

            // 工具栏低于标题栏和标题区，留出清楚的呼吸空间。
            toolbar.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 14),
            toolbar.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            toolbar.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),

            scrollView.topAnchor.constraint(equalTo: toolbar.bottomAnchor, constant: 12),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: statusLabel.topAnchor, constant: -4),

            statusIcon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            statusIcon.centerYAnchor.constraint(equalTo: statusLabel.centerYAnchor),
            statusIcon.widthAnchor.constraint(equalToConstant: 14),
            statusIcon.heightAnchor.constraint(equalToConstant: 14),
            statusLabel.leadingAnchor.constraint(equalTo: statusIcon.trailingAnchor, constant: 7),
            statusLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            statusLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10),
            statusLabel.heightAnchor.constraint(equalToConstant: 18),

            emptyLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    func configure(model: AppModel) {
        self.model = model
        model.onChange = { [weak self] in
            self?.render()
        }
        if !model.isDutiAvailable {
            showStatus("未找到 duti。请在终端运行 brew install duti，然后重新打开应用。", symbol: "exclamationmark.triangle.fill", color: .systemOrange, persists: true)
        }
    }

    /// 窗口上屏后再渲染，避免离屏状态下加载图标卡住。
    func renderIfNeeded() {
        render()
    }

    func select(category: FileType.Category) {
        currentCategory = category
        showsSchemes = false
        render()
    }

    func showSchemes() {
        showsSchemes = true
        render()
    }

    @objc private func searchChanged() {
        render()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.command), event.charactersIgnoringModifiers?.lowercased() == "f" {
            window?.makeFirstResponder(searchField)
            return true
        }
        if event.keyCode == 36,
           window?.firstResponder === tableView,
           tableView.selectedRow >= 0 {
            activateRow(tableView.selectedRow)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func cancelOperation(_ sender: Any?) {
        guard !searchField.stringValue.isEmpty else { return }
        searchField.stringValue = ""
        render()
    }

    @objc private func rowClicked() {
        activateRow(tableView.clickedRow)
    }

    private func activateRow(_ row: Int) {
        guard row >= 0, row < rows.count else { return }
        let type = rows[row]
        let rowView = tableView.view(atColumn: 0, row: row, makeIfNecessary: false) ?? tableView
        openPicker(for: type, sourceView: rowView)
    }

    @objc private func discardClicked() {
        model?.discardStagedChanges()
    }

    @objc private func applyClicked() {
        guard let model else { return }
        if case let .failure(error) = model.applyAll() {
            showError(error)
            return
        }
        showStatus("更改已应用到系统默认应用。", symbol: "checkmark.circle.fill", color: .systemGreen)
    }

    private func render() {
        guard let model else { return }

        if model.isDutiAvailable, model.lastLoadError != nil {
            showStatus("部分项目读取失败，已在列表中标出；其他项目仍可正常使用。", symbol: "exclamationmark.triangle.fill", color: .systemOrange, persists: true)
        }

        titleLabel.stringValue = showsSchemes ? "URL Scheme" : currentCategory.rawValue
        let sectionDescription = showsSchemes
            ? "选择用于打开网页、邮件和其他链接的默认应用"
            : "选择一项即可更改它的默认打开应用"
        subtitleLabel.stringValue = model.hasPendingChanges
            ? "\(sectionDescription) · \(model.pendingChangeCount) 项待应用"
            : sectionDescription

        guard model.isDutiAvailable else {
            rows = []
            tableView.reloadData()
            updateEmptyState()
            applyButton.keyEquivalent = ""
            applyButton.isEnabled = false
            discardButton.isEnabled = false
            return
        }

        let searchText = searchField.stringValue.trimmingCharacters(in: .whitespaces)

        if showsSchemes {
            var visibleSchemes = model.schemes
            if !searchText.isEmpty {
                visibleSchemes = visibleSchemes.filter {
                    $0.name.localizedCaseInsensitiveContains(searchText)
                        || ($0.handler?.name.localizedCaseInsensitiveContains(searchText) ?? false)
                }
            }
            rows = visibleSchemes.map {
                var row = FileType(
                    id: "scheme:" + $0.name,
                    fileExtension: $0.name,
                    utiIdentifier: "",
                    typeName: "URL Scheme",
                    category: .all,
                    handler: $0.handler
                )
                row.isLoaded = model.schemeLoaded.contains($0.name)
                row.hasLoadError = model.lastLoadError != nil && !row.isLoaded
                return row
            }
            tableView.reloadData()
            updateEmptyState()
            applyButton.title = model.hasPendingChanges
                ? "应用更改 \(model.pendingChangeCount)"
                : "应用更改"
            applyButton.isEnabled = model.hasPendingChanges
            applyButton.keyEquivalent = model.hasPendingChanges ? "\r" : ""
            discardButton.isEnabled = model.hasPendingChanges
            return
        }

        var visible = model.fileTypes
        if currentCategory != .all {
            visible = visible.filter { $0.category == currentCategory }
        }
        if !searchText.isEmpty {
            visible = visible.filter {
                $0.fileExtension.localizedCaseInsensitiveContains(searchText)
                    || $0.typeName.localizedCaseInsensitiveContains(searchText)
                    || ($0.handler?.name.localizedCaseInsensitiveContains(searchText) ?? false)
            }
        }

        rows = visible
        tableView.reloadData()
        updateEmptyState()

        applyButton.title = model.hasPendingChanges ? "应用更改 \(model.pendingChangeCount)" : "应用更改"
        applyButton.isEnabled = model.hasPendingChanges
        applyButton.keyEquivalent = model.hasPendingChanges ? "\r" : ""
        discardButton.isEnabled = model.hasPendingChanges
    }

    private func updateEmptyState() {
        emptyLabel.isHidden = !rows.isEmpty
        if rows.isEmpty {
            if model?.isDutiAvailable == false {
                emptyLabel.stringValue = "需要安装 duti 才能读取默认应用\n请在终端运行 brew install duti，然后重新打开应用"
            } else {
                emptyLabel.stringValue = searchField.stringValue.trimmingCharacters(in: .whitespaces).isEmpty
                    ? "这里暂时没有可显示的项目"
                    : "没有匹配的项目\n试试其他关键词，或切换侧边栏分类"
            }
        }
    }

    private func showStatus(
        _ message: String,
        symbol: String,
        color: NSColor,
        persists: Bool = false
    ) {
        statusResetWorkItem?.cancel()
        statusLabel.stringValue = message
        statusLabel.textColor = color
        statusIcon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 12, weight: .semibold))
        statusIcon.contentTintColor = color
        statusIcon.isHidden = false
        statusLabel.isHidden = false

        guard !persists else { return }
        let workItem = DispatchWorkItem { [weak self] in
            self?.statusLabel.stringValue = ""
            self?.statusIcon.image = nil
            self?.statusIcon.isHidden = true
        }
        statusResetWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: workItem)
    }

    private func showError(_ error: Error) {
        guard let window else { return }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "无法应用更改"
        switch error as? DutiError {
        case .missingBinary:
            alert.informativeText = "请先安装 duti：打开终端并运行 brew install duti，然后重新打开应用。"
        case .failed:
            alert.informativeText = "请确认目标应用仍已安装，然后重试。暂存的更改会保留。"
        case nil:
            alert.informativeText = "请重试。暂存的更改会保留。"
        }
        alert.addButton(withTitle: "好")
        alert.beginSheetModal(for: window, completionHandler: nil)
        showStatus("应用失败；暂存的更改仍保留，可以修复问题后重试。", symbol: "exclamationmark.triangle.fill", color: .systemOrange, persists: true)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
    }
}

private final class TypeTableView: NSTableView {
    var onActivate: ((Int) -> Void)?

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 36 || event.keyCode == 49 {
            if selectedRow >= 0 {
                onActivate?(selectedRow)
            } else {
                super.keyDown(with: event)
            }
        } else {
            super.keyDown(with: event)
        }
    }
}

// MARK: - NSTableView 数据与视图

extension ContentView: NSTableViewDataSource, NSTableViewDelegate {
    func numberOfRows(in tableView: NSTableView) -> Int {
        rows.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let type = rows[row]
        let identifier = NSUserInterfaceItemIdentifier("TypeRow")
        let rowView = tableView.makeView(withIdentifier: identifier, owner: nil) as? TypeRow
            ?? TypeRow(fileType: type)

        let staged = type.id.hasPrefix("scheme:")
            ? (model?.isSchemeStaged(type.fileExtension) ?? false)
            : (model?.isStaged(type) ?? false)
        rowView.configure(type: type, staged: staged)
        rowView.onMenuRequest = { [weak self] in
            self?.openPicker(for: type, sourceView: rowView)
        }
        return rowView
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        true
    }

    func openPicker(for type: FileType, sourceView: NSView) {
        guard let model else { return }
        appPicker?.close()
        let isScheme = showsSchemes
        let picker = AppPickerPopover(
            title: isScheme ? type.fileExtension : "." + type.fileExtension,
            current: type.handler
        ) { picked in
            if isScheme {
                model.stageScheme(handler: picked, scheme: type.fileExtension)
            } else {
                model.stage(handler: picked, for: type)
            }
        }
        appPicker = picker
        picker.show(relativeTo: NSRect(
            x: sourceView.bounds.maxX - 180,
            y: sourceView.bounds.midY - 12,
            width: 160,
            height: 24
        ), of: sourceView, preferredEdge: .minY)
        DispatchQueue.global(qos: .userInitiated).async { [weak picker] in
            let candidates = AppRegistry.candidates(for: type, isScheme: isScheme)
            DispatchQueue.main.async {
                picker?.loadCandidates(candidates.apps, recommendedIDs: candidates.recommendedIDs)
            }
        }
    }
}
