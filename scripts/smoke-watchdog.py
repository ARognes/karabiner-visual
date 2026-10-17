#!/usr/bin/env python3
"""Exercise the real app's headless watchdog using temporary fixtures only."""
import base64
import json
from pathlib import Path
import subprocess
import tempfile
import time

exe = Path(__file__).resolve().parents[1] / 'dist/Karabiner Visual.app/Contents/MacOS/KarabinerVisual'
if not exe.exists():
    raise SystemExit('Run ./scripts/build-app.sh first.')
with tempfile.TemporaryDirectory() as directory:
    root = Path(directory)
    config = root / 'karabiner.json'
    state = root / 'state'
    state.mkdir()
    original = {'profiles': [{'name': 'Test', 'selected': True}]}
    rule = {'description': 'Karabiner Visual · Managed bindings [46D81C99]', 'manipulators': []}
    applied = {'profiles': [{'name': 'Test', 'selected': True, 'complex_modifications': {'rules': [rule]}}]}
    journal = {
        'configPath': str(config), 'profileName': 'Test',
        'before': base64.b64encode(json.dumps(original).encode()).decode(),
        # Swift pretty JSON uses newlines/spaces; derive its canonical output using an empty trial rule generated below.
        'appliedRule': '', 'deadline': time.time() - 978307200 + 0.6,
    }
    # JSONSerialization .prettyPrinted uses two spaces around the colon for object values in Foundation.
    canonical = '{\n  "description" : "Karabiner Visual · Managed bindings [46D81C99]",\n  "manipulators" : [\n\n  ]\n}'
    journal['appliedRule'] = base64.b64encode(canonical.encode()).decode()
    config.write_text(json.dumps(applied))
    (state / 'trial.json').write_text(json.dumps(journal))
    subprocess.run([str(exe), '--watchdog', str(config), str(state)], check=True, timeout=5)
    assert not (state / 'trial.json').exists(), 'Watchdog did not clear journal'
    assert json.loads(config.read_text()) == original, 'Watchdog failed to restore original configuration'
    print('PASS: real watchdog restored expired trial without starting the UI')
