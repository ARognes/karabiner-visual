import Foundation
import Darwin

public struct ConfigurationInfo {
    public var profile: String
    public var existingRules: Int
    public var possibleConflicts: [String]
}

private struct TrialJournal: Codable {
    var configPath: String
    var profileName: String
    var before: Data
    var appliedRule: Data
    var deadline: Date
}

public final class KarabinerAdapter {
    public let configURL: URL
    public let storageURL: URL
    public var journalURL: URL { storageURL.appendingPathComponent("trial.json") }
    public init(configURL: URL, storageURL: URL) { self.configURL = configURL; self.storageURL = storageURL }
    public static var defaultConfigURL: URL {
        let base = ProcessInfo.processInfo.environment["XDG_CONFIG_HOME"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config")
        return base.appendingPathComponent("karabiner/karabiner.json")
    }
    private func locked<T>(_ body: () throws -> T) throws -> T {
        try FileManager.default.createDirectory(at: storageURL, withIntermediateDirectories: true)
        let fd = open(storageURL.appendingPathComponent("trial.lock").path, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
        guard fd >= 0 else { throw AppError("Cannot open trial lock.") }
        defer { close(fd) }
        guard flock(fd, LOCK_EX) == 0 else { throw AppError("Cannot lock trial state.") }
        defer { flock(fd, LOCK_UN) }
        return try body()
    }
    private func document(_ data: Data) throws -> [String: Any] {
        guard let doc = try JSONSerialization.jsonObject(with: data) as? [String: Any], doc["profiles"] is [[String: Any]] else { throw AppError("Karabiner configuration has no valid profiles.") }
        for profile in doc["profiles"] as! [[String: Any]] {
            if let value = profile["complex_modifications"] {
                guard let complex = value as? [String: Any] else { throw AppError("Invalid complex modifications; configuration was not changed.") }
                if let rules = complex["rules"], !(rules is [[String: Any]]) { throw AppError("Invalid rule list; configuration was not changed.") }
            }
        }
        return doc
    }
    private func selected(_ profiles: [[String: Any]]) throws -> Int {
        let selected = profiles.indices.filter { profiles[$0]["selected"] as? Bool == true }
        if profiles.count == 1 && selected.isEmpty { return 0 }
        guard selected.count == 1 else { throw AppError("Select one profile in Karabiner-Elements first.") }
        return selected[0]
    }
    private func rules(_ profile: [String: Any]) -> [[String: Any]] {
        (profile["complex_modifications"] as? [String: Any])?["rules"] as? [[String: Any]] ?? []
    }
    private func owned(_ rule: [String: Any]) -> Bool { rule["description"] as? String == Compiler.managedDescription }
    public func inspect(_ workspace: Workspace) throws -> ConfigurationInfo {
        let doc = try document(Data(contentsOf: configURL))
        let profiles = doc["profiles"] as! [[String: Any]]
        let profile = profiles[try selected(profiles)]
        let external = rules(profile).filter { !owned($0) }
        let inputs = Set(workspace.bindings.filter(\.enabled).flatMap { [$0.trigger.key] + ($0.behavior == .layer ? $0.mappings.map(\.from) : []) })
        let hasAdvanced = workspace.bindings.contains { $0.enabled && $0.behavior == .advanced }
        var conflicts: [String] = []
        for rule in external {
            let manipulators = rule["manipulators"] as? [[String: Any]] ?? []
            if hasAdvanced || manipulators.contains(where: { manipulator in
                guard let from = manipulator["from"] as? [String: Any] else { return false }
                if from["any"] != nil { return true }
                if let key = (from["key_code"] ?? from["pointing_button"]) as? String, inputs.contains(key) { return true }
                return (from["simultaneous"] as? [[String: Any]] ?? []).contains { item in
                    guard let key = (item["key_code"] ?? item["pointing_button"]) as? String else { return false }
                    return inputs.contains(key)
                }
            }) { conflicts.append(rule["description"] as? String ?? "Existing rule") }
        }
        return ConfigurationInfo(profile: profile["name"] as? String ?? "Unnamed", existingRules: external.count, possibleConflicts: conflicts)
    }
    public func begin(_ workspace: Workspace, duration: TimeInterval = 30) throws {
        try locked {
            guard !FileManager.default.fileExists(atPath: journalURL.path) else { throw AppError("Resolve the previous trial before starting another.") }
            let generated = try Compiler.rule(workspace)
            let oldData = try Data(contentsOf: configURL)
            var doc = try document(oldData)
            var profiles = doc["profiles"] as! [[String: Any]]
            let index = try selected(profiles)
            guard let name = profiles[index]["name"] as? String, profiles.filter({ $0["name"] as? String == name }).count == 1 else { throw AppError("The active Karabiner profile needs a unique name.") }
            var complex = profiles[index]["complex_modifications"] as? [String: Any] ?? [:]
            var current = rules(profiles[index])
            guard current.filter(owned).count <= 1 else { throw AppError("Multiple managed groups found. Resolve them in Karabiner first.") }
            if let slot = current.firstIndex(where: owned) { current[slot] = generated } else { current.append(generated) }
            complex["rules"] = current; profiles[index]["complex_modifications"] = complex; doc["profiles"] = profiles
            let journal = TrialJournal(configPath: configURL.path, profileName: name, before: oldData, appliedRule: try Compiler.pretty(generated), deadline: Date().addingTimeInterval(duration))
            try oldData.write(to: storageURL.appendingPathComponent("last-backup.json"), options: .atomic)
            try JSONEncoder().encode(journal).write(to: journalURL, options: .atomic)
            do {
                guard try Data(contentsOf: configURL) == oldData else { throw AppError("Karabiner settings changed during preparation. Try again.") }
                // Resolve symlinks: replacing a symlink itself prevents Karabiner from observing its target.
                try Compiler.pretty(doc).write(to: configURL.resolvingSymlinksInPath(), options: .atomic)
            } catch {
                try? FileManager.default.removeItem(at: journalURL)
                throw error
            }
        }
    }
    public var hasTrial: Bool { FileManager.default.fileExists(atPath: journalURL.path) }
    public func remaining() throws -> TimeInterval {
        let journal = try JSONDecoder().decode(TrialJournal.self, from: Data(contentsOf: journalURL))
        return max(0, journal.deadline.timeIntervalSinceNow)
    }
    public func keep() throws {
        try locked {
            let journal = try JSONDecoder().decode(TrialJournal.self, from: Data(contentsOf: journalURL))
            guard journal.deadline > Date() else { throw AppError("Trial expired. Revert it before trying again.") }
            let doc = try document(Data(contentsOf: configURL))
            let profiles = doc["profiles"] as! [[String: Any]]
            guard let p = profiles.first(where: { $0["name"] as? String == journal.profileName }),
                  let rule = rules(p).first(where: owned), try Compiler.pretty(rule) == journal.appliedRule else { throw AppError("The trial's managed rules were changed outside the app. Revert to resolve the trial.") }
            try FileManager.default.removeItem(at: journalURL)
        }
    }
    /// Restore only the app's group. Preserve unrelated edits made during a trial.
    public func revert(onlyIfExpired: Bool = false) throws {
        try locked {
            guard hasTrial else { return }
            let journal = try JSONDecoder().decode(TrialJournal.self, from: Data(contentsOf: journalURL))
            if onlyIfExpired && journal.deadline > Date() { return }
            guard journal.configPath == configURL.path else { throw AppError("Trial belongs to a different configuration file.") }
            let data = try Data(contentsOf: configURL)
            if data == journal.before {
                try FileManager.default.removeItem(at: journalURL)
                return
            }
            var doc = try document(data)
            var profiles = doc["profiles"] as! [[String: Any]]
            let indices = profiles.indices.filter { profiles[$0]["name"] as? String == journal.profileName }
            guard indices.count == 1 else { throw AppError("Trial profile was renamed or removed. Restore last-backup.json manually; the app will not overwrite other profiles.") }
            let index = indices[0]
            var current = rules(profiles[index])
            guard current.filter(owned).count <= 1 else { throw AppError("Duplicate managed groups prevent automatic recovery.") }
            if let active = current.first(where: owned), try Compiler.pretty(active) != journal.appliedRule {
                throw AppError("Managed rules changed outside the app. Recovery backup is in \(storageURL.path).")
            }
            let before = try document(journal.before)["profiles"] as! [[String: Any]]
            let oldProfile = before.first { $0["name"] as? String == journal.profileName }!
            let oldRules = rules(oldProfile)
            let oldManaged = oldRules.first(where: owned)
            let slot = current.firstIndex(where: owned) ?? current.count
            current.removeAll(where: owned)
            if let oldManaged { current.insert(oldManaged, at: min(slot, current.count)) }
            var complex = profiles[index]["complex_modifications"] as? [String: Any] ?? [:]
            complex["rules"] = current
            if current.isEmpty && (oldProfile["complex_modifications"] as? [String: Any])?["rules"] == nil { complex.removeValue(forKey: "rules") }
            if complex.isEmpty && oldProfile["complex_modifications"] == nil { profiles[index].removeValue(forKey: "complex_modifications") }
            else { profiles[index]["complex_modifications"] = complex }
            doc["profiles"] = profiles
            guard try Data(contentsOf: configURL) == data else { throw AppError("Configuration changed during recovery. Retry Revert.") }
            try Compiler.pretty(doc).write(to: configURL.resolvingSymlinksInPath(), options: .atomic)
            try FileManager.default.removeItem(at: journalURL)
        }
    }
}
