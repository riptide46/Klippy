import Carbon.HIToolbox

/// Registers a global keyboard shortcut (⌘⇧K) using the Carbon
/// RegisterEventHotKey API — the only approach that works without
/// requesting Accessibility permission from the user.
@MainActor
final class HotkeyManager {
    private var hotKeyRef: EventHotKeyRef?
    var onActivate: (() -> Void)?

    func register() {
        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        // C callback: fires on main thread via GetApplicationEventTarget().
        // Uses context pointer to reach back into the Swift object.
        InstallEventHandler(
            GetApplicationEventTarget(),
            { (_, _, ctx) -> OSStatus in
                guard let ctx else { return OSStatus(eventNotHandledErr) }
                let mgr = Unmanaged<HotkeyManager>.fromOpaque(ctx).takeUnretainedValue()
                Task { @MainActor in mgr.onActivate?() }
                return noErr
            },
            1,
            &eventSpec,
            Unmanaged.passUnretained(self).toOpaque(),
            nil
        )

        let keyID = EventHotKeyID(signature: fourCC("klpy"), id: 1)
        RegisterEventHotKey(
            UInt32(kVK_ANSI_K),        // K key
            UInt32(cmdKey | shiftKey), // ⌘⇧K
            keyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
    }

    func unregister() {
        if let ref = hotKeyRef { UnregisterEventHotKey(ref) }
        hotKeyRef = nil
    }

    private func fourCC(_ s: String) -> OSType {
        s.utf16.reduce(0) { ($0 << 8) + OSType($1) }
    }
}
