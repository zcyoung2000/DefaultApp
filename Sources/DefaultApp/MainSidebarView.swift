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
            Section("网络协议") { row(.schemes, .link, viewModel.schemeCount) }
        }.listStyle(.sidebar)
    }
    private func row(_ selection: SidebarSelection, _ glyph: IconGlyph, _ count: Int) -> some View {
        let selected = viewModel.sidebarSelection == selection
        let iconColor: Color = selected && controlActiveState == .key
            ? .white
            : Color.primary.opacity(0.72)
        return HStack(spacing: 8) {
            SymbolIconView(glyph: glyph, size: 14, color: iconColor)
                .frame(width: 20)
            Text(selection.title).font(.system(size: 13.5)).lineLimit(1)
            Spacer(minLength: 6)
            if count > 0 || selection == .category(.all) {
                Text(count, format: .number).font(.system(size: 12)).foregroundStyle(.tertiary).monospacedDigit()
            }
        }.padding(.vertical, 2).tag(selection).accessibilityElement(children: .combine)
    }
}
