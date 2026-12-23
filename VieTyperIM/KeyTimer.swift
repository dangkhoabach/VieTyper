#if DEBUG
import Foundation
import os

/// Measures how long a key takes from arriving to the text being handed to the application.
/// Debug builds only. It keeps durations and nothing else.
final class KeyTimer: @unchecked Sendable {
    static let shared = KeyTimer()

    private var samples: [UInt64] = []
    private let log = Logger(subsystem: "com.dangkhoabach.inputmethod.vietyper", category: "timing")

    func record(since start: UInt64) {
        samples.append(DispatchTime.now().uptimeNanoseconds - start)
        if samples.count >= 500 { report() }
    }

    /// Writes the figures to the log and starts over.
    func report() {
        guard samples.count >= 50 else { return }
        let sorted = samples.sorted()
        let median = sorted[sorted.count / 2] / 1000
        let slow = sorted[min(sorted.count - 1, sorted.count * 99 / 100)] / 1000
        let worst = sorted[sorted.count - 1] / 1000
        log.notice("keys \(sorted.count, privacy: .public) median \(median, privacy: .public) µs p99 \(slow, privacy: .public) µs worst \(worst, privacy: .public) µs")
        samples.removeAll(keepingCapacity: true)
    }
}
#endif
