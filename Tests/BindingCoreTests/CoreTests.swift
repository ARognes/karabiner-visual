import XCTest
@testable import BindingCore

final class CoreTests: XCTestCase {
    func workspace(_ behavior: Behavior = .remap) -> Workspace {
        var w = Workspace(); var b = BindingRule(); b.behavior = behavior; w.bindings = [b]; return w
    }
    func fixture() throws -> (KarabinerAdapter, URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let config = dir.appendingPathComponent("karabiner.json")
        let doc: [String: Any] = ["global":["show_in_menu_bar":false], "profiles":[
            ["name":"Daily", "selected":true, "devices":[["ignore":true]], "complex_modifications":["parameters":["basic.to_if_alone_timeout_milliseconds":500], "rules":[["description":"Existing", "manipulators":[["type":"basic", "from":["key_code":"a"], "to":[["key_code":"b"]]]]]]]],
            ["name":"Other", "selected":false, "simple_modifications":[]]
        ]]
        try Compiler.pretty(doc).write(to: config)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return (KarabinerAdapter(configURL: config, storageURL: dir.appendingPathComponent("state")), config)
    }
    func read(_ url: URL) throws -> [String: Any] { try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any] }
    func testShortcutCompilation() throws {
        var w = workspace(); w.bindings[0].output = KeyAction("c", modifiers:["left_command"])
        let m = try Compiler.rule(w)["manipulators"] as! [[String: Any]]
        let to = m[0]["to"] as! [[String: Any]]
        XCTAssertEqual(to[0]["key_code"] as? String, "c")
        XCTAssertEqual(to[0]["modifiers"] as? [String], ["left_command"])
        XCTAssertNil(m[0]["to_if_alone"])
    }
    func testKeypadKeysCompileAsDistinctKeyCodes() throws {
        for key in KeyCatalog.keys.filter({ $0.hasPrefix("keypad_") }) {
            var w = workspace()
            w.bindings[0].trigger.key = key
            w.bindings[0].output.key = "keypad_enter"
            let m = try Compiler.rule(w)["manipulators"] as! [[String: Any]]
            XCTAssertEqual((m[0]["from"] as! [String: Any])["key_code"] as? String, key)
            XCTAssertEqual((m[0]["to"] as! [[String: Any]])[0]["key_code"] as? String, "keypad_enter")
        }
    }
    func testMouseAndAppCondition() throws {
        var w = workspace(); w.bindings[0].trigger.key = "button4"; w.bindings[0].bundleID = "com.example.Editor"
        let m = try Compiler.rule(w)["manipulators"] as! [[String: Any]]
        XCTAssertEqual((m[0]["from"] as! [String: Any])["pointing_button"] as? String, "button4")
        XCTAssertEqual((m[0]["conditions"] as! [[String: Any]])[0]["bundle_identifiers"] as? [String], ["^com\\.example\\.Editor$"])
    }
    func testTapHoldUsesLazyModifierAndAloneTimeout() throws {
        let m = try Compiler.rule(workspace(.tapHold))["manipulators"] as! [[String: Any]]
        XCTAssertEqual((m[0]["to"] as! [[String: Any]])[0]["lazy"] as? Bool, true)
        XCTAssertEqual((m[0]["parameters"] as! [String: Int])["basic.to_if_alone_timeout_milliseconds"], 200)
        XCTAssertNotNil(m[0]["to_if_alone"])
    }
    func testLayerExpansionAndReleaseCleanup() throws {
        let m = try Compiler.rule(workspace(.layer))["manipulators"] as! [[String: Any]]
        XCTAssertEqual(m.count, 5)
        let activation = m.last!
        let variable = ((activation["to"] as! [[String: Any]])[0]["set_variable"] as! [String: Any])["name"] as! String
        let cleanup = (activation["to_after_key_up"] as! [[String: Any]])[0]["set_variable"] as! [String: Any]
        XCTAssertEqual(cleanup["name"] as? String, variable)
        XCTAssertEqual(cleanup["value"] as? Int, 0)
        XCTAssertEqual((m[0]["conditions"] as! [[String: Any]])[0]["name"] as? String, variable)
    }
    func testOverlappingDraftsRejected() {
        var w = workspace(); w.bindings.append(BindingRule()); XCTAssertThrowsError(try Compiler.validate(w))
        w.bindings[0].bundleID = "com.example.One"; w.bindings[1].bundleID = "com.example.Two"
        XCTAssertNoThrow(try Compiler.validate(w))
    }
    func testDisabledRuleIsNotCompiled() throws {
        var w = workspace(); w.bindings[0].enabled = false
        XCTAssertEqual((try Compiler.rule(w)["manipulators"] as! [[String: Any]]).count, 0)
    }
    func testDuplicateLayerKeysRejected() {
        var w = workspace(.layer); w.bindings[0].mappings.append(LayerMapping("h", "a"))
        XCTAssertThrowsError(try Compiler.validate(w))
    }
    func testTrialPreservesOtherSettingsAndReverts() throws {
        let (adapter, url) = try fixture(); let original = try Compiler.pretty(read(url))
        try adapter.begin(workspace())
        let doc = try read(url); let profiles = doc["profiles"] as! [[String: Any]]
        XCTAssertEqual((profiles[0]["devices"] as! [[String: Bool]])[0]["ignore"], true)
        XCTAssertEqual((doc["global"] as! [String: Bool])["show_in_menu_bar"], false)
        XCTAssertTrue(adapter.hasTrial)
        try adapter.revert()
        XCTAssertEqual(try Compiler.pretty(read(url)), original)
        XCTAssertFalse(adapter.hasTrial)
    }
    func testRollbackPreservesConcurrentUnrelatedEdits() throws {
        let (adapter, url) = try fixture(); try adapter.begin(workspace())
        var doc = try read(url); doc["global"] = ["show_in_menu_bar":true]
        try Compiler.pretty(doc).write(to: url)
        try adapter.revert()
        XCTAssertEqual((try read(url)["global"] as! [String: Bool])["show_in_menu_bar"], true)
    }
    func testKeepAndNextTrialRestorePreviouslyKeptRules() throws {
        let (adapter, url) = try fixture(); try adapter.begin(workspace()); try adapter.keep()
        let kept = try Compiler.pretty(read(url))
        var w = workspace(); w.bindings[0].output.key = "spacebar"
        try adapter.begin(w); try adapter.revert()
        XCTAssertEqual(try Compiler.pretty(read(url)), kept)
    }
    func testSecondTrialCannotOverwriteJournal() throws {
        let (adapter, _) = try fixture(); try adapter.begin(workspace())
        XCTAssertThrowsError(try adapter.begin(workspace()))
        try adapter.revert()
    }
    func testExternalManagedChangesRefuseDestructiveRollback() throws {
        let (adapter, url) = try fixture(); try adapter.begin(workspace())
        var doc = try read(url); var profiles = doc["profiles"] as! [[String: Any]]
        var complex = profiles[0]["complex_modifications"] as! [String: Any]
        var rules = complex["rules"] as! [[String: Any]]; rules[1]["manipulators"] = []
        complex["rules"] = rules; profiles[0]["complex_modifications"] = complex; doc["profiles"] = profiles
        try Compiler.pretty(doc).write(to: url)
        let changed = try Data(contentsOf: url)
        XCTAssertThrowsError(try adapter.revert())
        XCTAssertEqual(try Data(contentsOf: url), changed)
        XCTAssertTrue(adapter.hasTrial)
    }
    func testExpiredTrialCannotBeKept() throws {
        let (adapter, _) = try fixture(); try adapter.begin(workspace(), duration: -1)
        XCTAssertThrowsError(try adapter.keep()); try adapter.revert(onlyIfExpired: true)
        XCTAssertFalse(adapter.hasTrial)
    }
    func testExistingConflictIsReported() throws {
        let (adapter, _) = try fixture(); var w = workspace(); w.bindings[0].trigger.key = "a"
        XCTAssertEqual(try adapter.inspect(w).possibleConflicts, ["Existing"])
    }
    func testRecoveryAfterRestart() throws {
        let (adapter, url) = try fixture(); let original = try Compiler.pretty(read(url))
        try adapter.begin(workspace())
        let restarted = KarabinerAdapter(configURL: url, storageURL: adapter.storageURL)
        try restarted.revert()
        XCTAssertEqual(try Compiler.pretty(read(url)), original)
    }
    func testNoComplexModificationsRoundTrip() throws {
        let (adapter, url) = try fixture()
        let doc: [String: Any] = ["profiles":[["name":"Daily", "selected":true]]]
        try Compiler.pretty(doc).write(to: url)
        try adapter.begin(workspace()); try adapter.revert()
        XCTAssertEqual(try Compiler.pretty(read(url)), try Compiler.pretty(doc))
    }
    func testSingleProfileWithoutSelectedFlag() throws {
        let (adapter, url) = try fixture()
        let doc: [String: Any] = ["profiles":[["name":"Default"]]]
        try Compiler.pretty(doc).write(to: url)
        XCTAssertEqual(try adapter.inspect(workspace()).profile, "Default")
        try adapter.begin(workspace()); try adapter.revert()
        XCTAssertEqual(try Compiler.pretty(read(url)), try Compiler.pretty(doc))
    }
    func testMalformedRulesAreNeverOverwritten() throws {
        let (adapter, url) = try fixture()
        let doc: [String: Any] = ["profiles":[["name":"Default", "complex_modifications":["rules":"invalid"]]]]
        let original = try Compiler.pretty(doc); try original.write(to: url)
        XCTAssertThrowsError(try adapter.begin(workspace()))
        XCTAssertEqual(try Data(contentsOf: url), original)
        XCTAssertFalse(adapter.hasTrial)
    }
    func testCrashBetweenJournalAndConfigWriteCanRecover() throws {
        let (adapter, url) = try fixture()
        let original = try Data(contentsOf: url)
        try adapter.begin(workspace())
        // Represents the original file surviving a crash before the atomic config replacement.
        try original.write(to: url)
        try adapter.revert()
        XCTAssertFalse(adapter.hasTrial)
        XCTAssertEqual(try Data(contentsOf: url), original)
    }

    func testOldDraftDecodesWithoutNewFields() throws {
        var document = try JSONSerialization.jsonObject(with: JSONEncoder().encode(workspace())) as! [String: Any]
        var bindings = document["bindings"] as! [[String: Any]]
        bindings[0].removeValue(forKey: "additionalOutputs")
        bindings[0].removeValue(forKey: "advancedJSON")
        document["bindings"] = bindings
        let restored = try JSONDecoder().decode(Workspace.self, from: Compiler.pretty(document))
        XCTAssertEqual(restored.bindings[0].outputSequence, [KeyAction("escape")])
        XCTAssertNoThrow(try Compiler.rule(restored))
    }
    func testOrderedOutputsAcrossVisualBehaviors() throws {
        for behavior in [Behavior.remap, .tapHold, .layer] {
            var w = workspace(behavior)
            w.bindings[0].output = KeyAction("c", modifiers: ["left_command"])
            w.bindings[0].additionalOutputs = [KeyAction("button4"), KeyAction("v", modifiers: ["left_command"])]
            let manipulators = try Compiler.rule(w)["manipulators"] as! [[String: Any]]
            let branch = behavior == .remap ? "to" : "to_if_alone"
            let outputs = manipulators.last![branch] as! [[String: Any]]
            XCTAssertEqual(outputs.count, 3)
            XCTAssertEqual(outputs[0]["key_code"] as? String, "c")
            XCTAssertEqual(outputs[1]["pointing_button"] as? String, "button4")
            XCTAssertEqual(outputs[2]["key_code"] as? String, "v")
        }
    }
    func testAdvancedFieldsRoundTripThroughTrialAndRevert() throws {
        let (adapter, url) = try fixture()
        let original = try Data(contentsOf: url)
        var w = workspace(.advanced)
        w.bindings[0].advancedJSON = """
        [
          {
            "type": "basic",
            "from": {"simultaneous": [{"key_code":"j"},{"key_code":"k"}]},
            "conditions": [{"type":"device_if","identifiers":[{"vendor_id":123}]}],
            "to": [{"set_variable":{"name":"mode","value":1}},{"shell_command":"true"}],
            "to_delayed_action": {"to_if_invoked":[{"key_code":"escape"}]},
            "parameters": {"basic.simultaneous_threshold_milliseconds":75}
          },
          {"type":"mouse_basic","flip":["vertical_wheel"]}
        ]
        """
        let decoded = try JSONDecoder().decode(Workspace.self, from: JSONEncoder().encode(w))
        let expected = try Compiler.advancedManipulators(w.bindings[0])
        XCTAssertEqual(try Compiler.pretty(Compiler.rule(decoded)["manipulators"]!), try Compiler.pretty(expected))
        try adapter.begin(decoded)
        let profiles = try read(url)["profiles"] as! [[String: Any]]
        let complex = profiles[0]["complex_modifications"] as! [String: Any]
        let rules = complex["rules"] as! [[String: Any]]
        XCTAssertEqual(try Compiler.pretty(rules.last!["manipulators"]!), try Compiler.pretty(expected))
        try adapter.revert()
        XCTAssertEqual(try Compiler.pretty(read(url)), try Compiler.pretty(JSONSerialization.jsonObject(with: original)))
    }
    func testInvalidAdvancedJSONCannotChangeConfiguration() throws {
        let (adapter, url) = try fixture()
        let original = try Data(contentsOf: url)
        for json in ["{", "[]", "{}", "[1]", "[{}]", #"[{"type":"basic"}]"#,
                     #"[{"type":"basic","from":{"key_code":"a"},"to":{}}]"#] {
            var w = workspace(.advanced); w.bindings[0].advancedJSON = json
            XCTAssertThrowsError(try adapter.begin(w), json)
            XCTAssertEqual(try Data(contentsOf: url), original)
            XCTAssertFalse(adapter.hasTrial)
        }
    }
    func testAdvancedOverlapIsConservativeAndDisabledDraftIgnored() throws {
        let (adapter, _) = try fixture()
        var w = workspace(.advanced)
        XCTAssertEqual(try adapter.inspect(w).possibleConflicts, ["Existing"])
        w.bindings[0].advancedJSON = "incomplete draft"
        w.bindings[0].enabled = false
        XCTAssertEqual((try Compiler.rule(w)["manipulators"] as! [[String: Any]]).count, 0)
        XCTAssertEqual(try adapter.inspect(w).possibleConflicts, [])
    }

}
