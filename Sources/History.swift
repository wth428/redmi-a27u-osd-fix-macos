import CryptoKit
import Darwin
import Foundation

struct Record: Codable, Equatable {
    let device: String
    let before: Panel
    let date: Date
    let checksum: Data
    static let name = "XMI27A1 · V1.0.14 · Type-C"
    static func digest(_ p: Panel) throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        return Data(SHA256.hash(data: try e.encode(p)))
    }
    init(_ p: Panel) throws {
        guard p.eligible else { throw Issue(code: -8) }
        device = Self.name
        before = p
        date = Date()
        checksum = try Self.digest(p)
    }
    var valid: Bool {
        device == Self.name && before.eligible && checksum == (try? Self.digest(before))
    }
}
struct Outcome: Codable, Equatable {
    let transport: Int32
    let after: Panel?
    let date: Date
}
struct History {
    let file: URL
    var directory: URL { file.deletingLastPathComponent() }
    var detail: URL { directory.appendingPathComponent("复位后.json") }
    static func local() throws -> History {
        guard
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        else { throw Issue(tr("无法定位本地备份目录。", "Could not locate Application Support.")) }
        return History(
            file: base.appendingPathComponent("studio.skywu.A27U.Menu", isDirectory: true)
                .appendingPathComponent("复位前.json"))
    }
    // Reuse the original local journal so an upgrade cannot re-arm a reset.
    private func exists(_ url: URL) -> Bool {
        var info = stat()
        let r = url.path.withCString { Darwin.lstat($0, &info) }
        return r == 0 || errno != ENOENT
    }
    var present: Bool { exists(file) || exists(detail) }
    private var invalid: Issue {
        Issue(tr("本机已有不完整的记录，已禁止复位。", "The local record is incomplete. Reset is blocked."))
    }
    private var failed: Issue {
        Issue(tr("无法可靠保存记录。已停止操作。", "Could not save a verified local record. Operation stopped."))
    }
    private func load<T: Decodable>(_ url: URL, as type: T.Type) throws -> T {
        let fd = url.path.withCString { Darwin.open($0, O_RDONLY | O_NOFOLLOW | O_NONBLOCK) }
        guard fd >= 0 else { throw invalid }
        defer { _ = Darwin.close(fd) }
        var info = stat()
        guard Darwin.fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
            info.st_size > 0, info.st_size <= 8192
        else { throw invalid }
        var data = Data(count: Int(info.st_size))
        let n = data.withUnsafeMutableBytes { Darwin.read(fd, $0.baseAddress, $0.count) }
        guard n == info.st_size, let result = try? JSONDecoder().decode(type, from: data) else {
            throw invalid
        }
        return result
    }
    func read() throws -> Record? {
        if !present { return nil }
        let r = try load(file, as: Record.self)
        guard r.valid else { throw invalid }
        return r
    }
    func outcome() -> Outcome? {
        guard let r = try? load(detail, as: Outcome.self), r.after?.valid != false else { return nil }
        return r
    }
    private func store<T: Encodable>(_ object: T, at url: URL) throws {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try e.encode(object)
        let fd = url.path.withCString { Darwin.open($0, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600) }
        guard fd >= 0 else { throw failed }
        defer { _ = Darwin.close(fd) }
        let n = data.withUnsafeBytes { Darwin.write(fd, $0.baseAddress, $0.count) }
        guard n == data.count, Darwin.fsync(fd) == 0 else { throw failed }
    }
    func reserve(_ p: Panel) throws -> Record {
        guard !present else { throw Issue(code: -8) }
        let r = try Record(p)
        do {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            var info = stat()
            guard directory.path.withCString({ Darwin.lstat($0, &info) }) == 0,
                info.st_mode & S_IFMT == S_IFDIR, info.st_uid == getuid()
            else { throw failed }
            try store(r, at: file)
            guard try read() == r else { throw failed }
        } catch { throw failed }
        return r
    }
    func cancelUnused(_ r: Record) {
        if let saved = try? read(), saved == r, !exists(detail) {
            try? FileManager.default.removeItem(at: file)
        }
    }
    func finish(_ state: Outcome) throws { try store(state, at: detail) }
}
