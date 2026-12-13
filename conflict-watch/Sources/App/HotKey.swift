import AppKit
import Carbon.HIToolbox

/// A global keyboard shortcut through Carbon's RegisterEventHotKey: works over full-screen games and needs no
/// Accessibility or Input Monitoring permission. The game never sees the key combination while it's registered,
/// which is why it uses modifiers and can be turned off.
final class HotKey {
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let action: () -> Void
    private static var instances: [UInt32: HotKey] = [:]
    private static var nextId: UInt32 = 1

    /// ⌃⌥L by default.
    init?(keyCode: UInt32 = UInt32(kVK_ANSI_L), modifiers: UInt32 = UInt32(controlKey | optionKey), action: @escaping () -> Void) {
        self.action = action
        let id = Self.nextId
        Self.nextId += 1
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &hk)
            DispatchQueue.main.async { HotKey.instances[hk.id]?.action() }
            return noErr
        }, 1, &spec, nil, &handler)
        guard status == noErr else { return nil }
        let hkId = EventHotKeyID(signature: OSType(0x4357_4154), id: id)  // "CWAT"
        guard RegisterEventHotKey(keyCode, modifiers, hkId, GetApplicationEventTarget(), 0, &ref) == noErr else {
            RemoveEventHandler(handler)
            return nil
        }
        Self.instances[id] = self
    }

    /// Releases the key combination (the instance is kept alive by its registration until then).
    func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        if let handler { RemoveEventHandler(handler) }
        ref = nil
        handler = nil
        Self.instances = Self.instances.filter { $0.value !== self }
    }
}
