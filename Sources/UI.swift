import AppKit

final class Surface: NSView {
    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        dirtyRect.fill()
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let card = NSBezierPath(
            roundedRect: NSRect(x: 24, y: 84, width: 516, height: 105), xRadius: 15, yRadius: 15)
        let color =
            dark
            ? NSColor(srgbRed: 0.12, green: 0.21, blue: 0.215, alpha: 1)
            : NSColor(srgbRed: 0.89, green: 0.945, blue: 0.936, alpha: 1)
        color.setFill()
        card.fill()
        NSColor.labelColor.withAlphaComponent(0.105).setFill()
        for x in [148, 265, 397] { NSRect(x: x, y: 107, width: 1, height: 59).fill() }
        NSRect(x: 24, y: 313, width: 516, height: 1).fill()
        NSRect(x: 24, y: 424, width: 516, height: 1).fill()
    }
}

final class MenuUI: NSObject, NSWindowDelegate, NSApplicationDelegate {
    let recovery: Recovery
    let body = Surface(frame: NSRect(x: 0, y: 0, width: 564, height: 501))
    var window: NSWindow!
    let link = NSTextField(labelWithString: "")
    let chip = NSTextField(labelWithString: "")
    let readings = (0..<4).map { _ in NSTextField(labelWithString: "") }
    let headline = NSTextField(labelWithString: "")
    let explanation = NSTextField(labelWithString: "")
    let nextStep = NSTextField(labelWithString: "")
    let caution = NSTextField(labelWithString: "")
    let statusImage = NSImageView()
    let loader = NSProgressIndicator()
    let reload = NSButton(), review = NSButton(), primary = NSButton()
    let worker = DispatchQueue(label: "A27U.OSD.Recovery.io", qos: .userInitiated)
    var result = ResultState()
    var busy = false
    var changing = false
    var confirmation: NSAlert?
    var doing = ""
    var awaitingConfirmation = false
    init(_ service: Recovery) {
        recovery = service
        super.init()
    }

    func applicationDidFinishLaunching(_ a: Notification) {
        let main = NSMenu()
        let owner = NSMenuItem()
        let app = NSMenu()
        app.addItem(
            withTitle: tr("退出 A27U 菜单恢复", "Quit A27U OSD Recovery"),
            action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        owner.submenu = app
        main.addItem(owner)
        let win = NSMenuItem(title: tr("窗口", "Window"), action: nil, keyEquivalent: "")
        let sub = NSMenu(title: tr("窗口", "Window"))
        sub.addItem(
            withTitle: tr("关闭", "Close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        sub.addItem(withTitle: tr("重新检查", "Check Again"), action: #selector(check), keyEquivalent: "r")
            .target = self
        win.submenu = sub
        main.addItem(win)
        NSApp.mainMenu = main
        window = NSWindow(
            contentRect: body.frame, styleMask: [.titled, .closable, .miniaturizable], backing: .buffered,
            defer: false)
        window.title = tr("A27U 菜单恢复", "A27U OSD Recovery")
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentView = body
        setup()
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        check()
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        changing ? .terminateCancel : .terminateNow
    }
    func windowShouldClose(_ sender: NSWindow) -> Bool { !changing && !awaitingConfirmation }

    func label(
        _ s: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ size: CGFloat,
        _ v: NSTextField = NSTextField(labelWithString: ""), weight: NSFont.Weight = .regular,
        color: NSColor = .labelColor, wrapped: Bool = false, align: NSTextAlignment = .left
    ) {
        v.stringValue = s
        v.font = NSFont.systemFont(ofSize: size, weight: weight)
        v.frame = NSRect(x: x, y: y, width: w, height: h)
        v.textColor = color
        v.alignment = align
        v.isSelectable = false
        v.usesSingleLineMode = !wrapped
        v.lineBreakMode = wrapped ? .byWordWrapping : .byTruncatingTail
        v.cell?.wraps = wrapped
        v.cell?.isScrollable = false
        body.addSubview(v)
    }
    func icon(_ name: String, _ v: NSImageView, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ color: NSColor)
    {
        v.frame = NSRect(x: x, y: y, width: size, height: size)
        v.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(
            .init(pointSize: size - 3, weight: .medium))
        v.contentTintColor = color
        v.imageScaling = .scaleProportionallyUpOrDown
        if v.superview == nil { body.addSubview(v) }
    }
    func button(
        _ v: NSButton, _ title: String, _ action: Selector, _ x: CGFloat, _ w: CGFloat, major: Bool = false
    ) {
        v.setButtonType(.momentaryPushIn)
        v.title = title
        v.target = self
        v.action = action
        v.bezelStyle = .rounded
        v.controlSize = major ? .large : .regular
        v.font = NSFont.systemFont(ofSize: major ? 14 : 13, weight: major ? .medium : .regular)
        v.frame = NSRect(x: x, y: major ? 441 : 446, width: w, height: major ? 42 : 32)
        v.keyEquivalent = ""
        body.addSubview(v)
    }
    func setup() {
        icon("display", NSImageView(), 25, 20, 42, .systemTeal)
        label("REDMI A27U", 79, 15, 245, 31, 23, weight: .bold)
        label(tr("等待设备核验", "Waiting for display"), 80, 48, 310, 21, 13, chip, color: .secondaryLabelColor)
        label(tr("连接检查", "Connecting"), 349, 31, 190, 26, 14, link, weight: .medium, align: .right)
        let columns: [(String, CGFloat, CGFloat)] = [
            (tr("亮度", "Brightness"), 26, 121), (tr("音量", "Volume"), 149, 115),
            (tr("对比度", "Contrast"), 267, 129), (tr("菜单开关", "OSD setting"), 398, 140),
        ]
        for (i, item) in columns.enumerated() {
            let (name, x, w) = item
            label(name, x, 103, w, 21, 13, weight: .medium, color: .secondaryLabelColor, align: .center)
            label(
                "—", x, i == 3 ? 135 : 128, w, 41, i == 3 ? 20 : 29, readings[i], weight: .semibold,
                align: .center)
            readings[i].setAccessibilityLabel(name)
        }
        icon("info.circle", statusImage, 26, 214, 24, .systemTeal)
        loader.frame = NSRect(x: 28, y: 216, width: 20, height: 20)
        loader.style = .spinning
        loader.controlSize = .regular
        loader.isDisplayedWhenStopped = false
        loader.isIndeterminate = true
        body.addSubview(loader)
        label("", 59, 211, 481, 27, 17, headline, weight: .semibold)
        label("", 59, 245, 478, 62, 14, explanation, wrapped: true)
        label("", 25, 332, 514, 25, 15, nextStep, weight: .semibold)
        label("", 25, 363, 512, 55, 13, caution, color: .secondaryLabelColor, wrapped: true)
        button(review, tr("查看记录", "View readings"), #selector(showDetails), 22, 137)
        button(reload, tr("重新检查", "Check again"), #selector(check), 232, 131)
        button(primary, tr("恢复出厂设置…", "Factory reset…"), #selector(action), 368, 177, major: true)
        reload.toolTip = tr("只读取当前设置 (⌘R)", "Read settings only (⌘R)")
        primary.toolTip = tr("先查看确认页和风险说明", "Review the warnings before confirming")
        render()
    }

    func render() {
        let s = result
        let p = s.panel
        chip.stringValue = p == nil ? "XMI 27A1   ·   2025 Type-C" : "XMI 27A1   ·   V1.0.14"
        link.stringValue =
            p == nil
            ? (busy ? tr("正在读取", "Reading…") : tr("连接未确认", "Not verified"))
            : tr("Type-C  ·  已核对", "Type-C  ·  Verified")
        link.textColor = p == nil ? .secondaryLabelColor : .labelColor
        let values =
            p.map { ["\($0.light)", "\($0.volume)", "\($0.contrast)", $0.menuText] }
            ?? Array(repeating: "—", count: 4)
        for (v, str) in zip(readings, values) {
            v.stringValue = str
            v.textColor = busy ? .secondaryLabelColor : .labelColor
        }
        let enabled = !busy && !awaitingConfirmation
        reload.isEnabled = enabled
        review.isEnabled = enabled && (s.record != nil || p != nil || s.note != nil)
        primary.isEnabled = enabled && s.canReset
        statusImage.isHidden = busy
        if busy { loader.startAnimation(nil) } else { loader.stopAnimation(nil) }
        window?.standardWindowButton(.closeButton)?.isEnabled = !changing
        var title = tr("先检查屏幕连接", "Check the connection")
        var message = tr(
            "用一根 USB-C 线直连，等 Mac 桌面稳定后再检查。",
            "Connect directly over USB-C and wait for the Mac desktop to appear.")
        var secondary = tr("打开工具只会读取数据", "Opening the app is read-only")
        var detail = tr(
            "仅支持指定的 A27U 2025 Type-C 版和 V1.0.14 固件。请退出其他调屏软件，只接这一台外接屏。",
            "Only the tested A27U 2025 Type-C profile with firmware V1.0.14 is supported. Quit other display apps and connect just this monitor."
        )
        var symbol = "info.circle"
        var tint = NSColor.systemTeal
        if busy {
            title = doing
            message =
                changing
                ? tr(
                    "请保持通电和连接，不要调节设置或切换输入。屏幕可能短暂变黑。",
                    "Keep the display connected and powered. Avoid changing settings or inputs. The screen may go black briefly."
                )
                : tr(
                    "正在核对连接、固件和显示器设置。请暂时不要调节亮度或音量。",
                    "Checking the connection, firmware and settings. Avoid changing brightness or volume.")
            secondary =
                changing
                ? tr("等检查结束后再拨动摇杆", "Wait for the check to finish")
                : tr("本次检查不会修改设置", "This check does not change settings")
            detail =
                changing
                ? tr(
                    "如果显示器没有回应，工具只会重新读取，不会重复发送复位指令。",
                    "If the display stops responding, the app will retry reads only. It will never repeat the reset."
                )
                : tr(
                    "所有检查都在本机进行。工具不会上传读数或设备信息。",
                    "All checks run locally. No readings or display identifiers are uploaded.")
        } else if let note = s.note {
            title = tr("检查未完成", "Check incomplete")
            message = note
            symbol = "exclamationmark.triangle"
            tint = .systemOrange
        } else if let record = s.record {
            let diff = s.last?.after?.changes(from: record.before)
            if s.last?.transport != 0 || diff == nil {
                title = tr("复位结果尚未确认", "Reset result unknown")
                message = tr(
                    "等画面稳定后，用摇杆检查屏幕菜单。「重新检查」只读数据，不会重复复位。",
                    "Wait for a stable picture and test the joystick. Check again only reads data and will not repeat the reset."
                )
            } else if let diff, !diff.isEmpty {
                title = tr("复位后有 \(diff.count) 项读数变化", "Settings changed after the request")
                message = tr(
                    "请向右轻拨摇杆，确认菜单能否打开。可在「查看记录」中对照之前的亮度和音量，按需手动调回。",
                    "Nudge the joystick right to test the menu. Use View readings to compare previous settings and adjust them manually."
                )
            } else {
                title = tr("复位前后的读数相同", "Readings unchanged")
                message = tr(
                    "读数相同，无法确认复位是否生效。请在屏幕上验证摇杆能否打开菜单。",
                    "The readings do not confirm a reset. Use the physical joystick to check the menu.")
            }
        } else if let p {
            if !p.eligible {
                title = tr("菜单开关与已知案例不符", "OSD setting differs from the tested case")
                message = tr(
                    "此版本只处理菜单开关已启用、摇杆却无法打开菜单的情况。已禁用复位。",
                    "This app only handles an unresponsive joystick when the display reports its menu is enabled. Reset is unavailable."
                )
            } else {
                title = tr("先向右轻拨一下摇杆", "First, nudge the joystick to the right")
                message = tr(
                    "如果屏幕菜单能打开，直接退出即可。上方的「已启用」只是显示器报告的开关状态，不能证明实体摇杆可用。",
                    "If the menu opens, quit the app. “Enabled” is the display’s reported menu setting. It cannot confirm that the joystick works."
                )
                secondary = tr(
                    "摇杆仍失灵时，可尝试一次恢复出厂设置", "If the menu still fails, one factory reset is available")
                detail = tr(
                    "请暂停音频并记下重要设置。复位可能改变音量、亮度、色彩和输入偏好。工具只保存部分读数，无法自动还原。",
                    "Pause audio and note important settings. A reset may change sound, brightness, color and inputs. Saved readings are partial. There is no undo."
                )
            }
        }
        if !busy && s.hasBlock {
            secondary = tr("本机已有记录，禁止再次复位", "A local record blocks further resets")
            detail = tr(
                "可查看本机保存的读数。若摇杆仍失灵，请停止尝试，保留记录。不要删除记录来重复复位。",
                "Review the local readings. If the joystick still fails, stop here and keep the record. Do not delete it to force another attempt."
            )
        }
        icon(symbol, statusImage, 26, 214, 24, tint)
        headline.stringValue = title
        explanation.stringValue = message
        nextStep.stringValue = secondary
        caution.stringValue = detail
    }
    func run(_ title: String, writing: Bool = false, operation: @escaping (Recovery) throws -> ResultState) {
        guard !busy && !awaitingConfirmation else { return }
        doing = title
        busy = true
        changing = writing
        render()
        let svc = recovery
        worker.async {
            let res: ResultState
            do { res = try operation(svc) } catch {
                var failed = svc.read()
                failed.note = "\(error)"
                res = failed
            }
            DispatchQueue.main.async {
                self.result = res
                self.busy = false
                self.changing = false
                self.render()
            }
        }
    }
    @objc func check() { run(tr("正在读取显示器", "Reading the display")) { $0.read() } }
    @objc func showDetails() {
        guard !busy && !awaitingConfirmation else { return }
        let alert = NSAlert()
        alert.messageText = tr("当前检测与本机记录", "Readings and local history")
        alert.informativeText = result.report
        alert.addButton(withTitle: tr("完成", "Done"))
        alert.addButton(withTitle: tr("复制记录", "Copy"))
        if result.record != nil { alert.addButton(withTitle: tr("查看文件", "Show in Finder")) }
        alert.beginSheetModal(for: window) { response in
            if response == .alertSecondButtonReturn {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(self.result.report, forType: .string)
            } else if response == .alertThirdButtonReturn {
                NSWorkspace.shared.activateFileViewerSelecting([self.recovery.storage.file])
            }
        }
    }
    func sheet(_ s: ResultState) -> NSAlert? {
        guard let p = s.panel, s.canReset else { return nil }
        let a = NSAlert()
        a.alertStyle = .warning
        a.messageText = tr("恢复这台 A27U 的出厂设置？", "Reset this A27U to factory defaults?")
        a.informativeText =
            tr(
                "请先暂停音频。复位可能导致屏幕变亮、音量突变、短暂黑屏，也可能清除色彩及输入偏好。\n\n工具会先在本机保存以下读数。它无法撤销复位，也不能保证摇杆恢复。\n\n",
                "Pause audio. The display may brighten, go black briefly or change volume. Color and input preferences may be lost.\n\nThese readings will be saved locally. The reset cannot be undone here and may not fix the joystick.\n\n"
            ) + p.summary
        let cancel = a.addButton(withTitle: tr("取消", "Cancel"))
        let confirm = a.addButton(withTitle: tr("保存读数并复位", "Save and reset"))
        confirm.keyEquivalent = ""
        confirm.hasDestructiveAction = true
        confirm.isEnabled = false
        let box = NSButton(
            checkboxWithTitle: tr("摇杆仍失灵，我接受设置丢失的风险", "Menu still fails. I accept losing settings."),
            target: self, action: #selector(acknowledge(_:)))
        box.state = .off
        box.sizeToFit()
        a.accessoryView = box
        cancel.keyEquivalent = "\r"
        a.window.defaultButtonCell = cancel.cell as? NSButtonCell
        return a
    }
    @objc func acknowledge(_ sender: NSButton) {
        guard awaitingConfirmation, let a = confirmation, a.accessoryView === sender else { return }
        a.buttons[1].isEnabled = sender.state == .on
    }
    @objc func action() {
        guard !busy && !awaitingConfirmation, let ask = sheet(result) else { return }
        let expected = result
        awaitingConfirmation = true
        confirmation = ask
        render()
        ask.beginSheetModal(for: window) { response in self.accept(response, expected) }
    }
    func accept(_ response: NSApplication.ModalResponse, _ expected: ResultState) {
        guard awaitingConfirmation, let a = confirmation else { return }
        let accepted = (a.accessoryView as? NSButton)?.state == .on && a.buttons[1].isEnabled
        awaitingConfirmation = false
        confirmation = nil
        render()
        guard !busy, accepted, response == .alertSecondButtonReturn, expected.canReset, result.canReset,
            expected.panel == result.panel, expected.session === result.session
        else { return }
        run(tr("正在保存读数并尝试复位", "Saving readings and requesting reset"), writing: true) {
            try $0.confirmedReset(expected)
        }
    }
}
