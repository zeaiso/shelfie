import SwiftUI

/// The settings of a shortcut, on the right like Xcode's inspector or Finder's Get Info.
/// The editor in the middle is only for what the shortcut does.
struct ShortcutInspector: View {
    @Environment(ShortcutStore.self) private var store
    let id: Shortcut.ID
    @Binding var confirmDelete: Bool
    @State private var newGroup = ""
    @State private var askingForGroup = false

    private var shortcut: Binding<Shortcut> {
        Binding(
            get: { store.binding(for: id) ?? Shortcut(name: "", kind: .command) },
            set: { store.update($0) }
        )
    }

    var body: some View {
        let s = shortcut.wrappedValue
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    section("Status") { StatusChecks(shortcut: s) }
                    section("Group") { groupPicker(s) }
                    section("Note") {
                        TextField("Note", text: shortcut.note, prompt: Text("What it does, shown as a comment"), axis: .vertical)
                            .labelsHidden()
                            .lineLimit(2...6)
                            .textFieldStyle(.roundedBorder)
                    }
                    section("Generated code") {
                        Text(ShellGenerator.function(for: s))
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                    }
                }
                .padding(16)
            }
            Divider()
            HStack {
                Button("Duplicate") { store.duplicate(id) }
                Spacer()
                Button("Delete…", role: .destructive) { confirmDelete = true }
                    .foregroundStyle(.red)
            }
            .padding(12)
        }
        .alert("New Group", isPresented: $askingForGroup) {
            TextField("Group name", text: $newGroup)
            Button("Create") { if !newGroup.isEmpty { store.setGroup(newGroup, for: id) } }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            content()
        }
    }

    @ViewBuilder private func groupPicker(_ s: Shortcut) -> some View {
        Menu {
            ForEach(store.groups, id: \.self) { group in
                Button(group) { store.setGroup(group, for: id) }
            }
            if !store.groups.isEmpty { Divider() }
            Button("New Group…") { newGroup = ""; askingForGroup = true }
            if !s.group.isEmpty {
                Button("No Group") { store.setGroup("", for: id) }
            }
        } label: {
            HStack(spacing: 6) {
                if !s.group.isEmpty {
                    Circle().fill(store.color(ofGroup: s.group).color).frame(width: 8, height: 8)
                }
                Text(s.group.isEmpty ? "No Group" : s.group)
            }
        }
        if !s.group.isEmpty {
            HStack(spacing: 8) {
                ForEach(GroupColor.allCases) { color in
                    let selected = store.color(ofGroup: s.group) == color
                    Button {
                        store.setColor(color, ofGroup: s.group)
                    } label: {
                        Circle()
                            .fill(color.color)
                            .frame(width: 16, height: 16)
                            .overlay(Circle().stroke(.white, lineWidth: selected ? 2 : 0).padding(-3))
                    }
                    .buttonStyle(.plain)
                    .help(color.title)
                    .accessibilityLabel(color.title)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(.leading, 3)
            Text("Every shortcut in \(s.group) uses this color.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

/// Three checks that say whether the shortcut will work when you type it.
private struct StatusChecks: View {
    @Environment(ShortcutStore.self) private var store
    let shortcut: Shortcut

    var body: some View {
        let validation = ShellGenerator.validate(shortcut, among: store.shortcuts)
        VStack(alignment: .leading, spacing: 6) {
            nameCheck
            switch validation {
            case .ok:
                check(.ok, "Works in \(shells)")
            case .warning(let message):
                check(.warning, message)
            case .error(let message):
                check(.error, message)
            }
            loadedCheck(validation)
        }
        .font(.callout)
    }

    private var shells: String {
        let connected = ShellKind.allCases.filter { store.connectedShells.contains($0) }.map(\.title)
        return (connected.isEmpty ? ["zsh", "bash"] : connected).formatted(.list(type: .and))
    }

    @ViewBuilder private var nameCheck: some View {
        if let path = ShellGenerator.existingCommand(named: shortcut.name) {
            check(.warning, "Replaces \(path) in your terminal")
        } else if !shortcut.name.isEmpty {
            check(.ok, "Name is free on this Mac")
        }
    }

    @ViewBuilder private func loadedCheck(_ validation: ValidationResult) -> some View {
        if !shortcut.isEnabled {
            check(.off, "Turned off, not in your terminal")
        } else if validation.isError {
            check(.off, "Left out until it's fixed")
        } else if store.connectedShells.isEmpty {
            check(.warning, "Connect a shell to use it")
        } else {
            check(.ok, "Loaded in new terminal windows")
        }
    }

    private enum State { case ok, warning, error, off }

    private func check(_ state: State, _ text: String) -> some View {
        let (symbol, color): (String, Color) = switch state {
        case .ok: ("checkmark.circle.fill", .green)
        case .warning: ("exclamationmark.triangle.fill", .orange)
        case .error: ("xmark.circle.fill", .red)
        case .off: ("minus.circle.fill", .secondary)
        }
        return Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol).foregroundStyle(color)
        }
    }
}
