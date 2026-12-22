import AppKit
import UniformTypeIdentifiers

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private let updates = UpdateController()
    private lazy var viewer = ViewerWindowController(updates: updates)

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.mainMenu = makeMainMenu()
        // Applied only while ImagePir is the active app.
        NSApp.presentationOptions = [.hideDock, .hideMenuBar]
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let url = Self.fileArguments().first {
            viewer.open(url)
        }
        updates.checkAutomaticallyIfDue()
        // Finder "Open With" delivers its files via application(_:open:) around launch;
        // if nothing arrived, ask for a file.
        DispatchQueue.main.async { [self] in
            if !viewer.hasContent { showOpenPanel(quitOnCancel: true) }
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if let url = urls.first { viewer.open(url) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    /// Paths passed on the command line (`ImagePir photo.jpg`), ignoring system flags like -NS…/-psn_.
    private static func fileArguments() -> [URL] {
        var urls: [URL] = []
        var skipNext = false
        for argument in CommandLine.arguments.dropFirst() {
            if skipNext { skipNext = false; continue }
            if argument.hasPrefix("-psn_") { continue }
            if argument.hasPrefix("-") { skipNext = true; continue } // -Key Value pairs
            let url = URL(fileURLWithPath: (argument as NSString).expandingTildeInPath)
            if FileManager.default.fileExists(atPath: url.path) { urls.append(url) }
        }
        return urls
    }

    // MARK: Open panel

    @objc func openDocument(_ sender: Any?) {
        showOpenPanel(quitOnCancel: false)
    }

    private func showOpenPanel(quitOnCancel: Bool) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.image, .folder]
        panel.message = loc("Choose a photo or a folder")
        NSApp.activate()
        if panel.runModal() == .OK, let url = panel.url {
            viewer.open(url)
        } else if quitOnCancel, !viewer.hasContent {
            NSApp.terminate(nil)
        }
    }

    // MARK: Printing

    @objc func printDocument(_ sender: Any?) {
        viewer.printCurrent()
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        menuItem.action == #selector(printDocument(_:)) ? viewer.canPrint : true
    }

    // MARK: Menu (hidden in full screen, but provides the keyboard shortcuts)

    private func makeMainMenu() -> NSMenu {
        let main = NSMenu()

        let appMenu = NSMenu()
        appMenu.addItem(withTitle: loc("About ImagePir"),
                        action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: loc("Hide ImagePir"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: loc("Quit ImagePir"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        main.addItem(submenu: appMenu, title: "ImagePir")

        let fileMenu = NSMenu(title: loc("File"))
        fileMenu.addItem(withTitle: loc("Open…"), action: #selector(openDocument(_:)), keyEquivalent: "o")
        fileMenu.addItem(withTitle: loc("Close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        fileMenu.addItem(.separator())
        fileMenu.addItem(withTitle: loc("Print…"), action: #selector(printDocument(_:)), keyEquivalent: "p")
        main.addItem(submenu: fileMenu, title: loc("File"))

        return main
    }
}

private extension NSMenu {
    func addItem(submenu: NSMenu, title: String) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        submenu.title = title
        item.submenu = submenu
        addItem(item)
    }
}
