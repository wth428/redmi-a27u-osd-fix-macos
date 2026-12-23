import AppKit

@main struct UITest {
    static func main() throws {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        for zh in [true, false] {
            Language.chinese = zh
            try exercise(zh ? "zh" : "en")
        }
        print("PASS: English and Chinese UI, safe defaults, cancellation, opt-in, reset and lock.")
    }
    static func exercise(_ prefix: String) throws {
        let base = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
            .appendingPathComponent("build/ui-" + UUID().uuidString, isDirectory: true)
        let svc = Recovery(
            storage: History(file: base.appendingPathComponent("before.json")), pause: { _ in })
        mock_setup()
        mock_sim(SIM_RECOVERED)
        let ui = MenuUI(svc)
        let w = NSWindow(
            contentRect: ui.body.frame, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.contentView = ui.body
        ui.window = w
        w.delegate = ui
        ui.setup()
        precondition(!ui.primary.isEnabled && !ui.review.isEnabled)
        func drain() {
            let limit = Date(timeIntervalSinceNow: 3)
            while ui.busy && Date() < limit {
                _ = RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.005))
            }
            precondition(!ui.busy && !ui.changing)
        }
        func capture(_ name: String, _ dark: Bool = false) throws {
            w.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            ui.render()
            ui.body.layoutSubtreeIfNeeded()
            ui.body.displayIfNeeded()
            for item in ui.body.subviews.compactMap({ $0 as? NSTextField }) {
                if item.usesSingleLineMode {
                    let ew = item.cell!.cellSize.width
                    if ew > item.frame.width + 1 {
                        print("WIDTH", name, item.stringValue, ew, item.frame.width)
                    }
                } else {
                    let eh = item.cell!.cellSize(
                        forBounds: NSRect(x: 0, y: 0, width: item.frame.width, height: 300)
                    ).height
                    if eh > item.frame.height + 1 {
                        print("HEIGHT", name, item.stringValue, eh, item.frame.height)
                    }
                }
            }
            let rect = ui.body.bounds
            let rep = ui.body.bitmapImageRepForCachingDisplay(in: rect)!
            ui.body.cacheDisplay(in: rect, to: rep)
            try rep.representation(using: .png, properties: [:])!.write(
                to: URL(fileURLWithPath: "build/" + prefix + "-" + name + ".png"))
        }
        func respond(_ r: NSApplication.ModalResponse, ack: Bool = false) {
            let state = ui.result
            let sheet = ui.sheet(state)!
            let b = sheet.buttons
            precondition(b[0].title == tr("取消", "Cancel") && b[0].keyEquivalent == "\r")
            precondition(sheet.window.defaultButtonCell === b[0].cell)
            precondition(b[1].hasDestructiveAction && !b[1].isEnabled && b[1].keyEquivalent.isEmpty)
            ui.awaitingConfirmation = true
            ui.confirmation = sheet
            ui.render()
            precondition(!ui.primary.isEnabled)
            let consent = sheet.accessoryView as! NSButton
            precondition(consent.state == .off)
            if ack {
                consent.performClick(nil)
                precondition(b[1].isEnabled)
                consent.performClick(nil)
                precondition(!b[1].isEnabled)
                consent.performClick(nil)
            }
            ui.accept(r, state)
        }
        ui.check()
        precondition(!ui.primary.isEnabled && !ui.changing)
        drain()
        try capture("ready")
        try capture("dark", true)
        precondition(ui.primary.isEnabled && ui.reload.isEnabled && mock_resets() == 0)
        precondition(
            ui.primary.action == #selector(MenuUI.action) && ui.reload.action == #selector(MenuUI.check))
        precondition(ui.primary.keyEquivalent.isEmpty)
        respond(.alertFirstButtonReturn, ack: true)
        respond(.alertSecondButtonReturn)
        precondition(!ui.busy && mock_resets() == 0 && !svc.storage.present)
        for error in [SIM_ABSENT, SIM_MULTIPLE, SIM_INPUT, SIM_HDMI, SIM_FIRMWARE, SIM_NULL, SIM_LOCKED] {
            mock_sim(error)
            ui.check()
            drain()
            try capture("blocked-\(error.rawValue)")
            precondition(!ui.primary.isEnabled && ui.sheet(ui.result) == nil)
        }
        mock_sim(SIM_RECOVERED)
        ui.check()
        drain()
        respond(.alertSecondButtonReturn, ack: true)
        precondition(ui.busy && ui.changing && !ui.windowShouldClose(w))
        precondition(ui.applicationShouldTerminate(NSApp) == .terminateCancel)
        ui.check()
        drain()
        precondition(!ui.primary.isEnabled && !ui.result.canReset && mock_resets() == 1)
        try capture("done", true)
        precondition(ui.sheet(ui.result) == nil)
        ui.check()
        drain()
        precondition(!ui.primary.isEnabled && mock_resets() == 1 && svc.storage.present)
        try capture("relaunch")
    }
}
