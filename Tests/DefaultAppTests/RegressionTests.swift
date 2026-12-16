import Foundation
import XCTest
@testable import DefaultApp

@MainActor
final class AppPickerModelTests: XCTestCase {
    func testScopeSearchAndCancelPreservePickerBehavior() {
        let current = AppCandidate(id: "org.example.First", name: "First", path: "")
        let other = AppCandidate(id: "org.example.Second", name: "Editor", path: "")
        let picker = AppPickerModel(currentID: current.id)
        let generation = picker.beginPresentation(currentID: current.id)
        picker.loadCandidates([other, current], recommendedIDs: [], for: generation)
        XCTAssertEqual(picker.candidates, [current])
        picker.showsAllApps = true
        XCTAssertEqual(picker.selection, current.id)
        picker.query = "  SECOND "
        XCTAssertEqual(picker.selection, other.id)
        picker.query = "absent"
        XCTAssertNil(picker.selection)
        picker.query = "editor"
        var cancelled = 0
        picker.onCancel = { cancelled += 1 }
        picker.onSelect = { _ in XCTFail("Cancelled picker must not submit a selection") }
        picker.cancel()
        picker.cancel()
        picker.confirmSelection()
        XCTAssertEqual(cancelled, 1)
    }

    func testPickerCanSelectAgainAfterItIsPresentedAgain() {
        let model = AppPickerModel(currentID: "org.example.First")
        let first = AppCandidate(id: "org.example.First", name: "First", path: "/Applications/First.app")
        let second = AppCandidate(id: "org.example.Second", name: "Second", path: "/Applications/Second.app")
        var selections: [String] = []
        model.onSelect = { selections.append($0.id) }

        let firstGeneration = model.beginPresentation(currentID: first.id)
        model.loadCandidates([first, second], recommendedIDs: [first.id, second.id], for: firstGeneration)
        model.choose(first)
        let secondGeneration = model.beginPresentation(currentID: second.id)
        model.loadCandidates([first, second], recommendedIDs: [first.id, second.id], for: secondGeneration)
        model.choose(second)

        XCTAssertEqual(selections, [first.id, second.id])
        XCTAssertEqual(model.currentID, second.id)
    }

    func testLateCandidateResultsFromAnOlderPresentationAreIgnored() {
        let model = AppPickerModel(currentID: nil)
        let olderGeneration = model.beginPresentation(currentID: nil)
        let currentGeneration = model.beginPresentation(currentID: nil)
        let candidate = AppCandidate(id: "org.example.App", name: "App", path: "/Applications/App.app")

        model.loadCandidates([candidate], recommendedIDs: [candidate.id], for: olderGeneration)
        XCTAssertTrue(model.isLoading)
        XCTAssertTrue(model.candidates.isEmpty)

        model.loadCandidates([candidate], recommendedIDs: [candidate.id], for: currentGeneration)
        XCTAssertFalse(model.isLoading)
        XCTAssertEqual(model.candidates.map(\.id), [candidate.id])
    }

    func testCurrentApplicationMatchingIsCaseInsensitive() {
        let model = AppPickerModel(currentID: "ORG.EXAMPLE.APP")
        let app = AppCandidate(id: "org.example.app", name: "App", path: "/Applications/App.app")
        let request = model.beginPresentation(currentID: "ORG.EXAMPLE.APP")
        model.loadCandidates([app], recommendedIDs: [], for: request)

        XCTAssertEqual(model.selection, app.id)
        XCTAssertTrue(model.selectedIsCurrent)
    }
}

@MainActor
final class MainViewModelTests: XCTestCase {
    func testSearchUpdatesAfterFileAndSchemeChanges() throws {
        let model = AppModel()
        let viewModel = MainViewModel(appModel: model)
        let editor = AppCandidate(id: "org.example.Editor", name: "FixtureEditor", path: "")
        let text = try XCTUnwrap(model.fileTypes.first { $0.fileExtension == "txt" })
        viewModel.query = "  fixtureeditor  "
        XCTAssertTrue(viewModel.sortedVisibleRows.isEmpty)
        XCTAssertEqual(viewModel.schemeCount, 0)

        model.stage(handler: editor, for: text)
        XCTAssertEqual(viewModel.sidebarCounts[.all], 1)
        XCTAssertEqual(viewModel.sidebarCounts[.document], 1)
        XCTAssertEqual(viewModel.sidebarCounts[.image], 0)
        XCTAssertEqual(viewModel.sortedVisibleRows.map(\.id), [text.id])

        model.stageScheme(handler: editor, scheme: "http")
        XCTAssertEqual(viewModel.schemeCount, 1)
        viewModel.sidebarSelection = .schemes
        XCTAssertEqual(viewModel.sortedVisibleRows.count, model.schemes.count)
        viewModel.query = "fixtureeditor"
        XCTAssertEqual(viewModel.sortedVisibleRows.map(\.fileExtension), ["http"])

        model.discardStagedChanges()
        XCTAssertEqual(viewModel.sidebarCounts[.all], 0)
        XCTAssertTrue(viewModel.sortedVisibleRows.isEmpty)
    }

    func testSortedRowsFollowCategoryAndDirection() {
        let model = AppModel()
        let viewModel = MainViewModel(appModel: model)
        let images = model.fileTypes.filter { $0.category == .image }.map(\.fileExtension).sorted {
            $0.localizedStandardCompare($1) == .orderedAscending
        }
        viewModel.sidebarSelection = .category(.image)
        XCTAssertEqual(viewModel.sortedVisibleRows.map(\.fileExtension), images)
        viewModel.toggleSortOrder()
        XCTAssertEqual(viewModel.sortedVisibleRows.map(\.fileExtension), Array(images.reversed()))
        XCTAssertEqual(viewModel.sidebarCounts[.all], model.fileTypes.count)
    }
}

@MainActor
final class AppModelTests: XCTestCase {
    func testRestagingHandlerKeepsSinglePendingChange() throws {
        let model = AppModel()
        let fileType = try XCTUnwrap(model.fileTypes.first)
        let original = AppCandidate(id: "org.example.Original", name: "Original", path: "")
        let changed = AppCandidate(id: "org.example.Changed", name: "Changed", path: "")
        model.stage(handler: original, for: fileType)
        XCTAssertEqual(model.pendingChangeCount, 1)
        model.stage(handler: changed, for: fileType)
        XCTAssertEqual(model.pendingChangeCount, 1)
        XCTAssertTrue(model.isStaged(fileType))
    }

    func testStagingOneExtensionUpdatesItsUTTypeAliasesAsOneChange() throws {
        let model = AppModel()
        let jpeg = try XCTUnwrap(model.fileTypes.first { $0.fileExtension == "jpg" })
        let jpg = try XCTUnwrap(model.fileTypes.first { $0.fileExtension == "jpeg" })
        let yaml = try XCTUnwrap(model.fileTypes.first { $0.fileExtension == "yaml" })
        let yml = try XCTUnwrap(model.fileTypes.first { $0.fileExtension == "yml" })
        let editor = AppCandidate(id: "org.example.Editor", name: "Editor", path: "")

        model.stage(handler: editor, for: jpeg)
        XCTAssertEqual(model.pendingChangeCount, 1)
        XCTAssertEqual(model.fileTypes.first { $0.id == jpeg.id }?.handler, editor)
        XCTAssertEqual(model.fileTypes.first { $0.id == jpg.id }?.handler, editor)
        XCTAssertTrue(model.isStaged(jpeg))
        XCTAssertTrue(model.isStaged(jpg))

        model.stage(handler: editor, for: yaml)
        XCTAssertEqual(model.pendingChangeCount, 2)
        XCTAssertEqual(model.fileTypes.first { $0.id == yml.id }?.handler, editor)
        XCTAssertTrue(model.isStaged(yml))
    }
}

final class AppRegistryTests: XCTestCase {
    func testChangingAndRemovingStagedHandlerRebuildsCandidates() throws {
        defer { AppRegistry.invalidate() }
        var row = try XCTUnwrap(AppCatalog.fileTypes().first)
        let initial = AppRegistry.candidates(for: row)
        let staged = AppCandidate(id: UUID().uuidString, name: "External", path: "")
        row.handler = staged
        let changed = AppRegistry.candidates(for: row)
        XCTAssertEqual(changed.apps.filter { $0.id == staged.id }, [staged])
        XCTAssertEqual(AppRegistry.candidates(for: row).apps, changed.apps)
        row.handler = nil
        XCTAssertEqual(AppRegistry.candidates(for: row).apps, initial.apps)
        AppRegistry.invalidate()
        let rebuilt = AppRegistry.candidates(for: row)
        XCTAssertEqual(rebuilt.apps, initial.apps)
        XCTAssertEqual(rebuilt.recommendedIDs, initial.recommendedIDs)
    }
}
