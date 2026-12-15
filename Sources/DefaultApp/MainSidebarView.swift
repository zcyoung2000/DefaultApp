import SwiftUI

struct MainSidebarView: View {
    @ObservedObject var viewModel: MainViewModel
    var body: some View {
        let counts = viewModel.sidebarCounts
        List(selection: $viewModel.sidebarSelection) {
            Section("文件类型") {
                ForEach(FileType.Category.allCases) { category in
                    row(.category(category), category.symbolName, counts[category, default: 0])
                }
            }
            Section("网络协议") { row(.schemes, "link", viewModel.schemeCount) }
        }.listStyle(.sidebar)
    }
    private func row(_ selection: SidebarSelection, _ symbol: String, _ count: Int) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).symbolRenderingMode(.hierarchical).font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary).frame(width: 20).accessibilityHidden(true)
            Text(selection.title).font(.system(size: 13.5)).lineLimit(1)
            Spacer(minLength: 6)
            if count > 0 || selection == .category(.all) {
                Text(count, format: .number).font(.system(size: 12)).foregroundStyle(.tertiary).monospacedDigit()
            }
        }.padding(.vertical, 2).tag(selection).accessibilityElement(children: .combine)
    }
}
