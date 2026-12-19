import AppKit
import Carbon.HIToolbox

/// ⌥⌘S from any app opens the menu bar window. Uses the system's hot key call,
/// which needs no Accessibility permission. Only active while the menu bar icon is shown.
@MainActor
enum QuickLaunchHotKey {
    static let label = "⌥⌘S"
    private static var hotKey: EventHotKeyRef?
    private static var handlerInstalled = false

    static var isWanted: Bool {
        let d = UserDefaults.standard
        return d.bool(forKey: Prefs.showInMenuBar) && (d.object(forKey: Prefs.quickLaunchHotKey) as? Bool ?? true)
    }

    /// Turns the hot key on or off to match the settings.
    /// The keys are really Shelfie's (another app may already own them).
    static var isActive: Bool { hotKey != nil }

    static func update() {
        if isWanted { register() } else { unregister() }
    }

    private static func register() {
        guard hotKey == nil else { return }
        if !handlerInstalled {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
                DispatchQueue.main.async { MainActor.assumeIsolated { QuickLaunchHotKey.openMenuBarWindow() } }
                return noErr
            }, 1, &spec, nil, nil)
            handlerInstalled = true
        }
        let id = EventHotKeyID(signature: OSType(0x5348_4C46), id: 1) // "SHLF"
        if RegisterEventHotKey(UInt32(kVK_ANSI_S), UInt32(cmdKey | optionKey), id, GetApplicationEventTarget(), 0, &hotKey) != noErr {
            hotKey = nil
        }
    }

    private static func unregister() {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = nil
    }

    /// Clicks Shelfie's menu bar icon, which opens its window. SwiftUI has no call to open it directly.
    static func openMenuBarWindow() {
        for window in NSApp.windows where String(describing: type(of: window)).contains("StatusBar") {
            if let button = statusButton(in: window.contentView) {
                NSApp.activate(ignoringOtherApps: true)
                button.performClick(nil)
                return
            }
        }
    }

    private static func statusButton(in view: NSView?) -> NSButton? {
        guard let view else { return nil }
        if let button = view as? NSButton, String(describing: type(of: button)).contains("StatusBar") { return button }
        for sub in view.subviews {
            if let found = statusButton(in: sub) { return found }
        }
        return nil
    }
}
