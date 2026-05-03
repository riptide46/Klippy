import SwiftUI
import AppKit

struct HistoryView: View {
    @Bindable var monitor: ClipboardMonitor
    var onClear: () -> Void
    var onQuit: () -> Void

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().opacity(0.5)
            content
            Divider().opacity(0.5)
            footer
        }
        .frame(width: 380)
        .background(.ultraThinMaterial)
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.accentColor, Color.accentColor.opacity(0.75)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 20, height: 20)
                Text("K")
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
            }
            Text("Klippy")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
            Spacer()
            // Count pill
            Group {
                if monitor.pinned.isEmpty && monitor.recent.isEmpty {
                    Text("empty")
                } else if monitor.pinned.isEmpty {
                    Text("\(monitor.recent.count) recent")
                } else if monitor.recent.isEmpty {
                    Text("\(monitor.pinned.count) pinned")
                } else {
                    Text("\(monitor.pinned.count) pinned · \(monitor.recent.count) recent")
                }
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(.quaternary))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        let isEmpty = monitor.pinned.isEmpty && monitor.recent.isEmpty
        if isEmpty {
            emptyState
        } else {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    // Pinned section
                    if !monitor.pinned.isEmpty {
                        sectionLabel("Pinned", systemImage: "pin.fill", color: .orange)
                        LazyVGrid(columns: columns, spacing: 10) {
                            ForEach(Array(monitor.pinned.enumerated()), id: \.element.id) { i, entry in
                                ClipboardCard(
                                    entry: entry,
                                    shortcutKey: shortcutKey(for: i, isPinned: true),
                                    isPinned: true,
                                    canPin: true,
                                    onCopy: { copyToPasteboard(entry.text) },
                                    onTogglePin: { monitor.togglePin(id: entry.id) }
                                )
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.bottom, monitor.recent.isEmpty ? 12 : 6)
                    }

                    // Recent section
                    if !monitor.recent.isEmpty {
                        if !monitor.pinned.isEmpty {
                            sectionLabel("Recent", systemImage: "clock", color: .secondary)
                        }
                        LazyVGrid(columns: columns, spacing: 10) {
                            ForEach(Array(monitor.recent.enumerated()), id: \.element.id) { i, entry in
                                ClipboardCard(
                                    entry: entry,
                                    shortcutKey: shortcutKey(for: i, isPinned: false),
                                    isPinned: false,
                                    canPin: !monitor.isPinFull,
                                    onCopy: { copyToPasteboard(entry.text) },
                                    onTogglePin: { monitor.togglePin(id: entry.id) }
                                )
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.bottom, 12)
                    }
                }
                .padding(.top, 12)
            }
            .frame(maxHeight: 420)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "tray")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(.tertiary)
            Text("No clipboard history yet")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            Text("Copy any text to see it appear here")
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
    }

    private func sectionLabel(_ title: String, systemImage: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: systemImage)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(color)
            Text(title.uppercased())
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.secondary)
                .kerning(0.5)
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 6) {
            FooterButton(title: "Clear Recent", systemImage: "trash", tint: .red, action: onClear)
                .disabled(monitor.recent.isEmpty)
                .opacity(monitor.recent.isEmpty ? 0.4 : 1)
            Spacer()
            FooterButton(title: "Quit", systemImage: "power", tint: .secondary, action: onQuit)
                .keyboardShortcut("q")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    // MARK: - Helpers

    /// Returns the keyboard shortcut string for a card.
    /// Recent: ⌘1–⌘5. Pinned: ⌘6–⌘(5+n).
    private func shortcutKey(for index: Int, isPinned: Bool) -> String? {
        let number = isPinned ? (index + 6) : (index + 1)
        guard number <= 9 else { return nil }
        return "\(number)"
    }

    private func copyToPasteboard(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

// MARK: - ClipboardCard

private struct ClipboardCard: View {
    let entry: ClipboardEntry
    let shortcutKey: String?
    let isPinned: Bool
    let canPin: Bool
    let onCopy: () -> Void
    let onTogglePin: () -> Void

    @State private var hovering = false
    @State private var copied = false

    private var badgeColor: Color { isPinned ? .orange : .accentColor }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            // Main copy button
            Button(action: doCopy) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        // Badge: pin icon for pinned, number for recent
                        ZStack {
                            Circle()
                                .fill(
                                    LinearGradient(
                                        colors: [badgeColor, badgeColor.opacity(0.7)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 18, height: 18)
                            if isPinned {
                                Image(systemName: "pin.fill")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundStyle(.white)
                                    .rotationEffect(.degrees(45))
                            } else if let key = shortcutKey {
                                Text(key)
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                            }
                        }
                        Spacer()
                        // Copy / checkmark indicator — top-right, pin button is bottom-right so no overlap
                        Group {
                            if copied {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                                    .transition(.scale.combined(with: .opacity))
                            } else if hovering {
                                Image(systemName: "doc.on.doc")
                                    .foregroundStyle(.secondary)
                                    .transition(.opacity)
                            }
                        }
                        .font(.system(size: 12, weight: .medium))
                        .frame(width: 16, height: 16)
                    }

                    Text(entry.text)
                        .font(.system(size: 11, design: .monospaced))
                        .lineLimit(4)
                        .multilineTextAlignment(.leading)
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                .padding(10)
                .frame(height: 110)
                .background {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor).opacity(hovering ? 1 : 0.6))
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(
                            hovering ? badgeColor.opacity(0.5) : Color.primary.opacity(0.08),
                            lineWidth: hovering ? 1.2 : 0.5
                        )
                }
                .shadow(color: .black.opacity(hovering ? 0.12 : 0.04), radius: hovering ? 6 : 2, y: hovering ? 3 : 1)
            }
            .buttonStyle(.plain)

            // Pin / unpin button — bottom-right corner, clear of the copy checkmark at top-right
            if hovering || isPinned {
                Button(action: onTogglePin) {
                    Image(systemName: isPinned ? "pin.slash.fill" : "pin")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(isPinned ? Color.orange : (canPin ? Color.secondary : Color.primary.opacity(0.25)))
                        .frame(width: 24, height: 24)
                        .background(
                            Circle()
                                .fill(.ultraThinMaterial)
                                .shadow(color: .black.opacity(0.1), radius: 2)
                        )
                }
                .buttonStyle(.plain)
                .disabled(!isPinned && !canPin)
                .help(isPinned ? "Unpin" : (canPin ? "Pin" : "Pinned slots full (5/5)"))
                .padding(6)
                .transition(.opacity.combined(with: .scale(scale: 0.8)))
            }
        }
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: copied)
        .help(entry.text)
        // Keyboard shortcut to copy (works when popover is key window)
        .overlay {
            if let key = shortcutKey {
                Button("", action: doCopy)
                    .keyboardShortcut(KeyEquivalent(Character(key)), modifiers: .command)
                    .opacity(0)
                    .allowsHitTesting(false)
            }
        }
    }

    private func doCopy() {
        onCopy()
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { copied = false }
    }
}

// MARK: - FooterButton

private struct FooterButton: View {
    let title: String
    let systemImage: String
    let tint: Color
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.system(size: 10, weight: .semibold))
                Text(title)
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(hovering ? tint : .secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(hovering ? tint.opacity(0.12) : .clear)
            }
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
    }
}
