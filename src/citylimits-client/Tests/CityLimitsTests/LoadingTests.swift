import Foundation
import Testing

@testable import CityLimits

struct LoadingTests {
    private static let assets = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Sources/CityLimits/Resources/Assets")

    // The game only reports a missing image, and goes on without it.
    @MainActor
    @Test func everyImageTheGameWantsIsInItsResources() throws {
        let wanted = GameAssets(folder: Self.assets).wanted.map(\.file.path)
        #expect(Set(wanted).count == wanted.count)
        for file in wanted { #expect(FileManager.default.fileExists(atPath: file), "\(file) is missing") }
    }

    @Test func workInTheBackgroundIsPickedUpOnlyWhenItsFinished() async throws {
        let gate = DispatchSemaphore(value: 0)
        let work = InBackground {
            gate.wait()
            return 42
        }
        #expect(work.value == nil)
        gate.signal()
        let deadline = ContinuousClock.now + .seconds(10)
        while work.value == nil, ContinuousClock.now < deadline { await Task.yield() }
        #expect(work.value == 42)
    }
}
