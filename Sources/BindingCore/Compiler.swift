import Foundation

public enum Compiler {
    public static let managedDescription = "Karabiner Visual · Managed bindings [46D81C99]"
    public static func validate(_ workspace: Workspace) throws {
        guard workspace.version == 1 else { throw AppError("This workspace was saved by an unsupported version.") }
        let active = workspace.bindings.filter(\.enabled)
        for rule in active {
            guard !rule.name.trimmingCharacters(in: .whitespaces).isEmpty else { throw AppError("Give each binding a name.") }
            if rule.behavior == .advanced {
                _ = try advancedManipulators(rule)
                continue
            }
            for action in [rule.trigger] + rule.outputSequence + (rule.behavior == .tapHold ? [rule.hold] : []) {
                guard KeyCatalog.keys.contains(action.key), action.modifiers.allSatisfy(KeyCatalog.modifiers.contains) else { throw AppError("Unsupported key in \(rule.name).") }
            }
            guard (50...2000).contains(rule.tapTimeout) else { throw AppError("Tap timeout must be between 50 and 2000 ms.") }
            if rule.behavior == .tapHold && !KeyCatalog.modifiers.contains(rule.hold.key) && !["right_command", "right_option", "right_control", "right_shift", "fn"].contains(rule.hold.key) {
                throw AppError("Choose a modifier to hold in \(rule.name).")
            }
            if rule.behavior == .layer {
                guard !rule.mappings.isEmpty else { throw AppError("Add at least one mapping to \(rule.name).") }
                guard Set(rule.mappings.map(\.from)).count == rule.mappings.count else { throw AppError("Each key in a layer needs a unique mapping.") }
                for mapping in rule.mappings {
                    guard KeyCatalog.keys.contains(mapping.from), KeyCatalog.keys.contains(mapping.to.key), mapping.to.modifiers.allSatisfy(KeyCatalog.modifiers.contains), mapping.from != rule.trigger.key else { throw AppError("Invalid layer mapping in \(rule.name). The activation key cannot also be a layer binding.") }
                }
            }
        }
        let visual = active.filter { $0.behavior != .advanced }
        for (index, a) in visual.enumerated() {
            for b in visual.dropFirst(index + 1) where a.trigger.key == b.trigger.key && Set(a.trigger.modifiers) == Set(b.trigger.modifiers) {
                if a.bundleID.isEmpty || b.bundleID.isEmpty || a.bundleID == b.bundleID {
                    throw AppError("“\(a.name)” and “\(b.name)” overlap. Change their triggers or app conditions before trying.")
                }
            }
        }
    }
    /// Validate the editable envelope without restricting Karabiner's action vocabulary.
    /// Karabiner remains responsible for version-specific semantic validation.
    public static func advancedManipulators(_ rule: BindingRule) throws -> [[String: Any]] {
        let data = Data((rule.advancedJSON ?? BindingRule.advancedExample).utf8)
        let value: Any
        do { value = try JSONSerialization.jsonObject(with: data) }
        catch { throw AppError("Invalid JSON in \(rule.name): \(error.localizedDescription)") }
        guard let manipulators = value as? [[String: Any]], !manipulators.isEmpty else {
            throw AppError("\(rule.name): enter a nonempty JSON array of Karabiner manipulators.")
        }
        for (index, m) in manipulators.enumerated() {
            let label = "\(rule.name), manipulator \(index + 1)"
            guard let type = m["type"] as? String, !type.isEmpty else { throw AppError("\(label): type is required.") }
            if type == "basic" {
                guard let from = m["from"] as? [String: Any], !from.isEmpty else { throw AppError("\(label): basic requires a from object.") }
            }
            for field in ["conditions", "to_if_alone", "to_if_held_down", "to_if_other_key_pressed", "to_after_key_up"] {
                if let value = m[field], !(value is [[String: Any]]) { throw AppError("\(label): \(field) must be an array of objects.") }
            }
            if type == "basic", let to = m["to"], !(to is [[String: Any]]) { throw AppError("\(label): to must be an array of objects.") }
            for field in ["parameters", "to_delayed_action"] {
                if let value = m[field], !(value is [String: Any]) { throw AppError("\(label): \(field) must be an object.") }
            }
        }
        return manipulators
    }
    static func event(_ action: KeyAction) -> [String: Any] {
        var result: [String: Any] = [action.key.hasPrefix("button") ? "pointing_button" : "key_code": action.key]
        if !action.modifiers.isEmpty { result["modifiers"] = action.modifiers }
        return result
    }
    static func from(_ action: KeyAction) -> [String: Any] {
        var result = event(KeyAction(action.key))
        result["modifiers"] = ["mandatory": action.modifiers]
        return result
    }
    public static func rule(_ workspace: Workspace) throws -> [String: Any] {
        try validate(workspace)
        var activation: [[String: Any]] = []
        var layerKeys: [[String: Any]] = []
        for binding in workspace.bindings where binding.enabled {
            if binding.behavior == .advanced {
                activation.append(contentsOf: try advancedManipulators(binding))
                continue
            }
            var conditions: [[String: Any]] = []
            if !binding.bundleID.isEmpty {
                conditions.append(["type": "frontmost_application_if", "bundle_identifiers": ["^" + NSRegularExpression.escapedPattern(for: binding.bundleID) + "$"]])
            }
            var base: [String: Any] = ["type":"basic", "from":from(binding.trigger)]
            if !conditions.isEmpty { base["conditions"] = conditions }
            switch binding.behavior {
            case .remap: base["to"] = binding.outputSequence.map(event)
            case .tapHold:
                var held = event(binding.hold); held["lazy"] = true
                base["to"] = [held]
                base["to_if_alone"] = binding.outputSequence.map(event)
                base["parameters"] = ["basic.to_if_alone_timeout_milliseconds":binding.tapTimeout]
            case .advanced: break // Handled above; preserve custom fields verbatim.
            case .layer:
                let variable = "kv_" + binding.id.uuidString.lowercased()
                base["to"] = [["set_variable":["name":variable, "value":1]]]
                base["to_after_key_up"] = [["set_variable":["name":variable, "value":0]]]
                base["to_if_alone"] = binding.outputSequence.map(event)
                base["parameters"] = ["basic.to_if_alone_timeout_milliseconds":binding.tapTimeout]
                for mapping in binding.mappings {
                    layerKeys.append(["type":"basic", "from":from(KeyAction(mapping.from)), "to":[event(mapping.to)], "conditions":conditions + [["type":"variable_if", "name":variable, "value":1]]])
                }
            }
            activation.append(base)
        }
        return ["description": managedDescription, "manipulators": layerKeys + activation]
    }
    public static func pretty(_ value: Any) throws -> Data {
        try JSONSerialization.data(withJSONObject: value, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    }
}
