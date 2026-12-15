// Copyright (c) 2026 LanDen Labs - Dennis Lang

import SwiftUI

// Updated by set-version.bash
let appVersion = "6.12.10"
let appBuildDate = "14-Dec-2026"

@main
struct MacNetToolApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = NetworkModel()

    var body: some Scene {
        WindowGroup("Mac Net Tool") {
            ContentView()
                .environmentObject(model)
                .environmentObject(model.location)
                .frame(minWidth: 960, minHeight: 620)
                .onAppear { model.start() }
        }
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About Mac Net Tool") {
                    NSApp.orderFrontStandardAboutPanel(options: [
                        .applicationVersion: "\(appVersion) (\(appBuildDate))",
                    ])
                }
            }
            CommandMenu("Network") {
                Button("Refresh") { model.refresh() }
                    .keyboardShortcut("r")
                Button("Scan for Networks") { model.scan() }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
