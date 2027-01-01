import Dispatch
import Foundation

final class ProgressThrottler: @unchecked Sendable {
    typealias Scheduler = @Sendable (@escaping @MainActor @Sendable () -> Void) -> Void

    /// Publish roughly 30 times per second so the UI, menu bar and Dock keep up with progress.
    static let publishIntervalNanoseconds: UInt64 = 33_000_000

    private let lock = NSLock()
    private let apply: @MainActor @Sendable (Int64, [Int64], TransferState?) -> Void
    private let destinationCount: Int
    private let now: @Sendable () -> UInt64
    private let schedule: Scheduler
    private var pendingWrote: Int64 = 0
    private var pendingVerified: [Int64]
    private var pendingState: TransferState?
    private var lastPublished: UInt64
    private var isScheduled = false

    init(
        destinationCount: Int,
        now: @escaping @Sendable () -> UInt64 = { DispatchTime.now().uptimeNanoseconds },
        schedule: @escaping Scheduler = { operation in
            Task { @MainActor in operation() }
        },
        apply: @escaping @MainActor @Sendable (Int64, [Int64], TransferState?) -> Void
    ) {
        self.destinationCount = destinationCount
        self.now = now
        self.schedule = schedule
        self.apply = apply
        pendingVerified = Array(repeating: 0, count: destinationCount)
        lastPublished = now()
    }

    func receive(_ progress: CopyProgress) {
        let currentTime = now()
        lock.lock()
        switch progress {
        case .wrote(let bytes):
            pendingWrote += bytes
            pendingState = .transferring
        case .verified(let bytes, let destination):
            if let destination {
                if pendingVerified.indices.contains(destination) {
                    pendingVerified[destination] += bytes
                }
            } else {
                for index in pendingVerified.indices {
                    pendingVerified[index] += bytes
                }
            }
            pendingState = .verifying
        }
        let shouldSchedule = shouldSchedule(at: currentTime)
        lock.unlock()

        if shouldSchedule {
            scheduleDrain()
        }
    }

    func verificationStarted() {
        let currentTime = now()
        lock.lock()
        pendingState = .verifying
        let shouldSchedule = shouldSchedule(at: currentTime)
        lock.unlock()

        if shouldSchedule {
            scheduleDrain()
        }
    }

    @MainActor
    func flush() {
        drain()
    }

    private func shouldSchedule(at currentTime: UInt64) -> Bool {
        guard !isScheduled,
              currentTime >= lastPublished,
              currentTime - lastPublished >= Self.publishIntervalNanoseconds else {
            return false
        }
        isScheduled = true
        return true
    }

    private func scheduleDrain() {
        schedule { [weak self] in
            self?.drain()
        }
    }

    @MainActor
    private func drain() {
        lock.lock()
        let wrote = pendingWrote
        let verified = pendingVerified
        let state = pendingState
        pendingWrote = 0
        pendingVerified = Array(repeating: 0, count: destinationCount)
        pendingState = nil
        isScheduled = false
        lastPublished = now()
        lock.unlock()

        guard wrote != 0 || verified.contains(where: { $0 != 0 }) || state != nil else { return }
        apply(wrote, verified, state)
    }
}
