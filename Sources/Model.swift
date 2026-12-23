import Foundation

enum Language {
    #if OFFLINE_TESTS
        static var chinese = true
    #else
        static let chinese = Locale.preferredLanguages.first?.hasPrefix("zh") == true
    #endif
}

func tr(_ zh: String, _ en: String) -> String { Language.chinese ? zh : en }

struct Panel: Codable, Equatable {
    let input, menu, light, volume, contrast, preset, red, green, blue, language, mode: Int
    init(_ r: RKState) {
        (input, menu, light, volume) = (Int(r.input), Int(r.menu), Int(r.brightness), Int(r.volume))
        (contrast, preset, red, green, blue) = (
            Int(r.contrast), Int(r.preset), Int(r.red), Int(r.green), Int(r.blue)
        )
        (language, mode) = (Int(r.language), Int(r.mode))
    }
    var valid: Bool {
        input == 16 && [1, 2].contains(menu)
            && [light, volume, contrast, red, green, blue].allSatisfy { (0...100).contains($0) }
            && [preset, language, mode].allSatisfy { (0...65535).contains($0) }
    }
    var eligible: Bool { valid && menu == 2 }
    var menuText: String { menu == 2 ? tr("已启用", "Enabled") : tr("已关闭", "Disabled") }
    var summary: String {
        tr(
            "亮度 \(light)　音量 \(volume)　对比度 \(contrast)\n色温预设 \(preset)　RGB 增益 \(red) / \(green) / \(blue)\n输入 Type-C　语言 \(language)　显示模式 \(mode)　菜单\(menuText)",
            "Brightness \(light) · Volume \(volume) · Contrast \(contrast)\nPreset \(preset) · RGB gain \(red) / \(green) / \(blue)\nType-C · Language \(language) · Mode \(mode) · OSD \(menuText)"
        )
    }
    func changes(from old: Panel) -> [String] {
        var result = [String]()
        let fields: [(String, KeyPath<Panel, Int>)] = [
            (tr("亮度", "Brightness"), \.light), (tr("音量", "Volume"), \.volume),
            (tr("对比度", "Contrast"), \.contrast), (tr("色温预设", "Preset"), \.preset),
            (tr("红色", "Red"), \.red), (tr("绿色", "Green"), \.green), (tr("蓝色", "Blue"), \.blue),
            (tr("输入", "Input"), \.input), (tr("语言", "Language"), \.language),
            (tr("显示模式", "Mode"), \.mode), (tr("菜单开关", "OSD"), \.menu),
        ]
        for (name, path) in fields {
            let a = old[keyPath: path]
            let b = self[keyPath: path]
            if a != b { result.append("\(name) \(a) → \(b)") }
        }
        return result
    }
}

struct Issue: Error, CustomStringConvertible {
    let description: String
    init(_ text: String) { description = text }
    init(code: Int32) {
        switch code {
        case -1:
            description = tr(
                "未找到外接屏。请用一根支持视频的 USB-C 线直连显示器，确认已显示 Mac 桌面。",
                "No external display found. Connect the monitor directly with a video-capable USB-C cable and show the Mac desktop."
            )
        case -2:
            description = tr(
                "检测到多条外接连接。请只保留一台外接屏和一条直连线。",
                "Multiple external connections detected. Keep only the A27U connected over a single USB-C cable."
            )
        case -3:
            description = tr(
                "仅支持在 Type-C 输入下显示 Mac 桌面的 A27U。请勿使用 HDMI 或扩展坞。",
                "Use the A27U’s Type-C input with the Mac desktop visible. HDMI and docks are unsupported.")
        case -4:
            description = tr(
                "控制器、固件或能力表与已验证的配置不一致。本版本无法复位这台屏。",
                "Controller, firmware or capabilities differ from the tested profile. This version cannot reset this display."
            )
        case -5:
            description = tr(
                "无法取得完整读数。请退出其他调屏软件，等画面稳定后再检查。",
                "Could not read all settings. Quit other display utilities, wait for a stable picture and check again."
            )
        case -6:
            description = tr(
                "连接或设置已改变。已停止操作，请重新检查。", "The connection or settings changed. Operation stopped. Check again."
            )
        case -7:
            description = tr(
                "无法确认复位结果。请直接检查屏幕菜单，工具不会重试。",
                "The result is unknown. Check the physical joystick. The app will not retry.")
        case -8: description = tr("当前条件不允许复位。请查看检查记录。", "Reset is unavailable. Review the readings.")
        case -9: description = tr("准备查询失败，没有发送复位命令。", "The preparatory query failed. No reset was sent.")
        case -10:
            description = tr(
                "型号或接口不匹配。仅支持 REDMI A27U 2025 Type-C 版的指定配置。",
                "Model or interface mismatch. Only the tested REDMI A27U 2025 Type-C profile is supported.")
        default: description = tr("通信异常，已停止操作。", "Communication failed. Operation stopped.")
        }
    }
}

// The session retains the live connection for the comparison at confirmation.
// Neither the raw EDID nor a per-device identifier is Codable.
final class Session {
    private let link: OpaquePointer
    init() throws {
        var error: Int32 = 0
        guard let ref = rk_open(&error) else { throw Issue(code: error) }
        link = ref
    }
    deinit { rk_close(link) }
    func matches(_ other: Session) -> Bool { rk_same_target(link, other.link) != 0 }
    func snapshot() throws -> Panel {
        var s = RKState()
        let e = rk_snapshot(link, &s)
        guard e == 0 else { throw Issue(code: e) }
        let p = Panel(s)
        guard p.valid else { throw Issue(code: -5) }
        return p
    }
    fileprivate func sendReset() -> Int32 { rk_reset(link) }
}

struct ResultState {
    var session: Session?
    var panel: Panel?
    var record: Record?
    var last: Outcome?
    var note: String?
    var hasBlock = false
    var canReset: Bool {
        session != nil && panel?.eligible == true && note == nil && !hasBlock && record == nil && last == nil
    }
    var report: String {
        var parts = [tr("REDMI A27U　菜单恢复记录", "REDMI A27U · OSD recovery")]
        if let panel {
            parts += ["XMI 27A1 · V1.0.14 · 5605", tr("当前读数", "Current readings"), panel.summary]
        }
        if let r = record {
            parts.append(tr("复位前 · ", "Before · ") + r.date.formatted(date: .numeric, time: .shortened))
            parts.append(r.before.summary)
            if let last {
                if last.transport != 0 { parts.append(Issue(code: last.transport).description) }
                if let after = last.after {
                    let changed = after.changes(from: r.before)
                    parts.append(tr("复位请求后", "After the request"))
                    parts.append(after.summary)
                    parts.append(
                        changed.isEmpty
                            ? tr("读数相同，无法证明复位已生效。", "Unchanged readings. Reset could not be verified.")
                            : changed.joined(separator: " · "))
                } else {
                    parts.append(tr("没有取得完整的复位后读数。", "Post-reset readings unavailable."))
                }
            } else {
                parts.append(
                    tr("有复位前记录，未核实最终结果。", "A previous attempt was recorded. Its outcome is unknown."))
            }
        }
        if let note { parts.append(note) }
        parts.append(tr("请在显示器上用摇杆验证菜单是否恢复。", "Check the menu using the physical joystick."))
        return parts.joined(separator: "\n")
    }
}

struct Recovery {
    let storage: History
    var pause: (Double) -> Void = { Thread.sleep(forTimeInterval: $0) }
    func read() -> ResultState {
        var s = ResultState()
        do {
            let d = try Session()
            s.panel = try d.snapshot()
            s.session = d
        } catch { s.note = "\(error)" }
        s.hasBlock = storage.present
        do {
            s.record = try storage.read()
            if s.record != nil { s.last = storage.outcome() }
        } catch {
            s.hasBlock = true
            s.note = "\(error)"
        }
        return s
    }

    // Only the explicit confirmation path in UI.swift calls this in the app.
    func confirmedReset(_ expected: ResultState) throws -> ResultState {
        guard expected.canReset, let prior = expected.session, let old = expected.panel, !storage.present
        else { throw Issue(code: -8) }
        let d = try Session()
        guard d.matches(prior) else { throw Issue(code: -6) }
        let fresh = try d.snapshot()
        guard fresh == old else { throw Issue(code: -6) }
        let r = try storage.reserve(fresh)
        let transport = d.sendReset()
        if [-6, -8, -9].contains(transport) {
            // These three statuses are returned strictly before the Set request.
            storage.cancelUnused(r)
            throw Issue(code: transport)
        }
        // Reads may be retried. An uncertain Set is final.
        var after: Panel?
        for interval in [3.5, 3.0, 4.0] {
            pause(interval)
            if let current = try? Session(), current.matches(d), let p = try? current.snapshot() {
                after = p
                break
            }
        }
        let result = Outcome(transport: transport, after: after, date: Date())
        var s = ResultState(panel: after, record: r, last: result, hasBlock: true)
        do { try storage.finish(result) } catch {
            s.note = tr(
                "已保存复位前的记录，未能另存复位后的读数。请直接用摇杆验证。",
                "Pre-reset readings saved. Could not save later readings. Check the joystick manually.")
        }
        return s
    }
}
