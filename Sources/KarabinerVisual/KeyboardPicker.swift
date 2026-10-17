import SwiftUI
import BindingCore

private enum KeyboardStyle: String, CaseIterable, Identifiable {
    case wave, apple, appleExtended
    var id: String { rawValue }
    var title: String {
        switch self {
        case .wave: return "Logitech MK670 / Wave Keys"
        case .apple: return "Apple Magic Keyboard"
        case .appleExtended: return "Apple Magic Keyboard · Numeric Keypad"
        }
    }
}

struct KeyboardPicker: View {
    @Binding var key: String
    var allowedKeys: [String] = KeyCatalog.keys
    @Environment(\.dismiss) private var dismiss
    @AppStorage("keyboardLayout") private var layout = "wave"
    @State private var pending: String
    @State private var search = ""
    private var style: KeyboardStyle { KeyboardStyle(rawValue: layout) ?? .wave }

    init(key: Binding<String>, allowedKeys: [String] = KeyCatalog.keys) {
        _key = key
        self.allowedKeys = allowedKeys
        _pending = State(initialValue: key.wrappedValue)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Choose a key").font(.title2.bold())
                    Text("Click a key, then use it in your binding.").foregroundStyle(.secondary)
                }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            Picker("Keyboard", selection: $layout) {
                ForEach(KeyboardStyle.allCases) { Text($0.title).tag($0.rawValue) }
            }.frame(maxWidth: 480)
            Text("US ANSI · simplified layout · macOS modifier labels").font(.caption).foregroundStyle(.secondary)
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        row([("escape", 1.5)] + (1...12).map { ("f\($0)", 1.0) })
                        row([("grave_accent_and_tilde", 1)] + Array("1234567890").map { (String($0), 1.0) } + [("hyphen", 1), ("equal_sign", 1), ("delete_or_backspace", 1.5)])
                        row([("tab", 1.5)] + Array("qwertyuiop").map { (String($0), 1.0) } + [("open_bracket", 1), ("close_bracket", 1), ("backslash", 1)])
                        row([("caps_lock", 1.8)] + Array("asdfghjkl").map { (String($0), 1.0) } + [("semicolon", 1), ("quote", 1), ("return_or_enter", 1.7)])
                        row([("left_shift", 2.3)] + Array("zxcvbnm").map { (String($0), 1.0) } + [("comma", 1), ("period", 1), ("slash", 1), ("right_shift", 2.2)])
                        row(bottomRow)
                        if style != .appleExtended {
                            row([("left_arrow", 1), ("down_arrow", 1), ("up_arrow", 1), ("right_arrow", 1)])
                                .frame(maxWidth: .infinity, alignment: .trailing)
                        }
                    }
                    if style == .appleExtended {
                        VStack(spacing: 6) {
                            row([("f13", 1), ("f14", 1), ("f15", 1)])
                            row([("fn", 1), ("home", 1), ("page_up", 1)])
                            row([("delete_forward", 1), ("end", 1), ("page_down", 1)])
                            Color.clear.frame(height: 36)
                            row([("up_arrow", 1)])
                            row([("left_arrow", 1), ("down_arrow", 1), ("right_arrow", 1)])
                        }
                    }
                    if style != .apple { keypad }
                }.padding(14)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 16))
            }
            Text(style == .wave ? "Wave Keys: use Mac mode (Fn + O). Function keys may require Fn Lock. Hardware-only Fn and device-switch actions may not reach Karabiner." : "Function-row behavior depends on macOS settings. Touch ID and power are not remappable keys.")
                .font(.caption).foregroundStyle(.secondary)
            Divider()
            HStack {
                Text("All keys & mouse buttons").font(.headline)
                TextField("Search keys", text: $search).textFieldStyle(.roundedBorder).frame(width: 220)
            }
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 110))], spacing: 6) {
                    ForEach(allowedKeys.filter { search.isEmpty || KeyCatalog.label($0).localizedCaseInsensitiveContains(search) || $0.localizedCaseInsensitiveContains(search) }, id: \.self) { code in
                        Button { pending = code } label: {
                            Text(KeyCatalog.label(code)).lineLimit(1).frame(maxWidth: .infinity).padding(5)
                        }.tint(pending == code ? .accentColor : .secondary)
                    }
                }
            }.frame(height: 100)
            HStack {
                Text("Selected: \(KeyCatalog.label(pending))").fontWeight(.medium)
                Text(pending).font(.caption.monospaced()).foregroundStyle(.secondary)
                Spacer()
                Button("Use key") { key = pending; dismiss() }
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                    .disabled(!allowedKeys.contains(pending))
            }
        }.padding(24).frame(width: 880)
    }

    private var bottomRow: [(String, Double)] {
        if style == .wave {
            return [("left_control", 1.5), ("fn", 1), ("left_option", 1.2), ("left_command", 1.2), ("spacebar", 5), ("right_command", 1.2), ("right_option", 1.2), ("right_control", 1.2)]
        }
        var result: [(String, Double)] = style == .apple ? [("fn", 1)] : []
        result += [("left_control", 1), ("left_option", 1), ("left_command", 1.3), ("spacebar", 5), ("right_command", 1.3), ("right_option", 1)]
        if style == .appleExtended { result.append(("right_control", 1)) }
        return result
    }

    private var keypad: some View {
        VStack(alignment: .leading, spacing: 6) {
            if style == .wave {
                row([("delete_forward", 1), ("home", 1), ("end", 1), ("page_up", 1), ("page_down", 1)])
            } else {
                row((16...19).map { ("f\($0)", 1.0) })
            }
            row([("keypad_num_lock", 1), ("keypad_equal_sign", 1), ("keypad_slash", 1), ("keypad_asterisk", 1)])
            row([("keypad_7", 1), ("keypad_8", 1), ("keypad_9", 1), ("keypad_hyphen", 1)])
            row([("keypad_4", 1), ("keypad_5", 1), ("keypad_6", 1), ("keypad_plus", 1)])
            row([("keypad_1", 1), ("keypad_2", 1), ("keypad_3", 1), ("keypad_enter", 1)])
            row([("keypad_0", 2), ("keypad_period", 1)])
        }
    }

    private func row(_ keys: [(String, Double)]) -> some View {
        HStack(spacing: 5) {
            ForEach(keys, id: \.0) { code, width in
                Button { pending = code } label: {
                    Text(cap(code)).font(.system(size: 11, weight: .medium))
                        .lineLimit(1).minimumScaleFactor(0.65)
                        .frame(width: 30 * width + 5 * (width - 1), height: 36)
                        .background(pending == code ? Color.accentColor : Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 5))
                        .foregroundStyle(pending == code ? Color.white : Color.primary)
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.primary.opacity(0.12)))
                }.buttonStyle(.plain).disabled(!allowedKeys.contains(code))
                    .accessibilityLabel(code.replacingOccurrences(of: "_", with: " "))
                    .accessibilityAddTraits(pending == code ? .isSelected : [])
                    .help("\(KeyCatalog.label(code)) · \(code)")
            }
        }
    }

    private func cap(_ code: String) -> String {
        let symbols = ["grave_accent_and_tilde": "` ~", "hyphen": "-", "equal_sign": "=", "open_bracket": "[", "close_bracket": "]", "backslash": "\\", "semicolon": ";", "quote": "'", "comma": ",", "period": ".", "slash": "/", "delete_or_backspace": "⌫", "delete_forward": "Del", "return_or_enter": "↵", "caps_lock": "Caps", "page_up": "PgUp", "page_down": "PgDn", "left_control": "⌃", "right_control": "⌃", "left_option": "⌥", "right_option": "⌥", "left_command": "⌘", "right_command": "⌘", "left_shift": "⇧", "right_shift": "⇧", "keypad_num_lock": "Clear", "keypad_equal_sign": "=", "keypad_slash": "/", "keypad_asterisk": "*", "keypad_hyphen": "−", "keypad_plus": "+", "keypad_enter": "Enter", "keypad_period": "."]
        if let symbol = symbols[code] { return symbol }
        if code.hasPrefix("keypad_") { return String(code.dropFirst(7)) }
        return KeyCatalog.label(code)
    }
}
