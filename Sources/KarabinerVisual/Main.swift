import SwiftUI
import AppKit
import BindingCore

@main
struct Entry {
    static func main() {
        let args = CommandLine.arguments
        if args.count == 4 && args[1] == "--watchdog" {
            let adapter = KarabinerAdapter(configURL: URL(fileURLWithPath: args[2]), storageURL: URL(fileURLWithPath: args[3]))
            while adapter.hasTrial {
                do {
                    if try adapter.remaining() <= 0 { try adapter.revert(onlyIfExpired: true); return }
                } catch {
                    // Keep the durable journal for recovery on the next launch.
                    fputs("Trial recovery: \(error.localizedDescription)\n", stderr); return
                }
                Thread.sleep(forTimeInterval: 0.5)
            }
            return
        }
        WorkbenchApp.main()
    }
}
@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var store: AppStore?
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if let store, store.trial && !store.revert() { return .terminateCancel }
        return .terminateNow
    }
}
struct WorkbenchApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var store = AppStore()
    var body: some Scene {
        Window("Karabiner Visual", id: "workbench") {
            WorkbenchView().environmentObject(store)
                .onAppear { delegate.store = store; NSApplication.shared.activate(ignoringOtherApps: true) }
        }
        .defaultSize(width: 1080, height: 820)
        .commands {
            CommandGroup(replacing: .newItem) { Button("New Binding") { store.add() }.keyboardShortcut("n").disabled(store.trial) }
            CommandGroup(after: .appInfo) {
                Button("Open Karabiner-Elements") { NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications/Karabiner-Elements.app")) }
                Button("Show Saved Drafts") { NSWorkspace.shared.open(store.storage) }
            }
        }
    }
}
