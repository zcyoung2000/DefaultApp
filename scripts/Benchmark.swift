import Foundation

@main enum Benchmark {
    static func milliseconds(_ start: UInt64) -> Double {
        Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
    }

    static func report(_ name: String, _ samples: [Double]) {
        let sorted = samples.sorted()
        print(String(format: "%@ first %.4f ms, median %.4f ms, p95 %.4f ms (%d runs)",
                     name, samples[0], sorted[sorted.count / 2], sorted[sorted.count * 95 / 100], sorted.count))
    }

    @MainActor static func main() async {
        let model = AppModel()
        let view = MainViewModel(appModel: model)
        var loads = [Double]()
        for iteration in 0..<15 {
            let start = DispatchTime.now().uptimeNanoseconds
            await withCheckedContinuation { continuation in
                let previous = model.onChange
                model.onChange = {
                    previous?()
                    if !view.isLoading {
                        model.onChange = previous
                        continuation.resume()
                    }
                }
                if iteration == 0 { view.start() } else { view.refresh() }
            }
            loads.append(milliseconds(start))
            precondition(view.isDutiAvailable && model.lastLoadError == nil && model.rows.allSatisfy(\.isLoaded))
        }
        report("refresh", loads)
        let rows = model.rows
        for row in rows { print("row", row.id, row.handler?.id ?? "-", row.handler?.path ?? "-") }
        let queries = ["p", "pd", "pdf", "zip", "text", "预览", "zed", "xyz", ""]
        var searches = [Double](), total = 0
        for _ in 0..<51 {
            let start = DispatchTime.now().uptimeNanoseconds
            for query in queries {
                view.query = query
                total += view.sortedVisibleRows.count + view.schemeCount + view.sidebarCounts[.all, default: 0]
            }
            searches.append(milliseconds(start))
        }
        report("search batch", searches)
        print("matches", total)
        await Task.detached(priority: .userInitiated) {
            for name in ["pdf", "txt", "http"] {
                let row = rows.first { $0.name == name }!
                var times = [Double]()
                for iteration in 0..<31 {
                    let start = DispatchTime.now().uptimeNanoseconds
                    let result = AppRegistry.candidates(for: row)
                    times.append(milliseconds(start))
                    if iteration == 0 {
                        print("recommended", name, result.recommendedIDs.sorted())
                        for app in result.apps { print("app", name, app.id, app.name, app.path) }
                    }
                }
                report("candidates " + name, times)
            }
        }.value
    }
}
