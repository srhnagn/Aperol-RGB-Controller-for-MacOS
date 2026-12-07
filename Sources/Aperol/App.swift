// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Aperol

import AppKit
import SwiftUI

@main
struct AperolApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
                .frame(minWidth: 660, idealWidth: 820, maxWidth: .infinity, minHeight: 580, idealHeight: 760, maxHeight: .infinity)
                .preferredColorScheme(.dark)
        }
        .defaultSize(width: 820, height: 760)
        .windowResizability(.contentMinSize)
        .windowStyle(.hiddenTitleBar)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        if let window = NSApplication.shared.windows.first {
            window.title = "Aperol RGB Controller"
            window.titlebarAppearsTransparent = true
            window.isMovableByWindowBackground = true
            window.backgroundColor = NSColor(calibratedWhite: 0.08, alpha: 1.0)
            window.styleMask.insert(.resizable)
            window.minSize = NSSize(width: 660, height: 580)
            window.center()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
