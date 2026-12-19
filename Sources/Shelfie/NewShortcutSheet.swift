import SwiftUI

/// Asks what a new shortcut should do before creating it, so the editor only shows what fits.
struct NewShortcutSheet: View {
    @Environment(ShortcutStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private let options: [(ShortcutKind, Color, String, String)] = ShortcutKind.allCases.map {
        ($0, $0.color, $0.explanation, $0.example)
    }

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 4) {
                Text("New Shortcut").font(.title2.bold())
                Text("What should it do?").foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                ForEach(options, id: \.0) { kind, color, text, example in
                    Button {
                        store.add(kind: kind)
                        dismiss()
                    } label: {
                        VStack(spacing: 10) {
                            SymbolTile(symbol: kind.symbol, color: color, size: 44)
                            Text(kind.title).font(.headline)
                            Text(text)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                            Text("like \(example)")
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(16)
                        .frame(width: 180, height: 200)
                        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(.separator))
                        .contentShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack {
                Button("Browse Ideas instead") {
                    store.section = .ideas
                    dismiss()
                }
                .buttonStyle(.link)
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(24)
    }
}
