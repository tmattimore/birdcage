import AppKit
import BirdcageCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var controller: AppController!
    private var popoverVM: PopoverViewModel!
    private var gauntletWindow: NSWindow?
    private var gauntletVM: GauntletViewModel?
    private var globalClickMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupMainMenu()

        controller = AppController()
        popoverVM = PopoverViewModel()
        controller.onStatusAppearanceChanged = { [weak self] in
            self?.updateStatusButton()
        }
        controller.onOpenGauntletRequested = { [weak self] in
            self?.openGauntletWindow()
        }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.action = #selector(togglePopover(_:))
            button.target = self
            button.imagePosition = .imageLeading
        }
        updateStatusButton()

        popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        let hostingController = NSHostingController(
            rootView: MenuBarPopoverView(controller: controller, vm: popoverVM)
        )
        hostingController.sizingOptions = [.preferredContentSize]
        popover.contentViewController = hostingController

        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self, self.popover.isShown else { return }
            self.popover.performClose(nil)
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // Refuse normal Quit / Cmd+Q while X is caged so you cannot sneak out by quitting the app.
        if controller.isBlocked {
            NSSound.beep()
            controller.statusBanner = StatusBanner(
                kind: .warning,
                text: "Quit? Nice try, coward. Unblock properly through the Walk of Shame."
            )
            return .terminateCancel
        }
        return .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let monitor = globalClickMonitor {
            NSEvent.removeMonitor(monitor)
        }
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)
        NSApp.mainMenu = mainMenu
    }

    private func updateStatusButton() {
        guard let button = statusItem?.button else { return }
        button.image = MenuBarIcon.image(isBlocked: controller.isBlocked)
        if !controller.isBlocked, let remaining = controller.relockRemainingSeconds, remaining > 0 {
            button.title = " " + DurationFormatter.countdown(remaining)
            button.toolTip = "Birdcage — temporary pass (\(DurationFormatter.countdown(remaining)) left)"
        } else {
            button.title = ""
            button.toolTip = controller.isBlocked
                ? "Birdcage — X / Twitter is CAGED"
                : "Birdcage — X / Twitter is unblocked"
        }
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            controller.refreshStatusFromDisk()
            updateStatusButton()
            if let hosting = popover.contentViewController {
                hosting.view.layoutSubtreeIfNeeded()
                let fitting = hosting.view.fittingSize
                if fitting.width > 0 && fitting.height > 0 {
                    popover.contentSize = fitting
                }
            }
            let edge: NSRectEdge = button.isFlipped ? .maxY : .minY
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: edge)
            popover.contentViewController?.view.window?.makeKey()
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func openGauntletWindow() {
        popover.performClose(nil)

        if let existing = gauntletWindow {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        controller.recordGauntletStarted()

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 620, height: 620),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Birdcage — Walk of Shame"
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.center()
        window.delegate = self

        let vm = GauntletViewModel()
        gauntletVM = vm
        let view = UnblockGauntletView(controller: controller, vm: vm) { [weak self] in
            self?.closeGauntletWindow()
        }
        window.contentViewController = NSHostingController(rootView: view)

        gauntletWindow = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func closeGauntletWindow() {
        gauntletWindow?.close()
        gauntletWindow = nil
        gauntletVM = nil
    }

    func windowWillClose(_ notification: Notification) {
        if let closed = notification.object as? NSWindow, closed == gauntletWindow {
            gauntletWindow = nil
            gauntletVM = nil
        }
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
