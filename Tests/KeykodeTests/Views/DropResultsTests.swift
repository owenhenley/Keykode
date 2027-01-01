import Foundation
import Testing
@testable import Keykode

@Suite
struct DropResultsTests {
    @Test func resultsStayInProviderOrderAndCallbackRunsOnceOnMain() async {
        let paths = await withCheckedContinuation { (continuation: CheckedContinuation<[String], Never>) in
            let results = DropResults(count: 3) { drives in
                #expect(Thread.isMainThread)
                continuation.resume(returning: drives.map(\.path))
            }

            results.complete(index: 2, drive: makeDriveInfo(at: URL(fileURLWithPath: "/third")))
            results.complete(index: 0, drive: makeDriveInfo(at: URL(fileURLWithPath: "/first")))
            results.complete(index: 1, drive: nil)
            results.complete(index: 1, drive: makeDriveInfo(at: URL(fileURLWithPath: "/duplicate")))
        }

        #expect(paths == ["/first", "/third"])
    }
}
