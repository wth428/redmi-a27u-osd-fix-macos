import Foundation

func mustFail(_ action: () throws -> Void) {
    do {
        try action()
        fatalError("Expected refusal")
    } catch {}
}

func sandbox() -> Recovery {
    let base = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
        .appendingPathComponent("build/test-data-" + UUID().uuidString, isDirectory: true)
    return Recovery(storage: History(file: base.appendingPathComponent("sample.json")), pause: { _ in })
}

@main struct TestModel {
    static func main() throws {
        for sim in [SIM_UNCERTAIN, SIM_NO_EFFECT, SIM_RECOVERED, SIM_NEW_INPUT, SIM_DISCONNECT] {
            mock_setup()
            mock_sim(sim)
            let service = sandbox()
            let discovery = service.read()
            precondition(discovery.canReset && mock_resets() == 0 && !service.storage.present)
            let p = discovery.panel!
            mock_level(41)
            mustFail { _ = try service.confirmedReset(discovery) }
            precondition(!service.storage.present && mock_resets() == 0)
            mock_level(35)
            let done = try service.confirmedReset(discovery)
            precondition(!done.canReset && done.record?.before == p && mock_resets() == 1)
            let reload = Recovery(storage: service.storage).read()
            precondition(!reload.canReset && reload.last == done.last && reload.record == done.record)
            mustFail { _ = try service.confirmedReset(discovery) }
            precondition(mock_resets() == 1)
            if sim == SIM_RECOVERED {
                precondition(done.panel?.light == 80 && done.panel?.volume == 50 && done.panel?.mode == 0)
                precondition(done.panel?.changes(from: p).count == 2)
                for url in [service.storage.file, service.storage.detail] {
                    let json = try String(contentsOf: url, encoding: .utf8)
                    for item in ["serial", "edid", "registry", "/Users/"] {
                        precondition(!json.lowercased().contains(item.lowercased()))
                    }
                }
                let original = try String(contentsOf: service.storage.file, encoding: .utf8)
                let corrupt = original.replacingOccurrences(of: "\"light\" : 35", with: "\"light\" : 36")
                precondition(original != corrupt)
                try Data(corrupt.utf8).write(to: service.storage.file)
                precondition(!service.read().canReset && service.read().record == nil)
                mustFail { _ = try service.confirmedReset(discovery) }
                precondition(mock_resets() == 1)
            }
            if sim == SIM_NEW_INPUT || sim == SIM_DISCONNECT { precondition(done.panel == nil) }
            if sim == SIM_NO_EFFECT { precondition(done.panel == done.record?.before) }
            if sim == SIM_UNCERTAIN { precondition(done.last?.transport == -7 && !done.canReset) }
        }
        for fault in [
            SIM_NEW_SERVICE, SIM_NEW_EDID, SIM_ABSENT, SIM_MULTIPLE, SIM_FIRMWARE, SIM_LOCKED, SIM_PREPARE,
            SIM_SWAP_IN_GAP,
        ] {
            mock_setup()
            let service = sandbox()
            let discovery = service.read()
            mock_sim(fault)
            mustFail { _ = try service.confirmedReset(discovery) }
            precondition(mock_resets() == 0 && !service.storage.present)
        }
        mock_setup()
        let a = sandbox()
        let original = a.read()
        let p = original.panel!
        let journal = try a.storage.reserve(p)
        mustFail { _ = try a.storage.reserve(p) }
        mustFail { _ = try a.confirmedReset(original) }
        let saved = try a.storage.read()
        precondition(saved == journal)
        a.storage.cancelUnused(journal)
        precondition(!a.storage.present && a.read().canReset)
        for i in 0..<4 {
            let bad = sandbox()
            try FileManager.default.createDirectory(
                at: bad.storage.directory, withIntermediateDirectories: true)
            switch i {
            case 0:
                try FileManager.default.createSymbolicLink(
                    atPath: bad.storage.file.path, withDestinationPath: "./missing")
            case 1: try Data("{}".utf8).write(to: bad.storage.detail)
            case 2: try Data(count: 9000).write(to: bad.storage.file)
            default: try Data().write(to: bad.storage.file)
            }
            mustFail { _ = try bad.confirmedReset(original) }
            precondition(mock_resets() == 0 && !bad.read().canReset)
        }
        let race = sandbox()
        let responses = NSLock()
        var winners = 0
        DispatchQueue.concurrentPerform(iterations: 12) { _ in
            if (try? race.storage.reserve(p)) != nil {
                responses.lock()
                winners += 1
                responses.unlock()
            }
        }
        precondition(winners == 1 && !race.read().canReset)
        print(
            "PASS: corroboration, journal, concurrent claims, corrupt records, unplug, unknown outcome and relaunch."
        )
    }
}
