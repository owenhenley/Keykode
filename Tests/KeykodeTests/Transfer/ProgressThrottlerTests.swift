import Foundation
import Testing
@testable import Keykode

@Suite
@MainActor
struct ProgressThrottlerTests {
    @Test func coalescesProgressAndPublishesAtTheConfiguredInterval() {
        let clock = FakeProgressClock()
        let queue = ScheduledProgressOperations()
        var publications: [ProgressPublication] = []
        let throttler = ProgressThrottler(
            destinationCount: 2,
            now: clock.now,
            schedule: queue.enqueue
        ) { wrote, verified, state in
            publications.append(ProgressPublication(wrote: wrote, verified: verified, state: state))
        }

        throttler.receive(.wrote(bytes: 4))
        throttler.receive(.verified(bytes: 3, destination: nil))
        throttler.receive(.verified(bytes: 5, destination: 1))
        throttler.receive(.verified(bytes: 7, destination: 9))
        #expect(publications.isEmpty)
        #expect(queue.count == 0)

        clock.advance(ProgressThrottler.publishIntervalNanoseconds)
        throttler.receive(.wrote(bytes: 2))
        throttler.receive(.verified(bytes: 1, destination: 0))
        #expect(queue.count == 1)
        queue.runAll()

        #expect(publications == [
            ProgressPublication(wrote: 6, verified: [4, 8], state: .verifying)
        ])
        #expect(queue.count == 0)
    }

    @Test func flushPublishesPendingProgressImmediatelyAndOnlyOnce() {
        let clock = FakeProgressClock()
        let queue = ScheduledProgressOperations()
        var publications: [ProgressPublication] = []
        let throttler = ProgressThrottler(
            destinationCount: 1,
            now: clock.now,
            schedule: queue.enqueue
        ) { wrote, verified, state in
            publications.append(ProgressPublication(wrote: wrote, verified: verified, state: state))
        }

        throttler.receive(.wrote(bytes: 12))
        throttler.flush()
        throttler.flush()

        #expect(publications == [
            ProgressPublication(wrote: 12, verified: [0], state: .transferring)
        ])
        #expect(queue.count == 0)
    }

    @Test func verificationStartPublishesStateWithoutByteProgress() {
        let clock = FakeProgressClock()
        let queue = ScheduledProgressOperations()
        var publications: [ProgressPublication] = []
        let throttler = ProgressThrottler(
            destinationCount: 2,
            now: clock.now,
            schedule: queue.enqueue
        ) { wrote, verified, state in
            publications.append(ProgressPublication(wrote: wrote, verified: verified, state: state))
        }

        clock.advance(ProgressThrottler.publishIntervalNanoseconds)
        throttler.verificationStarted()
        #expect(queue.count == 1)
        queue.runAll()

        #expect(publications == [
            ProgressPublication(wrote: 0, verified: [0, 0], state: .verifying)
        ])
    }
}

private struct ProgressPublication: Equatable {
    let wrote: Int64
    let verified: [Int64]
    let state: TransferState?
}

private final class FakeProgressClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value: UInt64 = 0

    func now() -> UInt64 {
        lock.lock()
        defer { lock.unlock() }
        return value
    }

    func advance(_ nanoseconds: UInt64) {
        lock.lock()
        value += nanoseconds
        lock.unlock()
    }
}

private final class ScheduledProgressOperations: @unchecked Sendable {
    private let lock = NSLock()
    private var operations: [@MainActor @Sendable () -> Void] = []

    var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return operations.count
    }

    func enqueue(_ operation: @escaping @MainActor @Sendable () -> Void) {
        lock.lock()
        operations.append(operation)
        lock.unlock()
    }

    @MainActor
    func runAll() {
        lock.lock()
        let pending = operations
        operations.removeAll()
        lock.unlock()
        pending.forEach { $0() }
    }
}
