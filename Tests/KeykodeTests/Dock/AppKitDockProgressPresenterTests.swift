import AppKit
import Testing
@testable import Keykode

@Suite
@MainActor
struct AppKitDockProgressPresenterTests {
    @Test func progressStepsSmoothlyByAtMostOnePercentPerTick() {
        let display = FakeDockProgressDisplay()
        let ticker = ManualDockProgressTicker()
        let presenter = AppKitDockProgressPresenter(display: display, ticker: ticker)

        presenter.show(progress: 0)
        #expect(display.updates.map(\.progress) == [0])
        #expect(!ticker.isRunning)

        presenter.show(progress: 0.035)
        #expect(display.updates.count == 1)
        #expect(ticker.isRunning)

        ticker.tick()
        ticker.tick()
        ticker.tick()
        ticker.tick()

        let progressValues = display.updates.map { Double($0.progress) }
        #expect(progressValues.count == 5)
        #expect(progressValues[0] == 0)
        for (previous, next) in zip(progressValues, progressValues.dropFirst()) {
            #expect(next > previous)
            #expect(next - previous <= 0.01 + 0.0001)
        }
        #expect(abs((progressValues.last ?? 0) - 0.035) < 0.0001)
        #expect(!ticker.isRunning)
        #expect(display.updates.allSatisfy { !$0.isIndeterminate })
    }

    @Test func progressIsClampedToZeroAndOne() {
        let display = FakeDockProgressDisplay()
        let ticker = ManualDockProgressTicker()
        let presenter = AppKitDockProgressPresenter(display: display, ticker: ticker)

        presenter.show(progress: 1.5)
        #expect(display.updates.map(\.progress) == [1])

        presenter.show(progress: -0.5)
        #expect(display.updates.map(\.progress) == [1, 0])
        #expect(!ticker.isRunning)
    }

    @Test func clearRemovesTheBarAndStopsSmoothing() {
        let display = FakeDockProgressDisplay()
        let ticker = ManualDockProgressTicker()
        let presenter = AppKitDockProgressPresenter(display: display, ticker: ticker)

        presenter.show(progress: 0)
        presenter.show(progress: 0.5)
        ticker.tick()
        #expect(ticker.isRunning)

        presenter.clear()

        #expect(!ticker.isRunning)
        #expect(display.updates.last == Update(progress: 1, isIndeterminate: false))
        #expect(display.updates.map(\.progress).suffix(2) == [0.01, 1])

        presenter.clear()
        #expect(display.updates.last == Update(progress: 1, isIndeterminate: false))
    }

    @Test func newTargetResumesSmoothingAfterCatchingUp() {
        let display = FakeDockProgressDisplay()
        let ticker = ManualDockProgressTicker()
        let presenter = AppKitDockProgressPresenter(display: display, ticker: ticker)

        presenter.show(progress: 0)
        presenter.show(progress: 0.01)
        ticker.tick()
        #expect(!ticker.isRunning)
        #expect(display.updates.map(\.progress) == [0, 0.01])

        presenter.show(progress: 0.02)
        #expect(ticker.isRunning)
        ticker.tick()
        #expect(display.updates.map(\.progress) == [0, 0.01, 0.02])
        #expect(!ticker.isRunning)
    }
}

private struct Update: Equatable {
    let progress: Float
    let isIndeterminate: Bool
}

@MainActor
private final class FakeDockProgressDisplay: DockProgressDisplaying {
    private(set) var updates: [Update] = []

    func display(progress: Float, isIndeterminate: Bool) {
        updates.append(Update(progress: progress, isIndeterminate: isIndeterminate))
    }
}

@MainActor
private final class ManualDockProgressTicker: DockProgressTicker {
    private var tickHandler: (@MainActor () -> Void)?
    private(set) var isRunning = false

    func start(_ tick: @escaping @MainActor () -> Void) {
        tickHandler = tick
        isRunning = true
    }

    func stop() {
        tickHandler = nil
        isRunning = false
    }

    func tick() {
        tickHandler?()
    }
}
