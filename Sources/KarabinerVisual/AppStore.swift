import SwiftUI
import AppKit
import BindingCore

@MainActor
final class AppStore: ObservableObject {
    @Published var workspace = Workspace()
    @Published var selection: UUID?
    @Published var error: String?
    @Published var status = "Drafts stay local until you click Try."
    @Published var trial = false
    @Published var seconds = 30
    @Published var profile = "Karabiner"
    @Published var conflicts: [String] = []
    @Published var showConflictConfirmation = false
    @Published var capture = false
    @Published var preview = false
    @Published var testText = ""
    private var history: [Workspace] = []
    private var timer: Timer?
    private var loadFailed = false
    let adapter: KarabinerAdapter
    let storage: URL
    private var draftURL: URL { storage.appendingPathComponent("workspace.json") }
    var canUndo: Bool { !history.isEmpty && !trial }

    init() {
        storage = ProcessInfo.processInfo.environment["KARABINER_VISUAL_DATA_DIR"].map { URL(fileURLWithPath: $0) } ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("KarabinerVisual")
        adapter = KarabinerAdapter(configURL: ProcessInfo.processInfo.environment["KARABINER_VISUAL_CONFIG"].map { URL(fileURLWithPath: $0) } ?? KarabinerAdapter.defaultConfigURL, storageURL: storage)
        do {
            if FileManager.default.fileExists(atPath: draftURL.path) {
                workspace = try JSONDecoder().decode(Workspace.self, from: Data(contentsOf: draftURL))
                guard workspace.version == 1 else { throw AppError("Workspace version is not supported.") }
            }
            selection = workspace.bindings.first?.id
        } catch { self.error = "Could not load your saved draft: \(error.localizedDescription)"; loadFailed = true }
        do { try adapter.revert() } catch { self.error = error.localizedDescription; trial = adapter.hasTrial }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }
    func refresh() {
        do { let info = try adapter.inspect(workspace); profile = info.profile; conflicts = info.possibleConflicts }
        catch { profile = "Not connected" }
    }
    func change(_ next: Workspace) {
        guard !trial, !loadFailed, next != workspace else { return }
        history.append(workspace)
        if history.count > 100 { history.removeFirst() }
        workspace = next
        save()
    }
    func save() {
        do {
            try FileManager.default.createDirectory(at: storage, withIntermediateDirectories: true)
            let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(workspace).write(to: draftURL, options: .atomic)
            status = "Draft saved · not yet applied"
        } catch { self.error = error.localizedDescription }
        refresh()
    }
    func add(layer: Bool = false, advanced: Bool = false) {
        var rule = BindingRule()
        if advanced { rule.name = "Complex rule"; rule.behavior = .advanced; rule.advancedJSON = BindingRule.advancedExample }
        if layer { rule.name = "Navigation"; rule.behavior = .layer }
        var next = workspace; next.bindings.append(rule); change(next); selection = rule.id
    }
    func update(_ rule: BindingRule) {
        guard let i = workspace.bindings.firstIndex(where: { $0.id == rule.id }) else { return }
        var next = workspace; next.bindings[i] = rule; change(next)
    }
    func remove() {
        var next = workspace; next.bindings.removeAll { $0.id == selection }; change(next); selection = next.bindings.first?.id
    }
    func undo() {
        guard let old = history.popLast(), !trial else { return }; workspace = old; selection = old.bindings.first?.id; save()
    }
    func prepareTrial() {
        capture = false
        do {
            guard !loadFailed else { throw AppError("Fix the saved workspace before applying changes.") }
            try Compiler.validate(workspace)
            let info = try adapter.inspect(workspace); profile = info.profile; conflicts = info.possibleConflicts
            if conflicts.isEmpty { beginTrial() } else { showConflictConfirmation = true }
        } catch { self.error = error.localizedDescription }
    }
    func beginTrial() {
        do {
            try adapter.begin(workspace)
            trial = true; seconds = 30
            let watchdog = Process()
            watchdog.executableURL = Bundle.main.executableURL
            watchdog.arguments = ["--watchdog", adapter.configURL.path, storage.path]
            do { try watchdog.run() }
            catch { try adapter.revert(); trial = false; throw AppError("Could not start the recovery watchdog. Your trial was reverted.") }
            status = "Trial configuration written. Try your controls in the target app."
        } catch { self.error = error.localizedDescription }
    }
    func keep() {
        do { try adapter.keep(); trial = false; status = "Kept in Karabiner · \(profile)" }
        catch { self.error = error.localizedDescription; tick() }
    }
    @discardableResult func revert() -> Bool {
        do { try adapter.revert(); trial = false; status = "Previous bindings restored. Your draft is saved."; return true }
        catch { self.error = error.localizedDescription; return false }
    }
    private func tick() {
        guard trial else { return }
        if !adapter.hasTrial { trial = false; status = "Trial ended · previous bindings restored"; return }
        do { seconds = Int(ceil(try adapter.remaining())); if seconds <= 0 { _ = revert() } }
        catch { self.error = error.localizedDescription }
    }
    func export() {
        do {
            let data = try Compiler.pretty(["title":"Karabiner Visual", "rules":[Compiler.rule(workspace)]])
            let panel = NSSavePanel(); panel.nameFieldStringValue = "karabiner-visual.json"; panel.allowedContentTypes = [.json]
            if panel.runModal() == .OK, let url = panel.url { try data.write(to: url, options: .atomic) }
        } catch { self.error = error.localizedDescription }
    }
}
