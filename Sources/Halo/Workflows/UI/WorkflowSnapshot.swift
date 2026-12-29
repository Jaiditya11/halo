import AppKit
import SwiftUI

/// `Halo --workflow-snapshots <dir>`: renders every tab with made-up data to PNGs, for design review.
@MainActor
enum WorkflowSnapshot {
    static var requestedDirectory: URL? {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--workflow-snapshots"), i + 1 < args.count else { return nil }
        return URL(fileURLWithPath: args[i + 1], isDirectory: true)
    }

    /// Returns false if any image couldn't be written.
    static func render(to directory: URL) -> Bool {
        var ok = (try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)) != nil
        let store = WorkflowStore.preview()
        for theme in [AppTheme.light, .dark] {
            let suffix = theme == .light ? "light" : "dark"
            for tab in WorkflowTab.allCases {
                let ui = WorkflowUIState()
                ui.isSnapshot = true
                ui.tab = tab
                let height: CGFloat = tab == .profile ? 2000 : 720
                ok = write(store, ui, theme, height: height, to: directory.appendingPathComponent("\(tab.rawValue)-\(suffix).png")) && ok
            }
            // The board with jobs picked and the side panel open, at the minimum window size.
            let ui = WorkflowUIState()
            ui.isSnapshot = true
            let new = store.jobs.filter { $0.status == .new }.map(\.id)
            ui.selected = Set(new.prefix(3))
            ui.detailID = store.jobs.first?.id
            ok = write(store, ui, theme, width: 820, height: 560, to: directory.appendingPathComponent("jobs-detail-\(suffix).png")) && ok
        }
        return ok
    }

    private static func write(_ store: WorkflowStore, _ ui: WorkflowUIState, _ theme: AppTheme,
                              width: CGFloat = 1080, height: CGFloat, to url: URL) -> Bool {
        let frame = NSRect(x: 0, y: 0, width: width, height: height)
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = theme.appearance
        let hosting = NSHostingView(rootView: WorkflowRootView(store: store, ui: ui, theme: theme))
        hosting.sizingOptions = []
        hosting.frame = frame
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.4)) // lazy stacks and .task
        guard let bitmap = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else { return false }
        hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
        guard let png = bitmap.representation(using: .png, properties: [:]) else { return false }
        return (try? png.write(to: url)) != nil
    }
}
