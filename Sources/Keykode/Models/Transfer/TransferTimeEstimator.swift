import Foundation

struct TransferTimeEstimator: Sendable {
    private struct Sample: Sendable {
        let fraction: Double
        let date: Date
    }

    private var samples: [Sample] = []

    static func workFraction(_ progress: [Int: TransferProgress]) -> Double {
        guard !progress.isEmpty else { return 0 }
        return progress.values.reduce(0) {
            $0 + ($1.transferProgress + $1.verificationProgress) / 2
        } / Double(progress.count)
    }

    mutating func record(fraction: Double, at date: Date) {
        samples.append(Sample(fraction: min(max(fraction, 0), 1), date: date))
        guard let start = samples.first, date.timeIntervalSince(start.date) > 15 else { return }
        samples = [start] + samples.dropFirst().filter {
            date.timeIntervalSince($0.date) <= 15
        }
    }

    mutating func reset() {
        samples.removeAll()
    }

    func remaining(at date: Date) -> TimeInterval? {
        let samplesSoFar = samples.filter { $0.date <= date }
        guard let start = samplesSoFar.first,
              let current = samplesSoFar.last,
              date.timeIntervalSince(start.date) >= 3,
              current.fraction >= 0.01,
              current.fraction < 1 else {
            return nil
        }

        let recentSamples = samplesSoFar.filter {
            date.timeIntervalSince($0.date) <= 15
        }
        let rateSamples = recentSamples.count > 1
            ? (recentSamples.first!, recentSamples.last!)
            : (start, current)
        let elapsed = rateSamples.1.date.timeIntervalSince(rateSamples.0.date)
        guard elapsed > 0 else { return nil }

        let rate = (rateSamples.1.fraction - rateSamples.0.fraction) / elapsed
        guard rate > 0 else { return nil }
        return (1 - current.fraction) / rate
    }

    static func format(_ remaining: TimeInterval) -> String {
        guard remaining >= 60 else { return "Less than a minute left" }

        let totalMinutes = Int(ceil(remaining / 60))
        guard totalMinutes < 60 else {
            return "About \(totalMinutes / 60) hr \(totalMinutes % 60) min left"
        }
        return "About \(totalMinutes) min left"
    }
}
