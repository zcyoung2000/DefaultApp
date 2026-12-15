import Foundation
import XCTest
@testable import DefaultApp

final class DutiSetupTests: XCTestCase {
    func testExistingInstallationTakesPriorityWithoutCopying() throws {
        let fixture = try DutiFixture { _ in "#!/bin/sh\n[ \"$1\" = -V ] && echo 1.5.4" }
        defer { fixture.remove() }
        let local = fixture.directory.appending(path: "bin/duti")
        let setup = DutiSetup(externalBinaries: [fixture.executableURL], localBinary: local)
        let expected = DutiStatus.ready(fixture.executableURL, version: "1.5.4")
        XCTAssertEqual(setup.inspect(), expected)
        XCTAssertEqual(setup.install(), expected)
        XCTAssertFalse(FileManager.default.fileExists(atPath: local.path))
    }

    func testInvalidComponentDoesNotReplaceExistingFileAndCanBeRetried() throws {
        let fixture = try DutiFixture { _ in "#!/bin/sh\nexit 1" }
        defer { fixture.remove() }
        let local = fixture.directory.appending(path: "broken")
        let original = Data("unusable".utf8)
        try original.write(to: local)
        let setup = DutiSetup(externalBinaries: [], localBinary: local, bundledBinary: fixture.executableURL)
        guard case .unavailable = setup.inspect() else { return XCTFail("Expected invalid executable") }
        guard case .unavailable = setup.install() else { return XCTFail("Expected failed install") }
        XCTAssertEqual(try Data(contentsOf: local), original)
        try Data("#!/bin/sh\necho 1.5.4".utf8).write(to: fixture.executableURL)
        XCTAssertEqual(setup.install(), .ready(local, version: "1.5.4"))
    }

    @MainActor
    func testFirstLaunchInstallsAndRefreshesWithoutRestarting() async throws {
        let fixture = try DutiFixture { _ in
            """
            #!/bin/sh
            case "$1" in
                -V) echo INTERNAL ;;
                -x) exit 2 ;;
                -d) echo org.example.App ;;
                *) exit 1 ;;
            esac
            """
        }
        defer { fixture.remove() }
        let local = fixture.directory.appending(path: "User Data/bin/duti")
        let setup = DutiSetup(
            externalBinaries: [], localBinary: local, bundledBinary: fixture.executableURL, bundledVersion: "1.5.4_1"
        )
        let model = AppModel()
        let viewModel = MainViewModel(appModel: model, dutiSetup: setup)
        viewModel.start()
        try await waitUntilIdle(viewModel)
        XCTAssertEqual(viewModel.dutiStatus, .missing)
        XCTAssertFalse(FileManager.default.fileExists(atPath: local.path))
        viewModel.installDuti()
        viewModel.refresh()
        XCTAssertEqual(viewModel.dutiStatus, .installing)
        try await waitUntilIdle(viewModel)
        XCTAssertEqual(viewModel.dutiStatus, .ready(local, version: "1.5.4_1"))
        XCTAssertEqual(model.schemes.first?.handler?.id, "org.example.App")
        try FileManager.default.removeItem(at: local)
        viewModel.refresh()
        try await waitUntilIdle(viewModel)
        XCTAssertEqual(viewModel.dutiStatus, .missing)
        XCTAssertFalse(viewModel.isDutiAvailable)
    }

    @MainActor
    private func waitUntilIdle(_ viewModel: MainViewModel) async throws {
        let deadline = ContinuousClock.now + .seconds(15)
        while viewModel.isLoading {
            guard ContinuousClock.now < deadline else { return XCTFail("Timed out waiting for duti") }
            try await Task.sleep(for: .milliseconds(10))
        }
    }
}

final class DutiClientTests: XCTestCase {
    func testSchemeWriteVerifiesWithDutiEvenWhenSystemLookupIsEnabled() throws {
        let fixture = try DutiFixture { directory in
            """
            #!/bin/sh
            case "$1" in
                -s) exit 0 ;;
                -d) printf '%s\\n' "$@" > '\(directory.path)/arguments'; echo org.example.Verified ;;
                *) exit 1 ;;
            esac
            """
        }
        defer { fixture.remove() }
        let client = DutiClient(binaryURL: fixture.executableURL, useSystemLookup: true, useSystemSchemes: true)
        let row = FileType(name: "https", utiIdentifier: "", typeName: "URL Scheme", category: .all)
        let browser = AppCandidate(id: "org.example.Verified", name: "Verified", path: "")
        XCTAssertEqual(try client.apply(browser, to: row).id, browser.id)
        XCTAssertEqual(try fixture.contentsOfArguments(), ["-d", "https"])
    }

    func testFileHandlerCommandSetsAllRoles() throws {
        let fixture = try DutiFixture { directory in
            """
            #!/bin/sh
            printf '%s\\n' "$@" > '\(directory.appendingPathComponent("arguments").path)'
            exit 0
            """
        }
        defer { fixture.remove() }

        let client = DutiClient(binaryURL: fixture.executableURL)
        try client.setDefaultHandler(bundleID: "org.example.Sheets", forContentType: "org.example.spreadsheet")

        let arguments = try fixture.contentsOfArguments()
        XCTAssertEqual(arguments, ["-s", "org.example.Sheets", "org.example.spreadsheet", "all"])
    }

    func testExitCodeTwoIsAcceptedOnlyForMissingExtensionQueries() throws {
        let fixture = try DutiFixture { _ in
            """
            #!/bin/sh
            exit 2
            """
        }
        defer { fixture.remove() }

        let client = DutiClient(binaryURL: fixture.executableURL)

        XCTAssertNil(try client.defaultHandler(forExtension: "xlsx"))
        XCTAssertThrowsError(
            try client.setDefaultHandler(bundleID: "org.example.Sheets", forContentType: "org.example.spreadsheet")
        ) { error in
            guard case let DutiError.failed(_, status, _) = error else {
                return XCTFail("Expected a failed duti command, got \(error)")
            }
            XCTAssertEqual(status, 2)
        }
    }

    func testExtensionHandlerNameOmitsAppPackageSuffix() throws {
        let fixture = try DutiFixture { _ in
            """
            #!/bin/sh
            printf 'WPS Office.app\n/Applications/wpsoffice.app\norg.example.WPS\n'
            """
        }
        defer { fixture.remove() }

        let handler = try DutiClient(binaryURL: fixture.executableURL).defaultHandler(forExtension: "xlsx")

        XCTAssertEqual(handler?.name, "WPS Office")
        XCTAssertEqual(handler?.path, "/Applications/wpsoffice.app")
    }
}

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
}

@MainActor
final class MainViewModelTests: XCTestCase {
    func testSearchUpdatesAfterFileAndSchemeChanges() throws {
        let model = AppModel(duti: DutiClient(binaryURL: nil))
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
        let model = AppModel(duti: DutiClient(binaryURL: nil))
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
    func testSchemeWriteChecksResultAndRetainsUnconfirmedChanges() throws {
        let fixture = try DutiFixture { directory in
            """
            #!/bin/sh
            case "$1" in
                -s) printf '%s\\n' "$@" > '\(directory.path)/arguments' ;;
                -d) echo org.example.Browser ;;
                *) exit 1 ;;
            esac
            """
        }
        defer { fixture.remove() }
        let model = AppModel(duti: DutiClient(binaryURL: fixture.executableURL))
        let browser = AppCandidate(id: "org.example.Browser", name: "Browser", path: "")
        let alternate = AppCandidate(id: "org.example.Other", name: "Other", path: "")
        model.stageScheme(handler: browser, scheme: "http")
        try model.applyAll().get()
        XCTAssertEqual(try fixture.contentsOfArguments(), ["-s", browser.id, "http"])
        XCTAssertEqual(model.pendingChangeCount, 0)
        model.stageScheme(handler: alternate, scheme: "http")
        guard case let .failure(DutiError.verificationFailed(type, expected, actual)) = model.applyAll() else {
            return XCTFail("Expected the verification mismatch")
        }
        XCTAssertEqual(type, "http://")
        XCTAssertEqual(expected, alternate.id)
        XCTAssertEqual(actual, browser.id)
        XCTAssertTrue(model.isSchemeStaged("http"))
        model.discardStagedChanges()
        XCTAssertEqual(model.schemes.first { $0.name == "http" }?.handler?.id, browser.id)
        XCTAssertEqual(model.pendingChangeCount, 0)
    }

    func testReloadPreservesChangesStagedWhileItIsReading() async throws {
        let fixture = try DutiFixture { directory in
            let started = directory.appendingPathComponent("started").path
            let release = directory.appendingPathComponent("release").path
            return """
            #!/bin/sh
            if [ "$1" = "-x" ] && [ "$2" = "txt" ]; then
                touch '\(started)'
                while [ ! -f '\(release)' ]; do sleep 0.01; done
                exit 2
            fi
            if [ "$1" = "-x" ]; then exit 2; fi
            if [ "$1" = "-d" ]; then
                printf '%s: no default handler\\n' "$2" >&2
                exit 1
            fi
            exit 0
            """
        }
        defer { fixture.remove() }

        let model = AppModel(duti: DutiClient(binaryURL: fixture.executableURL))
        let reloadFinished = expectation(description: "default handlers finish loading")
        model.onChange = {
            if !model.isLoading { reloadFinished.fulfill() }
        }

        model.reload()
        let readerStarted = await fixture.waitForFile("started")
        XCTAssertTrue(readerStarted)

        let textType = try XCTUnwrap(model.fileTypes.first(where: { $0.fileExtension == "txt" }))
        let candidate = AppCandidate(id: "org.example.Editor", name: "Editor", path: "/Applications/Editor.app")
        model.stage(handler: candidate, for: textType)

        try Data().write(to: fixture.directory.appendingPathComponent("release"))
        await fulfillment(of: [reloadFinished], timeout: 30)

        XCTAssertEqual(model.fileTypes.first(where: { $0.fileExtension == "txt" })?.handler?.id, candidate.id)
        XCTAssertTrue(model.isStaged(textType))
    }

    func testRestagingOriginalHandlersClearsPendingChanges() async throws {
        let fixture = try DutiFixture { _ in
            """
            #!/bin/sh
            if [ "$1" = "-x" ]; then
                if [ "$2" = "xlsx" ]; then
                    printf 'Original App\\n/Applications/Original.app\\norg.example.Original\\n'
                    exit 0
                fi
                exit 2
            fi
            if [ "$1" = "-d" ]; then
                if [ "$2" = "http" ]; then
                    printf 'org.example.Original\\n'
                    exit 0
                fi
                printf '%s: no default handler\\n' "$2" >&2
                exit 1
            fi
            exit 0
            """
        }
        defer { fixture.remove() }

        let model = AppModel(duti: DutiClient(binaryURL: fixture.executableURL))
        let reloadFinished = expectation(description: "system defaults finish loading")
        var didFinishReload = false
        model.onChange = {
            if !model.isLoading && !didFinishReload {
                didFinishReload = true
                reloadFinished.fulfill()
            }
        }
        model.reload()
        await fulfillment(of: [reloadFinished], timeout: 30)

        guard let spreadsheet = model.fileTypes.first(where: { $0.fileExtension == "xlsx" }),
              let originalFileHandler = spreadsheet.handler,
              let httpScheme = model.schemes.first(where: { $0.name == "http" }),
              let originalSchemeHandler = httpScheme.handler else {
            return XCTFail("Expected the original file and URL scheme handlers to load")
        }
        let alternate = AppCandidate(
            id: "org.example.Alternate",
            name: "Alternate",
            path: "/Applications/Alternate.app"
        )

        model.stage(handler: alternate, for: spreadsheet)
        model.stageScheme(handler: alternate, scheme: httpScheme.name)
        XCTAssertEqual(model.pendingChangeCount, 2)

        model.stage(handler: originalFileHandler, for: spreadsheet)
        model.stageScheme(handler: originalSchemeHandler, scheme: httpScheme.name)

        XCTAssertEqual(model.pendingChangeCount, 0)
        XCTAssertFalse(model.isStaged(spreadsheet))
        XCTAssertFalse(model.isSchemeStaged(httpScheme.name))
    }

    func testPartialApplyKeepsOnlyUnconfirmedChangesPending() throws {
        let typeEntries = AppCatalog.fileTypes()
        let firstType = try XCTUnwrap(typeEntries.first)
        let secondType = try XCTUnwrap(typeEntries.dropFirst().first)
        let cases = typeEntries.map {
            "    \($0.fileExtension)) uti='\($0.utiIdentifier)' ;;"
        }.joined(separator: "\n")
        let fixture = try DutiFixture { directory in
            let mappings = directory.appendingPathComponent("mappings").path
            return """
            #!/bin/sh
            mappings='\(mappings)'
            mkdir -p "$mappings"
            case "$1" in
                -s)
                    if [ "$3" = '\(secondType.utiIdentifier)' ]; then exit 2; fi
                    printf '%s' "$2" > "$mappings/$3"
                    exit 0
                    ;;
                -x)
                    case "$2" in
            \(cases)
                    esac
                    if [ -f "$mappings/$uti" ]; then
                        handler=$(cat "$mappings/$uti")
                        printf 'Test App\\n/Applications/Test App.app\\n%s\\n' "$handler"
                        exit 0
                    fi
                    exit 2
                    ;;
                *) exit 0 ;;
            esac
            """
        }
        defer { fixture.remove() }

        let model = AppModel(duti: DutiClient(binaryURL: fixture.executableURL))
        let firstHandler = AppCandidate(id: "org.example.First", name: "First", path: "/Applications/First.app")
        let secondHandler = AppCandidate(id: "org.example.Second", name: "Second", path: "/Applications/Second.app")
        model.stage(handler: firstHandler, for: firstType)
        model.stage(handler: secondHandler, for: secondType)

        guard case let .failure(error) = model.applyAll() else {
            return XCTFail("Expected the second file type to fail")
        }

        XCTAssertFalse(model.isStaged(firstType), error.localizedDescription)
        XCTAssertTrue(model.isStaged(secondType))
        XCTAssertEqual(model.pendingChangeCount, 1)
    }

    func testApplyingHandlerUpdatesOtherExtensionsWithTheSameContentType() async throws {
        let fixture = try DutiFixture { directory in
            let mappings = directory.appendingPathComponent("mappings").path
            return """
            #!/bin/sh
            mappings='\(mappings)'
            mkdir -p "$mappings"
            if [ "$1" = "-s" ]; then
                printf '%s' "$2" > "$mappings/$3"
                exit 0
            fi
            if [ "$1" = "-x" ]; then
                case "$2" in
                    jpg|jpeg) uti='public.jpeg' ;;
                    *) exit 2 ;;
                esac
                if [ -f "$mappings/$uti" ]; then
                    handler=$(cat "$mappings/$uti")
                else
                    handler='org.example.Original'
                fi
                printf 'Test App\\n/Applications/Test App.app\\n%s\\n' "$handler"
                exit 0
            fi
            if [ "$1" = "-d" ]; then
                printf '%s: no default handler\\n' "$2" >&2
                exit 1
            fi
            exit 0
            """
        }
        defer { fixture.remove() }

        let model = AppModel(duti: DutiClient(binaryURL: fixture.executableURL))
        let reloadFinished = expectation(description: "file handlers finish loading")
        var didFinishReload = false
        model.onChange = {
            if !model.isLoading && !didFinishReload {
                didFinishReload = true
                reloadFinished.fulfill()
            }
        }
        model.reload()
        await fulfillment(of: [reloadFinished], timeout: 30)

        let jpegType = try XCTUnwrap(model.fileTypes.first(where: { $0.fileExtension == "jpeg" }))
        let jpgType = try XCTUnwrap(model.fileTypes.first(where: { $0.fileExtension == "jpg" }))
        XCTAssertEqual(jpegType.utiIdentifier, jpgType.utiIdentifier)

        let newHandler = AppCandidate(
            id: "org.example.NewHandler",
            name: "New Handler",
            path: "/Applications/New Handler.app"
        )
        model.stage(handler: newHandler, for: jpgType)

        guard case .success = model.applyAll() else {
            return XCTFail("Expected the new handler to be applied")
        }

        XCTAssertEqual(model.fileTypes.first(where: { $0.fileExtension == "jpg" })?.handler?.id, newHandler.id)
        XCTAssertEqual(model.fileTypes.first(where: { $0.fileExtension == "jpeg" })?.handler?.id, newHandler.id)
        XCTAssertEqual(model.pendingChangeCount, 0)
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

private final class DutiFixture {
    let directory: URL
    let executableURL: URL

    init(script: (URL) -> String) throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("DefaultAppTests-\(UUID().uuidString)", isDirectory: true)
        executableURL = directory.appendingPathComponent("duti")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(script(directory).utf8).write(to: executableURL)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755],
            ofItemAtPath: executableURL.path
        )
    }

    func contentsOfArguments() throws -> [String] {
        let contents = try String(
            contentsOf: directory.appendingPathComponent("arguments"),
            encoding: .utf8
        )
        return contents.split(separator: "\n").map(String.init)
    }

    func waitForFile(_ name: String) async -> Bool {
        let url = directory.appendingPathComponent(name)
        let deadline = ContinuousClock.now + .seconds(5)
        while !FileManager.default.fileExists(atPath: url.path) {
            if ContinuousClock.now >= deadline { return false }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return true
    }

    func remove() {
        try? FileManager.default.removeItem(at: directory)
    }
}
