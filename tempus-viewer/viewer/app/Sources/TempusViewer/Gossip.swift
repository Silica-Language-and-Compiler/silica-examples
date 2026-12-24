// Messages, the node side (requirement 18.2, 18.3; OI-23 spike, phase 2 milestone 6): one TempusNode per network,
// listening on the fixed port, joining gossip as an edge through the network's sentinels, and serving
// `viewer_message:deliver/2` (proposals/tempus-node-messages.md section 0).
//
// Receiving (2026-12-04): BEES tells a serving application who called (`ServedRequest.peerId`, the SHA-512 of the key
// the caller proved in the handshake, and `peerType`, its token's type). It does not hand over the caller's public key,
// which a reply must be dialed to: the host takes it from the descriptor gossip carries for that peer id, when the
// node's stores hold one (checked: its SHA-512 is the id). A sender gossip has not shown has no key to reply to. A message that passes the bounds of 18.2.6 is offered
// to the core, which judges it by its rules (receiving, sender types, block list, rate: core/vw_messages); the core's
// verdict answers it with the empty binary (18.2.7) or refuses it by closing (18.2.2). The core says when to listen and
// which networks' gossip to join (`listen`, `gossip`); `apply` follows it.
import Foundation
import TempusClient
import TempusNode

/// The node-wide bounds the viewer passes when serving (owner, 2026-12-07). Meant to be changed: edit and rebuild
/// (README.md, "Message listening port and limits", which gives the security notes).
let messageServeLimits = ServeLimits(scoreLimit: 5, tableSize: 64, rate: 10, rateIntervalMs: 60_000, inflightPerPeer: 1,
                                     inflightTotal: 8, callTimeoutMs: 2_000)

/// The module a message is a call to (owner, 2026-12-04: the viewer's modules are `viewer_*`; BEES refuses `tempus_*`).
let messageModule = "viewer_message"

/// The bounds of a received message (18.2.6; proposal section 0): two binaries, a topic of 1 to 32 bytes and a body of
/// at most 16,384. nil when it passes, else why not (for this node's log only; the caller is told nothing).
func messageRefusal(_ args: [Term]) -> String? {
    guard args.count == 2, case .binary(let topic) = args[0], case .binary(let body) = args[1] else { return "not two binaries" }
    if topic.isEmpty || topic.count > 32 { return "a topic of \(topic.count) bytes" }
    if body.count > 16_384 { return "a body of \(body.count) bytes" }
    return nil
}

final class MessageNodes: @unchecked Sendable {
    static let shared = MessageNodes()
    private let lock = NSLock()
    private var nodes: [String: TempusNode] = [:]
    /// what each running node was started with (port, advertised address), to restart it when the core changes them
    private var started: [String: (Int, String)] = [:]
    /// what the core asks for: the port (0: nothing listens), the advertised address ("" for the default), and the
    /// networks whose gossip to join
    private var port = 0
    private var advertise = ""
    private var wanted: Set<String> = []
    /// the requests offered to the core, by offer number, until its verdict
    private var offered: [Int64: ServedRequest] = [:]
    private var nextOffer: Int64 = 1
    /// what peers advertise in gossip, by peer id, kept for a reply (18.5.5): the address (a claim) and the public key
    /// (its SHA-512 is the id)
    private var addresses: [String: [[UInt8]: (addr: String, pub: [UInt8])]] = [:]
    /// what the nodes said, newest last (for the spike's dump and the log)
    private(set) var events: [String] = []

    private func note(_ s: String) {
        lock.lock(); events.append(s); if events.count > 200 { events.removeFirst() }; lock.unlock()
        NSLog("viewer: node: \(s)")
    }

    func eventsCopy() -> [String] { lock.lock(); defer { lock.unlock() }; return events }

    // ---- what the core asks (host-interface/v1.md section 12)

    /// `listen`: the port (0 stops every node) and the advertised address.
    @MainActor func listen(port: Int, advertise: String) {
        lock.lock(); self.port = port; self.advertise = advertise; lock.unlock()
        reconcile()
    }

    /// `gossip`: join or leave one network's gossip (18.3.4).
    @MainActor func gossip(network: String, on: Bool) {
        lock.lock(); if on { wanted.insert(network) } else { wanted.remove(network) }; lock.unlock()
        reconcile()
    }

    /// Runs one node for each wanted network while a port is set, each with the port and address asked for. A node
    /// whose port or address changed is restarted. The viewer holds one network at a time (requirement 4.10), so there is
    /// at most one node.
    @MainActor private func reconcile() {
        lock.lock()
        let port = self.port
        let adv = advertise.isEmpty ? "\(lanAddress() ?? "127.0.0.1"):\(port)" : advertise
        let want = port > 0 ? wanted : []
        let stale = nodes.keys.filter { n in !want.contains(n) || started[n].map { $0 != (port, adv) } ?? true }
        let gone = stale.compactMap { n -> TempusNode? in started[n] = nil; return nodes.removeValue(forKey: n) }
        let start = want.filter { nodes[$0] == nil }.sorted()
        lock.unlock()
        gone.forEach { $0.stop() }
        for n in start {
            guard let cfg = HostNetworks.shared.configs[n] else { note("\(n): no such network"); continue }
            self.start(network: n, cfg: cfg, listen: "0.0.0.0", port: port, advertise: adv)
        }
    }

    /// The address the network's running node advertises, for a message the viewer sends (a reply may come back to it).
    /// nil when no node runs for the network.
    func advertised(network: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        return nodes[network] == nil ? nil : started[network]?.1
    }

    /// The core's verdict on an offer: the empty binary as the reply (18.2.7), or closed with no reply (18.2.2).
    func verdict(offer: Int64, accept: Bool) {
        lock.lock(); let rq = offered.removeValue(forKey: offer); lock.unlock()
        guard let rq else { return }    // the call timed out first, or a test offer (DevHooks)
        if accept { rq.result(.binary([])) } else { rq.fail("refused by the viewer's rules") }
    }

    private func served(_ network: String, _ rq: ServedRequest) {
        guard rq.isCall else { rq.fail("a cast"); return }
        guard messageRefusal(rq.args) == nil, case .binary(let topic) = rq.args[0], case .binary(let body) = rq.args[1] else {
            rq.fail("out of bounds"); return
        }
        lock.lock()
        let k = nextOffer
        nextOffer += 1
        offered[k] = rq
        let known = addresses[network]?[rq.peerId]
        lock.unlock()
        CoreLink.shared.push("offer", ["offer": .int(k), "network": .text(network), "sender": .bin(rq.peerId), "pub": .bin(known?.pub ?? []),
                                       "typ": .text(rq.peerType), "addr": .text(known?.addr ?? ""), "topic": .bin(topic), "body": .bin(body)])
    }

    /// Starts the node for one network. `listen` is the address to listen on ("0.0.0.0" or loopback), `advertise` the
    /// host:port other nodes dial (18.4).
    func start(network: String, cfg: NetConfig, listen: String, port: Int, advertise: String) {
        guard let key = Keys.key(network: network), !cfg.token.isEmpty else { note("\(network): no key or pass"); return }
        do {
            let edge = StoreConfig(capacity: 4, shuffleLength: 3, tickMs: 30_000)
            let other = StoreConfig(capacity: 4, shuffleLength: 2, tickMs: 30_000)
            let config = TempusConfig(
                role: .edge, listenAddress: listen, port: port,
                sentinels: cfg.sentinels.map { Sentinel(host: $0.host, port: $0.port, key: $0.key) },
                edge: edge, bridge: other, sentinel: other,
                producerKid: cfg.producerKid, producerKey: cfg.producerKey,
                whitelist: (cfg.bridges + cfg.sentinels).map(\.key),
                shuffleTimeoutMs: 5_000, inflightMax: 4, clockSkewMs: 10_000, clockBack: .hold, clockBackLimitS: nil,
                clockFail: .continue, clockReadMs: 1_000, joinRetryInitialMs: 1_000, joinRetryMaxMs: 60_000,
                edgeSpec: .list([ModulePermission(module: messageModule, functions: [FunctionArity("deliver", 2)])]),
                termDepthMax: 16, programAtoms: [messageModule, "deliver"])
            let deliver = ExportedFunction(module: messageModule, function: "deliver", arity: 2,
                                           check: messageRefusal, run: { _ in .binary([]) })
            let serving = Serving(limits: messageServeLimits, functions: [deliver]) { [weak self] rq in
                guard let self else { rq.fail("stopping"); return }
                self.served(network, rq)
            }
            let identity = NodeIdentity(key: key, token: cfg.token, address: advertise)
            let node = try TempusNode(config: config, identity: identity, serving: serving,
                                      lines: { [weak self] line in if DevHooks.env["VIEWER_TRACE"] != nil { self?.note("\(network): \(line)") } },
                                      events: { [weak self] ev in self?.event(network, ev) })
            lock.lock(); nodes[network] = node; started[network] = (port, advertise); lock.unlock()
            node.start()
            note("\(network): started, key \(fingerprint(node.publicKey)), listening on \(listen):\(port), advertising \(advertise)")
        } catch {
            note("\(network): could not start: \(error)")
        }
    }

    func stopAll() {
        lock.lock(); let all = Array(nodes.values); nodes = [:]; started = [:]; wanted = []; port = 0; lock.unlock()
        all.forEach { $0.stop() }
    }

    /// NodeEvent arrives on the node's queue and must return quickly (OI-23).
    private func event(_ network: String, _ ev: NodeEvent) {
        switch ev {
        case .listening(let a): note("\(network): listening on \(a)")
        case .joined: note("\(network): joined gossip")
        case .view(let store, let entries):
            lock.lock()
            let seen = entries.filter { sha512($0.d.pub) == $0.id }.map { ($0.id, (addr: String(decoding: $0.d.addr, as: UTF8.self), pub: $0.d.pub)) }
            for (id, what) in seen { addresses[network, default: [:]][id] = what }
            if (addresses[network]?.count ?? 0) > 256 { addresses[network] = Dictionary(seen, uniquingKeysWith: { _, b in b }) }
            lock.unlock()
            note("\(network): \(store.role) store holds \(entries.count)")
        case .ownTokenNotValid(let r): note("\(network): own pass not valid: \(r)")
        case .keyRotated(let kid, _): note("\(network): key rotated, kid \(String(decoding: kid, as: UTF8.self))")
        case .clockNotRead(let t): note("\(network): \(t)")
        case .stopped(let t): note("\(network): stopped: \(t)")
        case .peerRefused(let e, let id, _): note("\(network): refused a peer (\(e)) \(senderFingerprint(id))")
        case .listenFailed(let t): note("\(network): could not listen: \(t)")
        }
    }
}
