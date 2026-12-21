import SwiftUI

struct FileTypeTableView: View {
    @ObservedObject var viewModel: MainViewModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var hoveredRowID: String?
    @State private var hoveredPickerID: String?
    @State private var isSortHovered = false

    private static let pickerWidth: CGFloat = 216
    private static let cardCornerRadius: CGFloat = 12

    var body: some View {
        let rows = viewModel.sortedVisibleRows
        Group {
            if rows.isEmpty {
                ContentUnavailableView {
                    Label("没有匹配的类型", systemImage: "magnifyingglass")
                } description: {
                    Text("请尝试其他扩展名、类型名称或应用名称。")
                } actions: {
                    if !viewModel.query.isEmpty {
                        Button("清除搜索") { viewModel.query = "" }.focusEffectDisabled()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    groupedCard(rows)
                        .frame(maxWidth: 940)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 24)
                        .padding(.top, 4)
                        .padding(.bottom, 24)
                }
                .scrollIndicators(.visible)
                .scrollEdgeEffectStyle(.hard, for: .top)
                .safeAreaBar(edge: .top, spacing: 0) {
                    sectionHeader
                        .frame(maxWidth: 940)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 24)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: viewModel.selection) { clearHover() }
        .onChange(of: viewModel.query) { clearHover() }
        .onChange(of: viewModel.pickerRequest?.id) { clearHover() }
    }

    private func clearHover() {
        hoveredRowID = nil
        hoveredPickerID = nil
    }

    private var sectionHeader: some View {
        HStack(spacing: 12) {
            sortButton
            Spacer(minLength: 12)
            Text("默认打开应用")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: Self.pickerWidth, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 8)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("文件类型列表表头")
    }

    private var sortButton: some View {
        Button(action: viewModel.toggleSortOrder) {
            HStack(spacing: 5) {
                Text(viewModel.selection == .schemes ? "协议" : "扩展名")
                Image(systemName: viewModel.isSortDescending ? "chevron.down" : "chevron.up")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(isSortHovered ? .secondary : .tertiary)
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(isSortHovered ? .primary : .secondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(isSortHovered ? 0.06 : 0))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.leading, -7)
        .focusable(false)
        .focusEffectDisabled()
        .onHover { isSortHovered = $0 }
        .help("点击切换升序或降序排列")
        .accessibilityLabel("按扩展名排序，\(viewModel.isSortDescending ? "降序" : "升序")")
    }

    private func groupedCard(_ rows: [FileType]) -> some View {
        let lastID = rows.last?.id
        let cardShape = RoundedRectangle(cornerRadius: Self.cardCornerRadius, style: .continuous)
        let cardFill: Color = colorScheme == .dark ? Color.white.opacity(0.055) : Color.white
        return LazyVStack(spacing: 0) {
            ForEach(rows) { type in
                row(type, isLast: type.id == lastID)
            }
        }
        .background(cardFill, in: cardShape)
        .clipShape(cardShape)
        .overlay {
            cardShape.strokeBorder(
                colorScheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.075),
                lineWidth: 0.75
            )
        }
        .shadow(
            color: Color.black.opacity(colorScheme == .dark ? 0.24 : 0.045),
            radius: 4,
            x: 0,
            y: 1
        )
    }

    private func row(_ type: FileType, isLast: Bool) -> some View {
        let staged = viewModel.appModel.isStaged(type)
        let isPopoverOpen = viewModel.pickerRequest?.id == type.id
        let isRowHovered = hoveredRowID == type.id || isPopoverOpen
        let handler = type.handler?.name ?? (type.hasLoadError ? "读取失败" : "未设置")
        let choose = { if !viewModel.isLoading { viewModel.pickerRequest = type } }

        return HStack(spacing: 12) {
            FileTypeBadgeView(type: type, size: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(type.label)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(type.displayName)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .help(type.displayName)
            }
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

            if staged {
                stagedBadge
            }

            handlerButton(type, staged: staged, isPopoverOpen: isPopoverOpen, choose: choose)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: 50)
        .background(Color.primary.opacity(isRowHovered ? 0.025 : 0))
        .contentShape(Rectangle())
        .onHover { hovering in
            if hovering {
                hoveredRowID = type.id
            } else if hoveredRowID == type.id {
                hoveredRowID = nil
            }
        }
        .focusable(false)
        .focusEffectDisabled()
        .onTapGesture(count: 2, perform: choose)
        .contextMenu { Button("选择默认打开应用…", action: choose) }
        .overlay(alignment: .bottom) {
            if !isLast {
                Divider()
                    .opacity(colorScheme == .dark ? 0.45 : 0.55)
                    .padding(.leading, 56)
                    .padding(.trailing, 14)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(type.label)，当前默认应用 \(handler)\(staged ? "，更改尚未应用" : "")")
    }

    private var stagedBadge: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(Color.orange)
                .frame(width: 5, height: 5)
            Text("待应用")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.orange)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(.orange.opacity(colorScheme == .dark ? 0.18 : 0.11), in: Capsule())
        .overlay {
            Capsule().strokeBorder(.orange.opacity(0.24), lineWidth: 0.5)
        }
        .fixedSize()
        .help("更改尚未应用")
    }

    private func handlerButton(_ type: FileType, staged: Bool, isPopoverOpen: Bool, choose: @escaping () -> Void) -> some View {
        let title = type.handler?.name ?? (type.hasLoadError ? "读取失败" : type.isLoaded ? "未设置" : "读取中…")
        let isHovered = hoveredPickerID == type.id || isPopoverOpen
        let buttonShape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        let presented = Binding(get: { viewModel.pickerRequest?.id == type.id }, set: { visible in
            if !visible, viewModel.pickerRequest?.id == type.id { viewModel.pickerRequest = nil }
        })

        let fillColor: Color = if staged {
            Color.orange.opacity(isHovered ? 0.13 : 0.08)
        } else if isHovered {
            Color.primary.opacity(colorScheme == .dark ? 0.11 : 0.065)
        } else {
            Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.032)
        }

        let borderColor: Color = if staged {
            Color.orange.opacity(isHovered ? 0.48 : 0.32)
        } else if isHovered {
            Color.primary.opacity(colorScheme == .dark ? 0.24 : 0.17)
        } else {
            Color.primary.opacity(colorScheme == .dark ? 0.13 : 0.085)
        }

        let chevronColor: Color = isHovered ? Color.primary.opacity(0.65) : Color.secondary.opacity(0.75)
        let titleStyle: HierarchicalShapeStyle = type.handler == nil ? .secondary : .primary

        return Button(action: choose) {
            HStack(spacing: 8) {
                handlerIcon(type).frame(width: 20, height: 20)
                Text(title)
                    .font(.system(size: 13, weight: staged ? .medium : .regular))
                    .foregroundStyle(titleStyle)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(chevronColor)
            }
            .padding(.horizontal, 9)
            .frame(width: Self.pickerWidth, height: 30)
            .background(fillColor, in: buttonShape)
            .overlay { buttonShape.strokeBorder(borderColor, lineWidth: 0.75) }
            .contentShape(buttonShape)
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .disabled(viewModel.isLoading)
        .onHover { hovering in
            if hovering {
                hoveredPickerID = type.id
            } else if hoveredPickerID == type.id {
                hoveredPickerID = nil
            }
        }
        .help(viewModel.isLoading ? "正在读取当前默认应用" : "点击选择默认打开应用")
        .accessibilityLabel("\(type.label) 的默认打开应用")
        .accessibilityValue(title)
        .popover(isPresented: presented, attachmentAnchor: .rect(.bounds), arrowEdge: .top) {
            if let request = viewModel.pickerRequest, request.id == type.id {
                AppPickerView(type: request) { viewModel.appModel.stage(handler: $0, for: request) }.id(request.id)
            }
        }
    }

    @ViewBuilder private func handlerIcon(_ type: FileType) -> some View {
        if let handler = type.handler, !handler.path.isEmpty {
            AppIconView(path: handler.path)
        } else if type.hasLoadError {
            Image(systemName: "exclamationmark.circle")
                .font(.system(size: 14))
                .foregroundStyle(.orange)
        } else if type.isLoaded {
            Image(systemName: "questionmark.circle")
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
        } else {
            ProgressView().controlSize(.small)
        }
    }
}
