import AppKit
import SwiftUI

/// 保留系统弹出层的定位和关闭行为，内容由 SwiftUI 绘制。
final class AppPickerPopover: NSPopover {
    private let model: AppPickerModel

    init(title: String, current: AppCandidate?, onSelect: @escaping (AppCandidate) -> Void) {
        model = AppPickerModel(currentID: current?.id)
        super.init()
        behavior = .transient
        animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        model.onSelect = { [weak self] candidate in
            self?.close()
            onSelect(candidate)
        }
        model.onCancel = { [weak self] in self?.close() }
        contentViewController = NSHostingController(rootView: AppPickerView(title: title, model: model))
        contentSize = NSSize(width: 340, height: 420)
    }

    func loadCandidates(_ candidates: [AppCandidate], recommendedIDs: Set<String>) {
        model.loadCandidates(candidates, recommendedIDs: recommendedIDs)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
