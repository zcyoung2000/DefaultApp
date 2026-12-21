import SwiftUI

struct MainSidebarView: View {
    @ObservedObject var viewModel: MainViewModel
    @Environment(\.controlActiveState) private var controlActiveState

    var body: some View {
        let counts = viewModel.sidebarCounts
        List(selection: $viewModel.sidebarSelection) {
            Section("文件类型") {
                ForEach(FileType.Category.allCases) { category in
                    row(.category(category), category.iconGlyph, counts[category, default: 0])
                }
            }
            Section("网络协议") {
                row(.schemes, .link, viewModel.schemeCount)
            }
        }
        .listStyle(.sidebar)
    }

    private func row(_ selection: SidebarSelection, _ glyph: IconGlyph, _ count: Int) -> some View {
        let selected = viewModel.sidebarSelection == selection
        let isSelectedInKeyWindow = selected && controlActiveState == .key
        return HStack(spacing: 9) {
            SidebarIconBadge(glyph: glyph, isSelectedInKeyWindow: isSelectedInKeyWindow)
            Text(selection.title)
                .font(.system(size: 13, weight: selected ? .medium : .regular))
                .lineLimit(1)
            Spacer(minLength: 6)
            if count > 0 || selection == .category(.all) {
                Text(count, format: .number)
                    .font(.system(size: 11.5))
                    .foregroundStyle(isSelectedInKeyWindow ? Color.white.opacity(0.85) : Color.secondary)
                    .monospacedDigit()
            }
        }
        .padding(.vertical, 3)
        .tag(selection)
        .accessibilityElement(children: .combine)
    }
}
