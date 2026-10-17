import Foundation

public enum Behavior: String, Codable, CaseIterable, Identifiable {
    case remap = "Shortcut", tapHold = "Tap / hold", layer = "Layer", advanced = "Advanced JSON"
    public var id: String { rawValue }
}

public struct KeyAction: Codable, Equatable {
    public var key: String
    public var modifiers: [String]
    public init(_ key: String = "escape", modifiers: [String] = []) {
        self.key = key; self.modifiers = modifiers
    }
    public var label: String { modifiers.map { KeyCatalog.label($0) }.joined() + KeyCatalog.label(key) }
}

public struct LayerMapping: Codable, Equatable, Identifiable {
    public var id = UUID()
    public var from: String
    public var to: KeyAction
    public init(_ from: String, _ to: String) { self.from = from; self.to = KeyAction(to) }
}

public struct BindingRule: Codable, Equatable, Identifiable {
    public var id = UUID()
    public var name = "New binding"
    public var enabled = true
    public var trigger = KeyAction("caps_lock")
    public var behavior = Behavior.remap
    public var output = KeyAction("escape")
    // Optional additions preserve decoding of existing version-1 drafts.
    public var additionalOutputs: [KeyAction]?
    public var advancedJSON: String?
    public var outputSequence: [KeyAction] { [output] + (additionalOutputs ?? []) }
    public var displaySummary: String { behavior == .advanced ? summary : "\(trigger.label) → \(summary)" }
    public static let advancedExample = """
    [
      {
        "type": "basic",
        "from": {
          "simultaneous": [{"key_code": "j"}, {"key_code": "k"}],
          "modifiers": {"optional": ["any"]}
        },
        "to": [{"key_code": "escape"}]
      }
    ]
    """
    public var hold = KeyAction("left_control")
    public var tapTimeout = 200
    public var bundleID = ""
    public var mappings = [LayerMapping("h", "left_arrow"), LayerMapping("j", "down_arrow"), LayerMapping("k", "up_arrow"), LayerMapping("l", "right_arrow")]
    public init() {}
    public var summary: String {
        switch behavior {
        case .remap: return outputSequence.map(\.label).joined(separator: " → ")
        case .tapHold: return "Tap \(output.label) · Hold \(hold.label)"
        case .advanced: return "Custom Karabiner manipulators"
        case .layer: return "\(mappings.count) layer bindings"
        }
    }
}

public struct Workspace: Codable, Equatable {
    public var version = 1
    public var bindings: [BindingRule] = []
    public init() {}
}

public enum KeyCatalog {
    public static let modifiers = ["left_command", "left_option", "left_control", "left_shift"]
    public static let keys: [String] = {
        var result = Array("abcdefghijklmnopqrstuvwxyz1234567890").map { String($0) }
        result += ["escape", "caps_lock", "tab", "spacebar", "return_or_enter", "delete_or_backspace", "delete_forward", "left_arrow", "down_arrow", "up_arrow", "right_arrow", "home", "end", "insert", "page_up", "page_down", "hyphen", "equal_sign", "open_bracket", "close_bracket", "backslash", "semicolon", "quote", "comma", "period", "slash", "grave_accent_and_tilde"]
        result += (0...9).map { "keypad_\($0)" }
        result += ["keypad_num_lock", "keypad_slash", "keypad_asterisk", "keypad_hyphen", "keypad_plus", "keypad_enter", "keypad_period", "keypad_equal_sign"]
        result += (1...20).map { "f\($0)" }
        result += modifiers + ["right_command", "right_option", "right_control", "right_shift", "fn"]
        result += (1...8).map { "button\($0)" }
        return result
    }()
    public static func label(_ key: String) -> String {
        let labels = ["escape":"Esc", "caps_lock":"Caps Lock", "tab":"Tab", "spacebar":"Space", "return_or_enter":"Return", "delete_or_backspace":"Delete", "delete_forward":"Forward Delete", "left_arrow":"←", "right_arrow":"→", "up_arrow":"↑", "down_arrow":"↓", "left_command":"⌘", "left_option":"⌥", "left_control":"⌃", "left_shift":"⇧", "right_command":"Right ⌘", "right_option":"Right ⌥", "right_control":"Right ⌃", "right_shift":"Right ⇧"]
        if let label = labels[key] { return label }
        if key.hasPrefix("button") { return "Mouse \(key.dropFirst(6))" }
        return key.replacingOccurrences(of: "_", with: " ").capitalized
    }
}

public struct AppError: LocalizedError {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}
