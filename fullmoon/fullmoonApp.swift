//
//  fullmoonApp.swift
//  fullmoon
//
//  Created by Jordan Singer on 10/4/24.
//

import SwiftUI
import SwiftData

@main
struct fullmoonApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    #endif
    @State private var appManager = AppManager()
    @State private var lock = NoctisLockController()
    @State private var cloud = NoctisCloudSync()
    
    @State private var diagnostics = NoctisFirebase.configure()
    private let reports = FirestoreFeedbackRepository()

    var body: some Scene {
        WindowGroup {
            Group {
                #if DEBUG
                if activityPreviewScenario == .feedback {
                    NoctisFeedbackPreview()
                } else if let scenario = activityPreviewScenario {
                    NoctisActivityPreviewScreen(scenario: scenario, animate: false)
                } else {
                    persistentContent
                }
                #else
                persistentContent
                #endif
            }
                .environment(\.feedbackRepository, reports)
                .environment(\.noctisDiagnostics, diagnostics)
                .environment(lock)
                .environment(cloud)
                .environment(appManager)
                #if os(macOS) || os(visionOS)
                .frame(minWidth: 640, maxWidth: .infinity, minHeight: 420, maxHeight: .infinity)
                #if os(macOS)
                .onAppear {
                    NSWindow.allowsAutomaticWindowTabbing = false
                }
                #endif
                #endif
        }
        #if os(visionOS)
        .windowResizability(.contentSize)
        #endif
        #if os(macOS)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("app.command.show_main_window") {
                    if let mainWindow = NSApp.windows.first {
                        mainWindow.makeKeyAndOrderFront(nil)
                    }
                }
            }
        }
        #endif
    }

    @ViewBuilder
    private var persistentContent: some View {
        switch NoctisPersistence.store {
        case .success(let container):
            ContentView()
                .noctisAppLock()
                .modelContainer(container)
        case .failure:
            ContentUnavailableView("storage.unavailable", systemImage: "externaldrive.badge.exclamationmark",
                                   description: Text("storage.recovery"))
        }
    }

    #if DEBUG
    private var activityPreviewScenario: NoctisActivityPreviewScenario? {
        let environment = ProcessInfo.processInfo.environment
        guard environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1" || environment["NOCTIS_FEEDBACK_UI_TEST"] == "1",
              let value = environment["NOCTIS_ACTIVITY_PREVIEW"] else { return nil }
        return NoctisActivityPreviewScenario(rawValue: value)
    }
    #endif
}

#if os(macOS)
class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var closedWindowsStack = [NSWindow]()
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        let mainWindow = NSApp.windows.first
        mainWindow?.delegate = self
    }
    
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // if there’s a recently closed window, bring that back
        if let lastClosed = closedWindowsStack.popLast() {
            lastClosed.makeKeyAndOrderFront(self)
        } else {
            // otherwise, un-minimize any minimized windows
            for window in sender.windows where window.isMiniaturized {
                window.deminiaturize(nil)
            }
        }
        return false
    }
    
    func windowWillClose(_ notification: Notification) {
        if let window = notification.object as? NSWindow {
            closedWindowsStack.append(window)
        }
    }
}
#endif
