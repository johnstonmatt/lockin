import AppKit
import SwiftUI

enum MainWindow {
    static let id = "main"
}

extension OpenWindowAction {
    /// Opens (or focuses) the main window and brings Lock In forward, e.g. from the menu bar panel.
    @MainActor func main() {
        self(id: MainWindow.id)
        NSApp.activate(ignoringOtherApps: true)
    }
}

extension NSApplication {
    /// Brings Lock In forward with its main window, e.g. for a review or a pause prompt.
    func showMainWindow() {
        activate(ignoringOtherApps: true)
        windows.first { $0.identifier?.rawValue == MainWindow.id }?.makeKeyAndOrderFront(nil)
    }
}
