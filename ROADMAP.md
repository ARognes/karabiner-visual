# Roadmap

## 1. Native editing loop — implemented foundation

SwiftUI editor, armed key/mouse capture, manual selection, shortcut output, tap/hold modifiers, momentary layers with a visual map, app conditions, draft autosave and edit undo. Karabiner compilation, JSON preview/export, 30-second Try/Keep/Revert, backups and watchdog recovery. Compiler/adapter tests against isolated configuration fixtures.

Acceptance: create a binding, inspect generated output, trial it against an isolated config, keep or recover it without damaging unrelated configuration. Physical behavior still requires hands-on validation on the user's target keyboard and mouse.

## 2. Confidence and fast iteration

Validate physical capture options with Karabiner active. Improve modifier-side handling, international/keypad/media controls, discoverable searchable key selection, and an app picker. Add a guided first-run check for active profile and mouse-device settings. Surface simple-modification interactions and layer-member overlaps. Add test scenarios and distinguish predicted behavior from observed events. Validate sleep/wake and held-key transitions during configuration reloads before claiming full recovery coverage.

Acceptance: users can understand why a binding did not match and can reliably select an already-remapped physical control.

## 3. Richer composition

Add ordered action sequences, chords and leader modes only after the core loop is comfortable. Preserve these as first-class behavior-model concepts. Add compact flow explanations and reusable named behaviors. Introduce a textual representation as an optional view of visual configuration, with lossless round trips for supported behaviors.

Acceptance: each new behavior has visible timing semantics, meaningful tests and a readable explanation in the editor.

## 4. Distribution and independent-engine experiment

Package signing/notarization, installer/update story, broader macOS testing, optional persistent recovery helper, migrations, and import/export versioning. Keep Karabiner as the production runtime.

In a future separate branch, investigate owning execution while reusing the virtual-device driver. Gate it on physical input capture, latency, device hot-plug, stuck-key recovery and signing feasibility. No replacement engine is part of this initial app.
