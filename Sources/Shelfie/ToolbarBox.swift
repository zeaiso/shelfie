import SwiftUI
import AppKit

/// A toolbar item in a box of its own: rounded corners (8) instead of the system's shared capsule.
struct BoxedItem<Content: View>: ToolbarContent {
    var placement: ToolbarItemPlacement = .automatic
    /// Off for content that draws its own box, like a BoxPicker.
    var box = true
    @ViewBuilder var content: () -> Content

    var body: some ToolbarContent {
        if #available(macOS 26, *) {
            ToolbarItem(placement: placement) {
                if box { content().toolbarBox() } else { content() }
            }
            .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: placement) { content() }
        }
    }
}

extension View {
    /// The box itself: a small grey box with corners of 8.
    @ViewBuilder func toolbarBox(padding: CGFloat = 7) -> some View {
        if #available(macOS 26, *) {
            self
                .buttonStyle(.borderless)
                .padding(.horizontal, padding)
                .frame(minWidth: ToolbarBoxStyle.height, minHeight: ToolbarBoxStyle.height)
                .background(ToolbarBoxStyle.fill, in: RoundedRectangle(cornerRadius: Corner.radius))
                .contentShape(RoundedRectangle(cornerRadius: Corner.radius))
        } else {
            self
        }
    }
}

/// One corner radius for the whole app: every box, card, field, row and tab. Only the tiny text badges
/// inside them ("Off", "⌥⌘S", "$ example") use the small one, or they'd turn into pills.
enum Corner {
    static let radius: CGFloat = 8
    static let small: CGFloat = 4
}

/// Tabs and switches, in a grey box like the toolbar's: the chosen one a shade lighter.
struct BoxPicker<Value: Hashable>: View {
    struct Option {
        let value: Value
        let title: String
        var symbol: String? = nil
    }

    @Binding var selection: Value
    let options: [Option]
    /// Every option as wide as the widest, filling the space.
    var fill = false
    var height: CGFloat = 26

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { option in
                let picked = option.value == selection
                Button { selection = option.value } label: {
                    Group {
                        if let symbol = option.symbol { Label(option.title, systemImage: symbol) } else { Text(option.title) }
                    }
                    .lineLimit(1)
                    .padding(.horizontal, 10)
                    .frame(maxWidth: fill ? .infinity : nil, minHeight: height - 4, maxHeight: height - 4)
                    .background(picked ? Color.primary.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: Corner.radius))
                    .contentShape(RoundedRectangle(cornerRadius: Corner.radius))
                }
                .buttonStyle(.plain)
                .foregroundStyle(picked ? .primary : .secondary)
                .accessibilityAddTraits(picked ? .isSelected : [])
            }
        }
        .padding(2)
        .background(ToolbarBoxStyle.fill, in: RoundedRectangle(cornerRadius: Corner.radius))
    }
}

enum ToolbarBoxStyle {
    static let height: CGFloat = 30
    static let fill = Color.primary.opacity(0.08)
}

/// The toolbar's search, in a box like the other items. A fixed size, so it never folds into a button the way
/// the system search does when the toolbar is short of space. ⌘F jumps into it, Escape clears it.
struct ToolbarSearchField: View {
    @Binding var text: String
    let prompt: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            SearchTextField(text: $text, prompt: prompt)
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .help("Clear")
            }
        }
        .padding(.horizontal, 9)
        .frame(width: 200, height: ToolbarBoxStyle.height)
        .modifier(SearchBoxBackground())
    }
}

private struct SearchBoxBackground: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            content.background(ToolbarBoxStyle.fill, in: RoundedRectangle(cornerRadius: Corner.radius))
        } else {
            content.frame(height: 26).background(.quaternary, in: RoundedRectangle(cornerRadius: Corner.radius))
        }
    }
}

/// The text field inside the search box: plain, without a frame or focus ring of its own.
private struct SearchTextField: NSViewRepresentable {
    @Binding var text: String
    let prompt: String

    func makeNSView(context: Context) -> NSTextField {
        let field = FindableTextField()
        field.delegate = context.coordinator
        field.isBezeled = false
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: NSFont.systemFontSize)
        field.lineBreakMode = .byTruncatingTail
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.text = $text
        if field.stringValue != text { field.stringValue = text }
        if field.placeholderString != prompt { field.placeholderString = prompt }
    }

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var text: Binding<String>
        init(text: Binding<String>) { self.text = text }

        func controlTextDidChange(_ note: Notification) {
            guard let field = note.object as? NSTextField else { return }
            text.wrappedValue = field.stringValue
            // SwiftUI swaps the toolbar's field for a new one when a search selects another shortcut, and the
            // keyboard went nowhere. If that happened, hand the keyboard to the new field to keep typing.
            guard let window = field.window else { return }
            // Only once: after that, where the keyboard is was the user's choice.
            var recovered = false
            for delay in [0.05, 0.3] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    guard !recovered, field.window == nil, let root = window.contentView?.superview,
                          let next = Self.searchField(in: root), next.currentEditor() == nil,
                          window.makeFirstResponder(next) else { return }
                    recovered = true
                    next.currentEditor()?.selectedRange = NSRange(location: (next.stringValue as NSString).length, length: 0)
                }
            }
        }

        // Escape clears the search.
        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            guard selector == #selector(NSResponder.cancelOperation(_:)), !text.wrappedValue.isEmpty else { return false }
            text.wrappedValue = ""
            (control as? NSTextField)?.stringValue = ""
            return true
        }

        private static func searchField(in view: NSView) -> NSTextField? {
            if let field = view as? FindableTextField { return field }
            for sub in view.subviews { if let field = searchField(in: sub) { return field } }
            return nil
        }
    }
}

/// A text field that takes ⌘F for its window, like Finder's and Mail's search.
private final class FindableTextField: NSTextField {
    private var monitor: Any?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        guard window != nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let window = self.window, event.window === window,
                  event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
                  event.charactersIgnoringModifiers == "f" else { return event }
            window.makeFirstResponder(self)
            return nil
        }
    }

    deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
    }
}
