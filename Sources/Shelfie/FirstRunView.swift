import SwiftUI

/// What My Shortcuts shows while it's empty: one screen that explains the three kinds of shortcut
/// and offers a few popular ideas with one click, instead of an empty list next to an empty editor.
struct FirstRunView: View {
    @Environment(ShortcutStore.self) private var store

    /// The ideas offered as chips, in this order. A folder idea is swapped in when "projects" isn't on this Mac.
    static let popular = ["projects", "here", "update", "myip", "serve"]

    private var chips: [Idea] {
        var names = Self.popular
        if !store.ideas.contains(where: { $0.id == "projects" }),
           let folder = store.ideas.first(where: { $0.shortcut.kind == .goToFolder }) {
            names[0] = folder.id
        }
        return names.compactMap { name in store.ideas.first { $0.id == name } }
    }

    var body: some View {
        GeometryReader { geo in
        ScrollView {
            VStack(spacing: 28) {
                VStack(spacing: 10) {
                    SymbolTile(symbol: "terminal", color: .secondary, size: 52)
                    Text("Make your first shortcut").font(.title.bold())
                    Text("A shortcut is a short word you type in the terminal. Pick what it should do.")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                HStack(alignment: .top, spacing: 14) {
                    ForEach(ShortcutKind.allCases) { kind in
                        KindCard(kind: kind) { store.startCreating(kind) }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 760)

                VStack(spacing: 12) {
                    Text("Or start with a popular one").font(.callout).foregroundStyle(.secondary)
                    HStack(spacing: 8) {
                        ForEach(chips) { idea in
                            IdeaChip(idea: idea) { store.adopt(idea.shortcut) }
                        }
                        Button("Browse all \(store.ideas.count) ideas") { store.section = .ideas }
                            .buttonStyle(.link)
                            .padding(.leading, 6)
                    }
                }

                ConnectionNote()
            }
            .padding(40)
            // Centered in the window, and still scrolls when the window is small.
            .frame(maxWidth: .infinity, minHeight: geo.size.height)
        }
        }
    }
}

extension ShortcutKind {
    /// The color each kind uses where it's introduced: the first run cards and the New Shortcut sheet.
    var color: Color {
        switch self {
        case .openApp: .blue
        case .goToFolder: .orange
        case .command: .purple
        }
    }

    var explanation: String {
        switch self {
        case .openApp: "Open the folder you are in, or a file, in an app."
        case .goToFolder: "Jump to a folder you use a lot, in the terminal or Finder."
        case .command: "Save any command, even several lines, under one short name."
        }
    }

    var example: String {
        switch self {
        case .openApp: "code-here"
        case .goToFolder: "projects"
        case .command: "update"
        }
    }
}

private struct KindCard: View {
    let kind: ShortcutKind
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                SymbolTile(symbol: kind.symbol, color: kind.color, size: 34)
                Text(kind.title).font(.headline)
                Text(kind.explanation)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Text("$ \(kind.example)")
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.green)
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(.black.opacity(0.25), in: RoundedRectangle(cornerRadius: Corner.small))
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 170, alignment: .topLeading)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: Corner.radius))
            .overlay(RoundedRectangle(cornerRadius: Corner.radius).stroke(hovering ? kind.color.opacity(0.6) : Color(nsColor: .separatorColor)))
            .contentShape(RoundedRectangle(cornerRadius: Corner.radius))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("New \(kind.title) shortcut")
    }
}

private struct IdeaChip: View {
    let idea: Idea
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                SymbolTile(symbol: idea.shortcut.kind.symbol, color: idea.shortcut.kind.color, size: 18)
                Text(idea.shortcut.name).font(.system(.callout, design: .monospaced))
                Image(systemName: "plus").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
            }
            .padding(.leading, 4).padding(.trailing, 10).padding(.vertical, 4)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: Corner.radius))
            .overlay(RoundedRectangle(cornerRadius: Corner.radius).stroke(Color(nsColor: .separatorColor)))
            .contentShape(RoundedRectangle(cornerRadius: Corner.radius))
        }
        .buttonStyle(.plain)
        .help("Add “\(idea.shortcut.name)”: \(idea.summary)")
    }
}

/// One line that says whether new shortcuts will work, with a button to connect when they won't.
private struct ConnectionNote: View {
    @Environment(ShortcutStore.self) private var store
    private var preferred: ShellKind { ShellKind.defaultShell ?? .zsh }

    var body: some View {
        HStack(spacing: 8) {
            if store.connectedShells.isEmpty {
                Image(systemName: "bolt.horizontal.circle").foregroundStyle(.orange)
                Text("Connect \(preferred.title) once, so new terminal windows load your shortcuts.")
                Button("Connect \(preferred.title)") { store.connect(preferred) }
                    .controlSize(.small)
                    .help("Adds one line to \(preferred.displayConfigPath). A backup is made first.")
            } else {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                let shells = ShellKind.allCases.filter { store.connectedShells.contains($0) }.map(\.title)
                Text("Shelfie is connected to \(shells.joined(separator: ", ")). New shortcuts work in new \(shells.joined(separator: " and ")) windows.")
                if !store.connectedShells.contains(preferred) {
                    Button("Connect \(preferred.title)") { store.connect(preferred) }
                        .controlSize(.small)
                        .help("Adds one line to \(preferred.displayConfigPath). A backup is made first.")
                }
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: Corner.radius))
    }
}
