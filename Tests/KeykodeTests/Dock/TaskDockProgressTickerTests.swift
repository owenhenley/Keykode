import Testing
@testable import Keykode

@Suite
@MainActor
struct TaskDockProgressTickerTests {
    @Test func ticksUntilStopped() async throws {
        let ticker = TaskDockProgressTicker(interval: .milliseconds(1))
        var tickCount = 0

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            ticker.start {
                tickCount += 1
                if tickCount == 3 {
                    ticker.stop()
                    continuation.resume()
                }
            }
        }
        let tickCountAtStop = tickCount
        try await Task.sleep(for: .milliseconds(30))

        #expect(tickCountAtStop == 3)
        #expect(tickCount == tickCountAtStop)
    }

    @Test func startIsIdempotentWhileRunning() async throws {
        let ticker = TaskDockProgressTicker(interval: .milliseconds(1))
        var firstTickCount = 0
        var secondTickCount = 0

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            ticker.start {
                firstTickCount += 1
                if firstTickCount == 2 {
                    continuation.resume()
                }
            }
            ticker.start {
                secondTickCount += 1
            }
        }
        ticker.stop()
        try await Task.sleep(for: .milliseconds(20))

        #expect(firstTickCount >= 2)
        #expect(secondTickCount == 0)
    }
}
