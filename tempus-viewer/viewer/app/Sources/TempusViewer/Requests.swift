// Network work (host-interface 6.3, HI-2): each `request` and `part` runs on a thread of its own with BEES's Swift
// library, paced per network (requirement 5.9, Pacer.swift), and is answered by an `outcome` or `part` event. One request per connection (requirement 5.8). Refused, dead and timed out are all
// `failed` (5.7). The host never decides anything about the reply: its value goes to the core as ETF bytes.
import Foundation
import TempusClient

/// What the viewer calls on a bridge (AD-2, an assumption of this implementation): an address's name is the function of
/// the module `viewer`, as the test network publishes its names.
let publishedModule = "viewer"

/// The address the viewer advertises when it dials (AD-3): every TEMPUS peer advertises one (BEES OQ-15), but in phase 1
/// the viewer listens nowhere. Messages (section 18) will replace this with the listener's address.
let phase1Advertise = "127.0.0.1:1"

/// Seconds for one request: connect, the PQNoise handshake, admission and the reply.
let requestTimeout = 10.0

/// The viewer's identity keys, one ML-KEM-1024 key pair per network (requirement 4.7).
///
/// The key is kept in the Keychain and never written to disk. BEES's Swift library reads and writes an identity key
/// only as a key file (PEM, PKCS#8, not encrypted) and gives no way to make one from bytes, so the "file" it is given
/// is a named pipe: the Keychain item holds the text of the key file, and that text goes between the viewer and the
/// library through the pipe, in memory. Only the pipe's name exists in the file system, for the moment of the call,
/// in a new directory of mode 0700 under the temporary directory. The key object is then kept in memory for the run,
/// so a key is read once per network per run.
enum Keys {
    /// TEST: with VIEWER_TEST_KEYS=dir the text of each key is kept as the file dir/<network>.pem instead of in the
    /// Keychain, so a test run never meets a Keychain prompt. Never set it for real keys. The text still passes
    /// between the viewer and the library through the pipe, so the tests run that path.
    static var testDir: String? { DevHooks.env["VIEWER_TEST_KEYS"] }
    private static let lock = NSLock()
    nonisolated(unsafe) private static var loaded: [String: IdentityKey] = [:]

    private static func testFile(_ dir: String, _ network: String) -> String {
        URL(fileURLWithPath: dir).appendingPathComponent(network + ".pem").path
    }

    private final class Box: @unchecked Sendable { var bytes: [UInt8] = [] }

    /// Runs `body` with the path of a new named pipe, in a directory only this user can enter; both are gone when it
    /// returns. `other` runs on a thread of its own and is the pipe's other end: it opens the pipe (which waits for
    /// the library to open its end), passes the bytes and closes. When `body` ends without the library having opened
    /// the pipe, the other end is let go, so nothing is left waiting.
    private static func withPipe<T>(other: @escaping @Sendable (String) -> Void, _ body: (String) throws -> T) throws -> T {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("tempus-viewer-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: dir) }
        let path = dir.appendingPathComponent("key.pem").path
        guard mkfifo(path, 0o600) == 0 else { throw CocoaError(.fileWriteUnknown) }
        let done = DispatchSemaphore(value: 0)
        Thread.detachNewThread { other(path); done.signal() }
        let result = Result { try body(path) }
        // opening both ends at once never waits, and lets an end that is still waiting to open go on and finish
        let fd = open(path, O_RDWR | O_NONBLOCK)
        if fd >= 0 { close(fd) }
        done.wait()
        return try result.get()
    }

    /// The text of a key's key file, as the library writes it, without a file.
    private static func pem(of key: IdentityKey) throws -> [UInt8] {
        let box = Box()
        try withPipe(other: { path in
            let fd = open(path, O_RDONLY)
            guard fd >= 0 else { return }
            defer { close(fd) }
            var buf = [UInt8](repeating: 0, count: 4096)
            while true {
                let n = read(fd, &buf, buf.count)
                if n <= 0 { break }
                box.bytes += buf[..<n]
            }
        }) { path in try key.write(pemFile: path) }
        guard !box.bytes.isEmpty else { throw CocoaError(.fileReadUnknown) }
        return box.bytes
    }

    /// The key of a key file's text, as the library reads it, without a file.
    private static func key(pem: [UInt8]) throws -> IdentityKey {
        try withPipe(other: { path in
            let fd = open(path, O_WRONLY)
            guard fd >= 0 else { return }
            defer { close(fd) }
            _ = fcntl(fd, F_SETNOSIGPIPE, 1)
            var sent = 0
            pem.withUnsafeBytes { p in
                while sent < pem.count {
                    let n = write(fd, p.baseAddress! + sent, pem.count - sent)
                    if n <= 0 { break }
                    sent += n
                }
            }
        }) { path in try IdentityKey(pemFile: path) }
    }

    /// Makes the network's key and keeps it; its public key (1568 bytes), or nil when it could not be kept.
    static func make(network: String) throws -> [UInt8]? {
        let key = try IdentityKey()
        let text = try pem(of: key)
        if let dir = testDir {
            guard FileManager.default.createFile(atPath: testFile(dir, network), contents: Data(text), attributes: [.posixPermissions: 0o600]) else { return nil }
        } else {
            guard Keychain.store(pem: text, network: network) else { return nil }
        }
        lock.lock(); loaded[network] = key; lock.unlock()
        return key.pub
    }

    /// The network's key, or nil when the viewer holds none.
    static func key(network: String) -> IdentityKey? {
        lock.lock(); defer { lock.unlock() }
        if let k = loaded[network] { return k }
        let text: [UInt8]?
        if let dir = testDir {
            text = (try? Data(contentsOf: URL(fileURLWithPath: testFile(dir, network)))).map { Array($0) }
        } else {
            text = Keychain.pem(network: network)
        }
        guard let text, let key = try? key(pem: text) else { return nil }
        loaded[network] = key
        return key
    }

    static func delete(network: String) {
        lock.lock(); loaded[network] = nil; lock.unlock()
        if let dir = testDir { try? FileManager.default.removeItem(atPath: testFile(dir, network)); return }
        Keychain.delete(network: network)
    }
}

extension NetConfig {
    /// The peer ids (the SHA-512 of each public key) of the network's bridges and sentinels: the `tempus` whitelist.
    var whitelist: Set<[UInt8]> { Set((bridges + sentinels).map { sha512($0.key) }) }

    /// The public key of the bridge an address names (a connection is dialed to a key). The core has already matched
    /// the address to this network; the host only looks the key up. nil when no bridge has that host and port.
    func bridgeKey(host: String, port: Int) -> [UInt8]? {
        func bare(_ h: String) -> String { (h.hasPrefix("[") && h.hasSuffix("]") ? String(h.dropFirst().dropLast()) : h).lowercased() }
        if let b = bridges.first(where: { bare($0.host) == bare(host) && $0.port == port }) { return b.key }
        // an IP literal written another way than the network file writes it: the one bridge on that port
        let onPort = bridges.filter { $0.port == port }
        return onPort.count == 1 ? onPort[0].key : nil
    }
}

final class Requests: @unchecked Sendable {
    static let shared = Requests()
    /// requirement 5.9: the pace of every network's requests (section 11's starting values)
    private let pacer = Pacer()
    private let lock = NSLock()
    private var cancelled: Set<Int64> = []

    /// A `request` (host-interface 6.3), called on the main thread with the network's configuration as the core last
    /// gave it. Answered by `outcome`.
    func start(req: Int64, config: NetConfig?, network: String, host: String, port: Int, name: String, args: [[UInt8]]) {
        guard let cfg = config, !cfg.token.isEmpty else { finish(req, nil); return }
        pacer.submit(network: network, id: req) { [self] in
            let value = perform(req: req, cfg: cfg, network: network, host: host, port: port, name: name, args: args)
            let body = value.flatMap { try? etfEncode($0, profile: .trust) }
            finish(req, body)
            return value != nil
        }
    }

    /// A `part` (host-interface 6.3, 7.3): the reply must be one binary; its bytes stay in the host under (tab, image)
    /// and only the length goes to the core (HI-7). Answered by `part`.
    func startPart(req: Int64, config: NetConfig?, network: String, host: String, port: Int, name: String, args: [[UInt8]],
                   tab: Int64, image: Int64, offset: Int64) {
        guard let cfg = config, !cfg.token.isEmpty else { finishPart(req, nil); return }
        pacer.submit(network: network, id: req) { [self] in
            let value = perform(req: req, cfg: cfg, network: network, host: host, port: port, name: name, args: args)
            guard case .binary(let bytes)? = value else { finishPart(req, nil); return value != nil }
            if !isCancelled(req) { ImageStore.shared.put(tab: tab, image: image, offset: offset, bytes: bytes) }
            finishPart(req, bytes.count)
            return true
        }
    }

    func cancel(_ req: Int64) {
        lock.lock(); cancelled.insert(req); lock.unlock()
        pacer.cancel(id: req)
    }

    private func isCancelled(_ req: Int64) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return cancelled.contains(req)
    }

    private func taken(_ req: Int64) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return cancelled.remove(req) != nil
    }

    private func finish(_ req: Int64, _ body: [UInt8]?) {
        if taken(req) { return }
        CoreLink.shared.push("outcome", ["req": .int(req), "result": .atom(body == nil ? "failed" : "ok"), "body": .bin(body ?? [])])
    }

    private func finishPart(_ req: Int64, _ length: Int?) {
        if taken(req) { return }
        CoreLink.shared.push("part", ["req": .int(req), "result": .atom(length == nil ? "failed" : "ok"), "length": .int(Int64(length ?? 0))])
    }

    /// One `call` through the bridge; the result's value, or nil for anything that is not a result (requirement 5.7).
    private func perform(req: Int64, cfg: NetConfig, network: String, host: String, port: Int, name: String, args: [[UInt8]]) -> Term? {
        if isCancelled(req) { return nil }
        guard let key = Keys.key(network: network) else {
            NSLog("viewer: no key for \(network)")
            return nil
        }
        guard let bridgeKey = cfg.bridgeKey(host: host, port: port) else {
            NSLog("viewer: request \(req) \(name): no bridge of \(network) is at \(host):\(port)")
            return nil
        }
        do {
            let identity = Identity(key: key, token: cfg.token)
            let verifier = Verifier(producerPub: cfg.producerKey, kid: cfg.producerKid,
                                    clock: { Int64(Date().timeIntervalSince1970) }, skew: 10, whitelist: cfg.whitelist)
            let reqId = Array("r\(req)".utf8)
            let frame = try callFrame(reqId: reqId, module: publishedModule, function: name, terms: args.map { .binary($0) })
            // an IPv6 literal is carried in brackets in addresses; the library's dial wants it bare
            let bare = host.hasPrefix("[") && host.hasSuffix("]") ? String(host.dropFirst().dropLast()) : host
            let out = dial("\(bare):\(port)", key: bridgeKey, identity: identity, verifier: verifier, request: frame, timeout: requestTimeout,
                           advertise: phase1Advertise)
            guard case .other(kind: "result", fields: let f)? = out.frame, f["req_id"] == .binary(reqId), let value = f["value"] else {
                if DevHooks.env["VIEWER_TRACE"] != nil { NSLog("viewer: request \(req) \(name): \(out.line)") }
                return nil
            }
            return value
        } catch {
            NSLog("viewer: request \(req) \(name) could not be made: \(error)")
            return nil
        }
    }
}

/// The bytes of images fetched in parts (host-interface 7.3), kept by (tab, image) and offset until `drop_image`.
final class ImageStore: @unchecked Sendable {
    static let shared = ImageStore()
    private let lock = NSLock()
    private var parts: [String: [Int64: [UInt8]]] = [:]

    private func key(_ tab: Int64, _ image: Int64) -> String { "\(tab)/\(image)" }

    func put(tab: Int64, image: Int64, offset: Int64, bytes: [UInt8]) {
        lock.lock(); parts[key(tab, image), default: [:]][offset] = bytes; lock.unlock()
    }

    func drop(tab: Int64, image: Int64) {
        lock.lock(); parts[key(tab, image)] = nil; lock.unlock()
    }

    func dropTab(_ tab: Int64) {
        lock.lock(); parts = parts.filter { !$0.key.hasPrefix("\(tab)/") }; lock.unlock()
    }

    /// the parts joined in order of offset
    func bytes(tab: Int64, image: Int64) -> [UInt8] {
        lock.lock(); defer { lock.unlock() }
        return (parts[key(tab, image)] ?? [:]).sorted { $0.key < $1.key }.flatMap(\.value)
    }
}
