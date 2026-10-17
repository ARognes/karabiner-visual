# Karabiner Visual

A native macOS workbench for iterating on keyboard and mouse bindings. Built with Swift and SwiftUI; Karabiner-Elements runs the generated rules.

## Run

Requires macOS 14+, Xcode with Swift 6, and a configured Karabiner-Elements profile.

```sh
./scripts/build-app.sh
open "dist/Karabiner Visual.app"
```

Open `Package.swift` in Xcode to develop. The script creates an ad-hoc signed local app; this is not a notarized distribution build. No third-party packages are required.

## Editing loop

1. Create a binding or start with the navigation-layer template.
2. Click **Capture input**, then press a key or click a mouse button inside the capture area. Alternatively click the keyboard icon beside any key picker, choose a keyboard, click a key, and confirm with **Use key**.
3. Choose a shortcut, tap/hold modifier, momentary layer, or complex JSON rule. Visual bindings can send an ordered sequence of keys/buttons and optionally target an application.
4. Click **Try changes**. The entire current draft is written to the selected Karabiner profile for 30 seconds.
5. Test in the target application, then **Keep** or **Revert**. Expiration reverts the trial. Draft edits remain saved.

Bindings match their specified modifiers exactly. Modifier buttons refer to left-side modifiers. Tap/hold uses a lazy modifier: another key activates the modifier; releasing alone within the timeout sends the tap action. Layers activate immediately on key-down and reset on key-up. Layer member rules precede ordinary app-managed bindings. Earlier layers win when simultaneously active layers map the same member key.

## Configuration and recovery

- Draft: `~/Library/Application Support/KarabinerVisual/workspace.json`.
- Karabiner path: `$XDG_CONFIG_HOME/karabiner/karabiner.json`, or `~/.config/karabiner/karabiner.json`.
- One identified managed group is appended to the active profile. On later edits its position is retained. Other rules, profiles, device settings and global settings are preserved.
- Existing rules may win over app rules. Potential key overlaps are shown before a trial; this is conservative detection, not a complete condition solver.
- A backup and durable trial journal are saved before applying. Revert restores only the managed group, preserving unrelated external edits.
- A separate watchdog process restores expired trials if the editor exits unexpectedly. Relaunch also recovers pending trials. Recovery refuses to overwrite externally changed managed rules or renamed profiles; errors identify the recovery directory.
- A power loss can leave a trial in the config until the app is relaunched. There is no installed login agent in this version. Normal quit reverts an active trial; closing the window leaves the watchdog running.
- Like other config writers, the adapter cannot make an atomic transaction with Karabiner's own settings UI. It checks for changed file contents immediately before writing; avoid simultaneous configuration edits.

Configuration-writing tests use isolated fixtures, not the user's live configuration. The optional `KARABINER_VISUAL_CONFIG` and `KARABINER_VISUAL_DATA_DIR` environment variables override paths for development.

## Current limits

Capture sees AppKit events **after existing Karabiner remaps**, only while the capture area has focus. Original physical keys, standalone modifier keys and modifier side can be selected manually. The key catalog covers common ANSI keys, F1–F20 and mouse buttons 1–8; numeric keypad keys; international and media controls are not yet covered. The capture area accepts shortcuts itself, although system-reserved shortcuts may still be intercepted by macOS.

Mouse modification must already be enabled for the device in Karabiner. The app does not change device settings. The visual controls do not yet expose trackpad conditions, scrolling, timed actions, chords or leader modes; these can be authored through complex JSON when supported by your installed Karabiner version.

The typing field is a convenience for feeling a mapping. It is **not** telemetry from Karabiner and does not identify which rule fired. “Configuration written” does not confirm Karabiner has loaded it. Generated JSON can be inspected and exported. Text DSL import, existing JSON-to-visual-model import and raw physical input capture are future work.

## Verification

```sh
CLANG_MODULE_CACHE_PATH="$PWD/.build/clang-cache" \
SWIFTPM_MODULECACHE_OVERRIDE="$PWD/.build/module-cache" \
swift test --disable-sandbox

python3 scripts/smoke-watchdog.py
```

The compiler and adapter are isolated in `BindingCore`; SwiftUI and capture live in `KarabinerVisual`. The behavior model is Codable Swift data, independent of Karabiner output.

## Visual key selection

The keyboard overlay offers simplified US ANSI layouts for Logitech MK670 / Wave Keys (Mac mode), Apple Magic Keyboard, and Apple Magic Keyboard with Numeric Keypad. The selected layout is remembered across launches. Key selection remains pending until **Use key**; Cancel leaves the binding unchanged. The searchable list also includes mouse buttons and keys outside the diagram. Hold-modifier selection disables non-modifier keys.

Layouts are visual selection aids, not device filters: bindings still apply to every matching keyboard. Diagrams simplify physical spacing and the Wave contour. Hardware-only keys, Touch ID, and power are not represented as remappable actions. On Wave Keys, select Mac mode with Fn + O; function-row events depend on Fn Lock (see [Logitech setup](https://support.logi.com/hc/en-ca/articles/17177588154135-Getting-Started-Wave-Keys-MK670-Combo)).

## Complex rules and action sequences

Use **Add action** to send multiple keys/buttons in order from a shortcut or tap-alone branch. **Move up** changes sequence order; **Remove** removes an additional action. No delay is inserted automatically. Layer member outputs still use a single action in the visual editor.

Choose **Add binding → Complex rule (JSON)** for an editable JSON array of Karabiner manipulators. The starter example maps the simultaneous J+K chord to Escape. You can author multiple inputs, conditions, variables, shell commands, output sequences, timing branches, and mouse manipulators supported by Karabiner. Paste the contents of a rule's `manipulators` array, not a whole configuration or community rules file. **Edit this binding as complex JSON** converts a visual binding, including its app condition and layer rules.

Custom manipulators preserve all their fields and internal order. Visual layer members still precede other bindings; remaining bindings follow sidebar order. The visual trigger/app fields do not apply in JSON mode: define inputs and conditions in the JSON itself. Switching back to a visual behavior restores its saved visual fields; it does not translate JSON edits into visual controls.

JSON syntax and basic envelope structure are checked before preview/export/trial. This is not a complete Karabiner schema or version validator, and configuration-written status does not prove Karabiner accepted a rule. When an enabled complex rule is present, all external rules are conservatively reported as potential conflicts; arbitrary internal overlaps are not solved. Disabled incomplete drafts are saved but not compiled.

Complex rules use the same managed group, backup, trial, Keep/Revert, and watchdog recovery as visual bindings. Revert restores configuration; it cannot undo shell commands or other actions already executed. Existing version-1 drafts remain readable.
