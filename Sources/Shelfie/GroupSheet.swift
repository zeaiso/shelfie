import SwiftUI

/// What the group sheet should do.
struct GroupSheetRequest: Identifiable {
    let id = UUID()
    /// The group to change, or nil for a new one.
    var editing: String?
    /// A shortcut to move into the new group.
    var moving: Shortcut.ID?
}

/// Makes a new group, or changes one: its name and its color, with a preview of how it looks.
struct GroupSheet: View {
    @Environment(ShortcutStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    /// The group being changed, or nil to make a new one.
    var editing: String?
    /// Called with the group's name after Create or Save.
    var done: (String) -> Void = { _ in }

    @State private var name = ""
    @State private var color = GroupColor.blue
    @State private var hexText = ""
    @FocusState private var nameFocused: Bool

    private var problem: String? { store.groupNameProblem(name, renaming: editing) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(editing == nil ? "New Group" : "Edit Group").font(.title2.bold())
                Text("Name it the way you think about it, like Work, Servers or Daily.")
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Name").font(.callout).foregroundStyle(.secondary)
                TextField("Name", text: $name, prompt: Text("Work"))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .focused($nameFocused)
                    .onSubmit(save)
                // Always one line high, so the sheet doesn't jump while typing.
                Text(name.isEmpty ? " " : (problem ?? " "))
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Color").font(.callout).foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    ForEach(GroupColor.allCases) { c in
                        Button { color = c } label: {
                            Circle()
                                .fill(c.color)
                                .frame(width: 22, height: 22)
                                .overlay(Circle().stroke(Color.primary, lineWidth: color == c ? 2 : 0).padding(-4))
                        }
                        .buttonStyle(.plain)
                        .help(c.title)
                        .accessibilityLabel(c.title)
                        .accessibilityAddTraits(color == c ? .isSelected : [])
                    }
                }
                .padding(.leading, 4)

                // Any other color: pick it, or type its hex code.
                HStack(spacing: 8) {
                    ColorPicker("Custom color", selection: Binding(
                        get: { color.color },
                        set: { if let hex = GroupColor.hex(of: $0), let c = GroupColor(saved: hex) { color = c } }),
                                supportsOpacity: false)
                        .labelsHidden()
                        .overlay(Circle().stroke(Color.primary, lineWidth: color.isCustom ? 2 : 0).padding(-3).allowsHitTesting(false))
                        .help("Pick any color")
                    TextField("Hex", text: $hexText, prompt: Text("#FF8800"))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))
                        .frame(width: 100)
                        .onChange(of: hexText) { _, text in
                            if let c = GroupColor(saved: text), GroupColor.normalizedHex(text) != nil, c.rawValue != color.hex {
                                color = c
                            }
                        }
                    if !hexText.isEmpty && GroupColor.normalizedHex(hexText) == nil {
                        Text("Six digits, like #FF8800").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(.leading, 2)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Preview").font(.callout).foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    Image(systemName: "folder.fill").foregroundStyle(color.color)
                    Text(name.isEmpty ? "Work" : name).font(.callout.weight(.semibold)).foregroundStyle(color.color)
                    Spacer()
                    SymbolTile(symbol: "terminal", color: color.color, size: 24)
                    SymbolTile(symbol: "folder", color: color.color, size: 24)
                    SymbolTile(symbol: "macwindow.badge.plus", color: color.color, size: 24)
                }
                .padding(10)
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: Corner.radius))
            }

            HStack {
                if editing != nil {
                    Text("Its shortcuts move with it.").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(editing == nil ? "Create Group" : "Save") { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(problem != nil)
            }
        }
        .padding(20)
        .frame(width: 420)
        .onChange(of: color) { _, c in
            if GroupColor.normalizedHex(hexText) != c.hex { hexText = c.hex }
        }
        .onAppear {
            defer { hexText = color.hex }
            if let editing {
                name = editing
                color = store.color(ofGroup: editing)
            } else {
                // A color no group uses yet, if there is one.
                let used = Set(store.groups.map { store.color(ofGroup: $0) })
                color = GroupColor.allCases.first { !used.contains($0) && $0 != .gray } ?? .blue
            }
            nameFocused = true
        }
    }

    private func save() {
        guard problem == nil else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let editing {
            if trimmed != editing { store.renameGroup(editing, to: trimmed) }
            // A group that only came from its shortcuts becomes one of yours, so it stays when it's empty.
            if !store.savedGroups.contains(trimmed) { store.savedGroups.append(trimmed) }
            store.setColor(color, ofGroup: trimmed)
        } else {
            store.createGroup(trimmed, color: color)
        }
        done(trimmed)
        dismiss()
    }
}
