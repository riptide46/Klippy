import AppKit
import Foundation
import Observation

@Observable
@MainActor
final class ClipboardMonitor {
    var history: [String] = []

    @ObservationIgnored private let maxItems: Int
    @ObservationIgnored private let pasteboard = NSPasteboard.general
    @ObservationIgnored private var lastChangeCount: Int = -1
    @ObservationIgnored private var timer: Timer?

    init(maxItems: Int = 5) { self.maxItems = maxItems }

    func start() {
        lastChangeCount = pasteboard.changeCount
        let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        t.tolerance = 0.5  // lets macOS coalesce wakeups with other timers
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func clearHistory() {
        history.removeAll()
    }

    private func poll() {
        let currentCount = pasteboard.changeCount
        guard currentCount != lastChangeCount else { return }
        lastChangeCount = currentCount

        guard let text = pasteboard.string(forType: .string),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return }

        history.removeAll { $0 == text }
        history.insert(text, at: 0)
        if history.count > maxItems { history = Array(history.prefix(maxItems)) }
    }
}
