import SwiftUI
import AppKit
import BindingCore

struct WorkbenchView: View {
    @EnvironmentObject var store: AppStore
    @State private var search = ""
    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                List(selection: $store.selection) {
                    Section("Your bindings") {
                        ForEach(store.workspace.bindings.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) || $0.trigger.label.localizedCaseInsensitiveContains(search) }) { rule in
                            HStack(spacing: 10) {
                                Image(systemName: rule.behavior == .layer ? "square.3.layers.3d" : (rule.trigger.key.hasPrefix("button") ? "computermouse" : "keyboard"))
                                    .foregroundStyle(rule.enabled ? Color.accentColor : Color.secondary)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(rule.name).fontWeight(.medium)
                                    Text(rule.displaySummary).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                }
                                if !rule.enabled { Image(systemName: "pause.circle").foregroundStyle(.secondary) }
                            }.padding(.vertical, 5).tag(rule.id)
                        }
                    }
                }
                .searchable(text: $search, prompt: "Find a binding")
                Divider()
                HStack {
                    Menu { Button("New binding") { store.add() }; Button("Navigation layer") { store.add(layer: true) }; Button("Complex rule (JSON)") { store.add(advanced: true) } } label: { Label("Add binding", systemImage: "plus") }
                    .menuStyle(.borderlessButton).fixedSize()
                    Spacer()
                    Button { store.remove() } label: { Image(systemName: "minus") }.buttonStyle(.borderless).disabled(store.selection == nil)
                }.padding(14).disabled(store.trial)
            }
            .navigationTitle("Bindings")
            .navigationSplitViewColumnWidth(min: 240, ideal: 270, max: 340)
        } detail: {
            VStack(spacing: 0) {
                if store.trial { trialBar }
                if let id = store.selection, store.workspace.bindings.contains(where: { $0.id == id }) {
                    let rule = Binding<BindingRule>(get: { store.workspace.bindings.first(where: { $0.id == id }) ?? BindingRule() }, set: { store.update($0) })
                    RuleEditor(rule: rule).id(id)
                } else { emptyState }
                Divider()
                HStack(spacing: 8) {
                    Circle().fill(store.trial ? Color.orange : Color.secondary.opacity(0.4)).frame(width: 6, height: 6)
                    Text(store.status).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Text(store.profile).font(.caption).foregroundStyle(.secondary)
                }.padding(.horizontal, 20).padding(.vertical, 12)
            }
            .navigationTitle("Karabiner Visual")
            .toolbar {
                ToolbarItemGroup {
                    Button { store.undo() } label: { Label("Undo edit", systemImage: "arrow.uturn.backward") }.disabled(!store.canUndo)
                    Button { store.preview = true } label: { Label("Generated configuration", systemImage: "curlybraces") }
                    Button { store.export() } label: { Label("Export", systemImage: "square.and.arrow.up") }
                    Button { store.prepareTrial() } label: { Label("Try changes", systemImage: "play.fill") }
                        .buttonStyle(.borderedProminent).disabled(store.trial)
                }
            }
        }
        .frame(minWidth: 900, minHeight: 660)
        .alert("Could not complete that change", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button("OK") { store.error = nil }
        } message: { Text(store.error ?? "") }
        .confirmationDialog("Existing rules may take priority", isPresented: $store.showConflictConfirmation, titleVisibility: .visible) {
            Button("Try with existing rules") { store.beginTrial() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("These rules use some of the same controls. Existing rules retain their order; the first matching rule wins.\n\n" + store.conflicts.joined(separator: "\n")) }
        .sheet(isPresented: $store.preview) { previewSheet }
    }
    private var trialBar: some View {
        HStack(spacing: 14) {
            Image(systemName: "timer").font(.title2)
            VStack(alignment: .leading, spacing: 3) {
                Text("Try it out · \(store.seconds)s remaining").fontWeight(.semibold).monospacedDigit()
                Text("Switch to your target app. Changes revert unless you keep them.").font(.caption)
            }
            Spacer()
            Button("Revert") { store.revert() }
            Button("Keep") { store.keep() }.buttonStyle(.borderedProminent)
        }.padding(18).background(Color.orange.opacity(0.12))
    }
    private var emptyState: some View {
        VStack(spacing: 20) {
            Image(systemName: "keyboard.badge.ellipsis").font(.system(size: 54)).foregroundStyle(.tint)
            Text("Make your controls feel natural.").font(.title).fontWeight(.semibold)
            Text("Start with one key. Change what it does. Try it for 30 seconds.")
                .foregroundStyle(.secondary)
            HStack {
                Button("Create a binding") { store.add() }.buttonStyle(.borderedProminent)
                Button("Start with a navigation layer") { store.add(layer: true) }
            }.disabled(store.trial)
            Text("Powered by Karabiner-Elements").font(.caption).foregroundStyle(.tertiary)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    private var previewSheet: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack { Text("Generated Karabiner rules").font(.title2); Spacer(); Button("Done") { store.preview = false } }
            Text("A preview of this draft. Viewing or exporting does not activate it.").foregroundStyle(.secondary)
            ScrollView {
                Text(previewText).font(.system(.caption, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            }
        }.padding(24).frame(width: 700, height: 520)
    }
    private var previewText: String {
        do { return String(decoding: try Compiler.pretty(Compiler.rule(store.workspace)), as: UTF8.self) }
        catch { return error.localizedDescription }
    }
}

struct RuleEditor: View {
    @EnvironmentObject var store: AppStore
    @Binding var rule: BindingRule
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                Picker("Behavior", selection: $rule.behavior) { ForEach(Behavior.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                if rule.behavior != .advanced {
                GroupBox {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack { Label("When I press", systemImage: "hand.tap").font(.headline); Spacer(); Button(store.capture ? "Cancel capture" : "Capture input") { store.capture.toggle() } }
                        if store.capture {
                            CaptureView(onCapture: { rule.trigger = $0; store.capture = false }, onCancel: { store.capture = false }).frame(height: 76)
                            Text("Capture reads input after existing remaps. For an original key or a lone modifier, use the picker below. Modifier shortcuts default to left-side modifiers.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        ActionPicker(action: $rule.trigger)
                    }.padding(10)
                }
                }
                GroupBox {
                    VStack(alignment: .leading, spacing: 16) {
                        switch rule.behavior {
                        case .advanced:
                            Text("Karabiner manipulators").font(.headline)
                            Text("Enter a JSON array of manipulators. Each can define its own inputs, conditions, actions, and timing. Their order is preserved.").foregroundStyle(.secondary)
                            TextEditor(text: Binding(get: { rule.advancedJSON ?? BindingRule.advancedExample }, set: { rule.advancedJSON = $0 }))
                                .font(.system(.body, design: .monospaced))
                                .frame(minHeight: 320)
                                .accessibilityLabel("Karabiner manipulator JSON")
                            Text(advancedValidation).font(.caption).foregroundStyle(.secondary)
                            Text("Karabiner checks feature support and behavior. Conflict detection is conservative. Revert restores configuration; it cannot undo actions already executed by a rule.").font(.caption).foregroundStyle(.secondary)
                            Link("Karabiner rule reference", destination: URL(string: "https://karabiner-elements.pqrs.org/docs/json/complex-modifications-manipulator-definition/")!)
                        case .remap:
                            Text("Send these actions in order").font(.headline)
                            OutputSequenceEditor(first: $rule.output, additional: $rule.additionalOutputs)
                        case .tapHold:
                            Text("Tap alone").font(.headline)
                            OutputSequenceEditor(first: $rule.output, additional: $rule.additionalOutputs)
                            HStack {
                                Text("Hold as")
                                KeyPicker(title: "Hold modifier", key: $rule.hold.key, allowedKeys: KeyCatalog.modifiers + ["right_command", "right_option", "right_control", "right_shift", "fn"])
                            }
                            Text("The modifier is sent when another key is pressed. A quick release alone sends the tap action.").font(.caption).foregroundStyle(.secondary)
                            timeout
                        case .layer:
                            Text("While this control is down").font(.headline)
                            Text("These keys take on new actions until you release the layer control.").font(.callout).foregroundStyle(.secondary)
                            LayerDiagram(trigger: rule.trigger.label, mappings: rule.mappings)
                            ForEach($rule.mappings) { $mapping in
                                HStack(spacing: 12) {
                                    KeyPicker(title: "From", key: $mapping.from)
                                    Image(systemName: "arrow.right").foregroundStyle(.tertiary)
                                    ActionPicker(action: $mapping.to)
                                    Button { rule.mappings.removeAll { $0.id == mapping.id } } label: { Image(systemName: "minus.circle") }.buttonStyle(.borderless).help("Remove mapping")
                                }
                            }
                            Button("Add layer mapping", systemImage: "plus") {
                                if let key = KeyCatalog.keys.first(where: { candidate in candidate != rule.trigger.key && !rule.mappings.contains { $0.from == candidate } }) { rule.mappings.append(LayerMapping(key, "escape")) }
                            }
                            Divider()
                            Text("Tap alone instead").font(.headline)
                            OutputSequenceEditor(first: $rule.output, additional: $rule.additionalOutputs)
                            timeout
                        }
                    }.padding(10)
                }
                if rule.behavior != .advanced {
                GroupBox {
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Where it works", systemImage: "app.dashed").font(.headline)
                        HStack {
                            TextField("All apps · or enter an app bundle ID", text: $rule.bundleID).textFieldStyle(.roundedBorder)
                            Button("Choose app…") { chooseApp() }
                            if !rule.bundleID.isEmpty { Button("All apps") { rule.bundleID = "" } }
                        }
                        Text(rule.bundleID.isEmpty ? "Available in every app. Extra held modifiers do not match this binding." : "Only while this application is frontmost.").font(.caption).foregroundStyle(.secondary)
                    }.padding(10)
                }
                Button("Edit this binding as complex JSON") {
                    do {
                        var draft = Workspace(); draft.bindings = [rule]
                        draft.bindings[0].enabled = true
                        let generated = try Compiler.rule(draft)
                        rule.advancedJSON = String(decoding: try Compiler.pretty(generated["manipulators"]!), as: UTF8.self)
                        rule.behavior = .advanced
                    } catch { store.error = error.localizedDescription }
                }
                }
            }.disabled(store.trial).padding(26)
            VStack(alignment: .leading, spacing: 10) {
                Label("Try typing here", systemImage: "text.cursor").font(.headline)
                TextField("A space to feel the result…", text: $store.testText).textFieldStyle(.roundedBorder)
                Text("For app-specific bindings, test in that app. This field shows normal macOS text input; it does not verify which Karabiner rule fired.").font(.caption).foregroundStyle(.secondary)
            }.padding(.horizontal, 26).padding(.bottom, 26)
        }
        .onDisappear { store.capture = false }
    }
    private var advancedValidation: String {
        do {
            let count = try Compiler.advancedManipulators(rule).count
            return "\(count) manipulators · JSON structure valid"
        } catch { return error.localizedDescription }
    }
    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 8) {
                TextField("Binding name", text: $rule.name).font(.title).fontWeight(.semibold).textFieldStyle(.plain)
                Text(rule.displaySummary).foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("Enabled", isOn: $rule.enabled).toggleStyle(.switch).fixedSize()
        }
    }
    private var timeout: some View {
        HStack {
            Text("Tap timeout")
            Slider(value: Binding(get: { Double(rule.tapTimeout) }, set: { rule.tapTimeout = Int($0) }), in: 50...1000, step: 25)
            Text("\(rule.tapTimeout) ms").monospacedDigit().frame(width: 70, alignment: .trailing)
        }
    }
    private func chooseApp() {
        let panel = NSOpenPanel(); panel.directoryURL = URL(fileURLWithPath: "/Applications"); panel.allowedContentTypes = [.application]; panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier { rule.bundleID = id }
    }
}
struct OutputSequenceEditor: View {
    @Binding var first: KeyAction
    @Binding var additional: [KeyAction]?
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ActionPicker(action: $first)
            ForEach(Array((additional ?? []).indices), id: \.self) { index in
                HStack {
                    Text("\(index + 2).").foregroundStyle(.secondary)
                    ActionPicker(action: Binding(get: {
                        let actions = additional ?? []
                        return actions.indices.contains(index) ? actions[index] : KeyAction()
                    }, set: { value in
                        var actions = additional ?? []
                        guard actions.indices.contains(index) else { return }
                        actions[index] = value; additional = actions
                    }))
                    Button("Move up") {
                        var actions = additional ?? []
                        if index == 0 { let old = first; first = actions[0]; actions[0] = old }
                        else { actions.swapAt(index, index - 1) }
                        additional = actions
                    }
                    Button("Remove") {
                        var actions = additional ?? []
                        actions.remove(at: index); additional = actions
                    }
                }
            }
            Button("Add action", systemImage: "plus") { additional = (additional ?? []) + [KeyAction()] }
            Text("Actions are sent in order without an added delay. Use complex JSON for timing or other action types.").font(.caption).foregroundStyle(.secondary)
        }
    }
}
struct KeyPicker: View {
    var title: String
    @Binding var key: String
    var allowedKeys: [String] = KeyCatalog.keys
    @State private var showKeyboard = false
    var body: some View {
        HStack(spacing: 4) {
            Picker(title, selection: $key) { ForEach(allowedKeys, id: \.self) { Text(KeyCatalog.label($0)).tag($0) } }
                .labelsHidden().frame(minWidth: 90, maxWidth: 170).accessibilityLabel(title)
            Button { showKeyboard = true } label: { Image(systemName: "keyboard") }
                .help("Choose \(title.lowercased()) on a keyboard")
                .accessibilityLabel("Choose \(title.lowercased()) on a keyboard")
        }
        .sheet(isPresented: $showKeyboard) { KeyboardPicker(key: $key, allowedKeys: allowedKeys) }
    }
}
struct ActionPicker: View {
    @Binding var action: KeyAction
    var body: some View {
        HStack(spacing: 6) {
            KeyPicker(title: "Key or mouse button", key: $action.key)
            ForEach(KeyCatalog.modifiers, id: \.self) { modifier in
                Toggle(KeyCatalog.label(modifier), isOn: Binding(get: { action.modifiers.contains(modifier) }, set: { enabled in
                    if enabled { action.modifiers.append(modifier) } else { action.modifiers.removeAll { $0 == modifier } }
                })).toggleStyle(.button).help(modifier.replacingOccurrences(of: "_", with: " "))
            }
        }
    }
}
struct LayerDiagram: View {
    var trigger: String
    var mappings: [LayerMapping]
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Hold \(trigger)", systemImage: "square.3.layers.3d").font(.callout).foregroundStyle(.tint)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 100))], spacing: 10) {
                ForEach(mappings) { mapping in
                    VStack(spacing: 8) {
                        Text(KeyCatalog.label(mapping.from)).font(.headline)
                        Image(systemName: "arrow.down").font(.caption).foregroundStyle(.tertiary)
                        Text(mapping.to.label).font(.title3)
                    }.frame(maxWidth: .infinity).padding(12).background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
                }
            }
        }.padding(14).background(Color.accentColor.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
    }
}
