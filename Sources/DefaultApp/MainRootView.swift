import SwiftUI

struct MainRootView: View {
    @ObservedObject var viewModel: MainViewModel
    var body: some View {
        NavigationSplitView(columnVisibility: $viewModel.sidebarVisibility) {
            MainSidebarView(viewModel: viewModel).navigationSplitViewColumnWidth(min: 200, ideal: 225, max: 280)
        } detail: { MainDetailView(viewModel: viewModel) }
        .navigationSplitViewStyle(.balanced)
        .alert("无法应用更改", isPresented: Binding(get: { viewModel.errorMessage != nil }, set: {
            if !$0 { viewModel.errorMessage = nil }
        })) {
            Button("好", role: .cancel) { viewModel.errorMessage = nil }.focusEffectDisabled()
        } message: { Text(viewModel.errorMessage ?? "") }
        .onAppear(perform: viewModel.start)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            if !viewModel.isDutiAvailable { viewModel.refresh() }
            else { Task.detached { AppRegistry.invalidate() } }
        }
    }
}
