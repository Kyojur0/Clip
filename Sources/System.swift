import AppKit
import Carbon.HIToolbox
import ApplicationServices

struct Shortcut: Equatable {
    let code: UInt32
    let modifiers: UInt32
    let name: String

    static let standard = Shortcut(code: UInt32(kVK_ANSI_V), modifiers: UInt32(optionKey), name: "⌥V")

    init(code: UInt32, modifiers: UInt32, name: String) {
        self.code = code
        self.modifiers = modifiers
        self.name = name
    }

    init?(event: NSEvent) {
        let flags = event.modifierFlags
        guard !flags.intersection([.command, .option, .control]).isEmpty,
              let key = event.characters(byApplyingModifiers: [])?.uppercased(),
              !key.isEmpty,
              !(flags.intersection([.command, .option, .control, .shift]) == .command
                && event.keyCode == kVK_ANSI_V) else { return nil }
        var mask: UInt32 = 0
        var label = ""
        for (flag, bit, symbol): (NSEvent.ModifierFlags, Int, String) in [
            (.control, controlKey, "⌃"), (.option, optionKey, "⌥"),
            (.shift, shiftKey, "⇧"), (.command, cmdKey, "⌘")
        ] where flags.contains(flag) {
            mask |= UInt32(bit)
            label += symbol
        }
        let special = [49:"Space", 36:"↩", 48:"⇥", 51:"⌫", 123:"←", 124:"→", 125:"↓", 126:"↑"]
        let title = special[Int(event.keyCode)] ?? key
        self.init(code: UInt32(event.keyCode), modifiers: mask, name: label + title)
    }

    static func load() -> Shortcut {
        let prefs = UserDefaults.standard
        guard let name = prefs.string(forKey: "shortcutName") else { return .standard }
        return Shortcut(code: UInt32(clamping: prefs.integer(forKey: "shortcutKey")),
                        modifiers: UInt32(clamping: prefs.integer(forKey: "shortcutMods")), name: name)
    }

    func save() {
        let prefs = UserDefaults.standard
        prefs.set(Int(code), forKey: "shortcutKey")
        prefs.set(Int(modifiers), forKey: "shortcutMods")
        prefs.set(name, forKey: "shortcutName")
    }
}

final class HotKey {
    var action: (() -> Void)?
    private var handler: EventHandlerRef?
    private var ref: EventHotKeyRef?
    private var serial: UInt32 = 0
    private(set) var current: Shortcut?

    init() {
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var key = EventHotKeyID()
            let result = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &key)
            let hotkey = Unmanaged<HotKey>.fromOpaque(context).takeUnretainedValue()
            guard result == noErr, key.signature == 0x436C6970, key.id == hotkey.serial else {
                return OSStatus(eventNotHandledErr)
            }
            hotkey.action?()
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    // Register before releasing the old combination, so a conflict cannot lock the user out.
    func set(_ shortcut: Shortcut) -> Bool {
        if shortcut == current { return true }
        var next: EventHotKeyRef?
        let identifier = EventHotKeyID(signature: 0x436C6970, id: serial + 1)
        guard handler != nil,
              RegisterEventHotKey(shortcut.code, shortcut.modifiers, identifier,
                                  GetApplicationEventTarget(), 0, &next) == noErr else { return false }
        if let ref { UnregisterEventHotKey(ref) }
        ref = next
        serial += 1
        current = shortcut
        return true
    }

    deinit {
        if let ref { UnregisterEventHotKey(ref) }
        if let handler { RemoveEventHandler(handler) }
    }
}

enum Placement {
    // Accessibility uses global coordinates with the origin at the primary screen's top left.
    static func caret(pid: pid_t, desktopTop: CGFloat) -> NSRect? {
        guard AXIsProcessTrusted() else { return nil }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.008)
        var object: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &object) == .success,
              let object, CFGetTypeID(object) == AXUIElementGetTypeID() else { return nil }
        let field = object as! AXUIElement
        AXUIElementSetMessagingTimeout(field, 0.008)
        var range: CFTypeRef?
        var result: CFTypeRef?
        var rect = CGRect.zero
        guard AXUIElementCopyAttributeValue(field, kAXSelectedTextRangeAttribute as CFString, &range) == .success,
              let range, AXUIElementCopyParameterizedAttributeValue(field, kAXBoundsForRangeParameterizedAttribute as CFString,
                                                                    range, &result) == .success,
              let result, CFGetTypeID(result) == AXValueGetTypeID(),
              AXValueGetValue(result as! AXValue, .cgRect, &rect), rect.height > 0,
              rect.height < 150, rect.width < 1500, rect.minX.isFinite, rect.maxY.isFinite else { return nil }
        return NSRect(x: rect.minX, y: desktopTop - rect.maxY, width: rect.width, height: rect.height)
    }

    static func frame(anchor: NSRect, available: NSRect, size: NSSize) -> NSRect {
        let bounds = available.insetBy(dx: 6, dy: 6)
        let width = min(size.width, bounds.width)
        let height = min(size.height, bounds.height)
        let x = min(max(anchor.minX - 18, bounds.minX), bounds.maxX - width)
        let below = anchor.minY - 7 - height
        let above = anchor.maxY + 7
        let preferAbove = below < bounds.minY && (bounds.maxY - above > anchor.minY - bounds.minY)
        let y = min(max(preferAbove ? above : below, bounds.minY), bounds.maxY - height)
        return NSRect(x: floor(x), y: floor(y), width: width, height: height)
    }

    /// Choose a side with room for search and an expanded preview even when the
    /// initial list is very short. Shrink toward the cursor before displaying.
    static func fittedFrame(anchor: NSRect, available: NSRect, size: NSSize) -> NSRect {
        let reserve = NSSize(width: size.width, height: max(400, size.height))
        var rect = frame(anchor: anchor, available: available, size: reserve)
        if size.height < rect.height {
            if anchor.midY >= rect.midY { rect.origin.y += rect.height - size.height }
            rect.size.height = size.height
        }
        return rect
    }

    static func popup(size: NSSize, target: NSRunningApplication?) -> (rect: NSRect, pivot: CGPoint) {
        let mouse = NSEvent.mouseLocation
        let screens = NSScreen.screens
        var anchor = NSRect(origin: mouse, size: .zero)
        if !UserDefaults.standard.bool(forKey: "mouseOnly"), let target, let primary = screens.first,
           let caret = caret(pid: target.processIdentifier, desktopTop: primary.frame.maxY),
           screens.contains(where: { $0.frame.contains(NSPoint(x: caret.minX, y: caret.midY)) }) {
            anchor = caret
        }
        let screen = screens.first { $0.frame.contains(NSPoint(x: anchor.minX, y: anchor.midY)) } ?? NSScreen.main
        let rect = fittedFrame(anchor: anchor, available: screen?.visibleFrame ?? NSRect(origin: .zero, size: size), size: size)
        let pivot = CGPoint(x: min(max(anchor.minX - rect.minX, 0), rect.width),
                            y: anchor.midY > rect.midY ? rect.height : 0)
        return (rect, pivot)
    }
}

enum DirectPaste {
    static func requestAccess() {
        if !AXIsProcessTrusted() {
            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
        }
    }

    // The nonactivating panel leaves the destination app in front.
    // Never send a delayed paste into a different app or after a new copy.
    static func send(to destination: NSRunningApplication?, changeCount: Int) {
        guard AXIsProcessTrusted(), let destination,
              destination.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.025) {
            guard !destination.isTerminated,
                  NSWorkspace.shared.frontmostApplication?.processIdentifier == destination.processIdentifier,
                  NSPasteboard.general.changeCount == changeCount,
                  let source = CGEventSource(stateID: .privateState),
                  let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
                  let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false) else { return }
            down.flags = .maskCommand
            up.flags = .maskCommand
            down.postToPid(destination.processIdentifier)
            up.postToPid(destination.processIdentifier)
        }
    }
}
