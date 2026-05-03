import AppKit
import Foundation
import Observation

struct ClipboardEntry: Identifiable, Equatable {
    let id: UUID
    let text: String

    init(text: String) {
        self.id = UUID()
        self.text = text
    }
}

@Observable
@MainActor
final class ClipboardMonitor {
    /// Up to 5 pinned entries — survive Clear History, ordered by pin time.
    var pinned: [ClipboardEntry] = []
    /// Up to 5 recent entries — rotate out as new items arrive.
    var recent: [ClipboardEntry] = []

    static let maxSlots = 5

    @ObservationIgnored private let pasteboard = NSPasteboard.general
    @ObservationIgnored private var lastChangeCount: Int = -1
    @ObservationIgnored private var timer: Timer?

    // MARK: - Lifecycle

    func start() {
        lastChangeCount = pasteboard.changeCount
        let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        t.tolerance = 0.5
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    // MARK: - Public actions

    /// Clears recent history only. Pinned entries are unaffected.
    func clearHistory() {
        recent.removeAll()
    }

    /// Pins a recent entry or unpins a pinned one.
    func togglePin(id: UUID) {
        if let idx = pinned.firstIndex(where: { $0.id == id }) {
            // Unpin: move back to top of recent
            let entry = pinned.remove(at: idx)
            recent.removeAll { $0.text == entry.text }
            recent.insert(entry, at: 0)
            if recent.count > Self.maxSlots { recent = Array(recent.prefix(Self.maxSlots)) }
        } else if let idx = recent.firstIndex(where: { $0.id == id }) {
            guard pinned.count < Self.maxSlots else { return } // max 5 pinned
            let entry = recent.remove(at: idx)
            pinned.insert(entry, at: 0)
        }
    }

    var isPinFull: Bool { pinned.count >= Self.maxSlots }

    // MARK: - Polling

    private func poll() {
        let currentCount = pasteboard.changeCount
        guard currentCount != lastChangeCount else { return }
        lastChangeCount = currentCount

        guard let text = pasteboard.string(forType: .string),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return }

        // Already pinned — pinned takes priority, don't duplicate.
        if pinned.contains(where: { $0.text == text }) { return }

        // Already in recent — promote to top.
        recent.removeAll { $0.text == text }
        recent.insert(ClipboardEntry(text: text), at: 0)
        if recent.count > Self.maxSlots { recent = Array(recent.prefix(Self.maxSlots)) }
    }
}
