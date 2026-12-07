// TEST ONLY: the test network's messenger (requirement 18.9.4; OI-25). An edge of the test network, built on BEES's Swift
// library, that
//   - joins gossip through the sentinel and listens on 127.0.0.1:24440, advertising that address;
//   - receives messages: it serves viewer_message:deliver/2 (proposals/tempus-node-messages.md section 0), answers each
//     with the reply "received", and writes one line `received FROM-HEX TYPE TOPIC-HEX BODY-HEX` (FROM is the peer id
//     admission proved);
//   - sends: when gossip shows it an edge it has not greeted (its own edge store, and a sample of the sentinel's edge
//     store it asks for every 2 s, as requirement 18.1.4 finds a recipient) (one that is not the test network's own edge1..3), it sends
//     that edge one message, topic "hello", and writes `greeted ID-HEX ADDR OUTCOME`. An edge that did not answer is
//     tried again after 10 s, at most 6 times.
// Its key is fixed (seed 32 bytes of 0x4d); its pass is a tempus_edge token signed with BEES's fixed test producer (seed
// 00..1f, kid "k1"), valid 2026 to 2047. It reads the test network's network file (nodes/network_file.py) for the
// producer key and the sentinel. It ends on the line `exit` on its standard input (testnet/network.sh stop).
//
//   messenger [NETWORK.tempusnet]      (default: bees-test.tempusnet in the working directory, written by build.sh)
import Foundation
import TempusClient
import TempusNode

setvbuf(stdout, nil, _IOLBF, 0)
func say(_ s: String) { print(s) }
func hexs(_ b: [UInt8]) -> String { b.map { String(format: "%02x", $0) }.joined() }
func fail(_ s: String) -> Never { FileHandle.standardError.write(("messenger: " + s + "\n").data(using: .utf8)!); exit(2) }

let module = "viewer_message"
let listenPort = 24440
let advertise = "127.0.0.1:\(listenPort)"
let ownEdges: Set<String> = ["127.0.0.1:24431", "127.0.0.1:24432", "127.0.0.1:24433"]
let greeting = Array("Hello from the test network's messenger.".utf8)

let nfPath = CommandLine.arguments.count == 2 ? CommandLine.arguments[1] : "bees-test.tempusnet"
guard CommandLine.arguments.count <= 2, let data = FileManager.default.contents(atPath: nfPath),
      case .map(let nf)? = try? etfDecode(Array(data)), case .map(let producer)? = nf["producer"],
      case .binary(let kid)? = producer["kid"], case .binary(let producerKey)? = producer["key"],
      case .list(let sents)? = nf["sentinels"], case .list(let bridges)? = nf["bridges"] else {
    fail("usage: messenger [NETWORK.tempusnet] (the test network's network file; cannot read \(nfPath))")
}
func peers(_ l: [Term]) -> [(host: String, port: Int, cert: [UInt8])] {
    l.compactMap { t in
        guard case .map(let m) = t, case .binary(let h)? = m["host"], case .int(let p)? = m["port"], case .binary(let c)? = m["cert"] else { return nil }
        return (String(decoding: h, as: UTF8.self), Int(p), c)
    }
}
let sentinels = peers(sents), pinned = peers(sents) + peers(bridges)

final class Greeter: @unchecked Sendable {
    let lock = NSLock()
    var tries: [[UInt8]: (n: Int, last: Double, done: Bool)] = [:]
    let queue = DispatchQueue(label: "messenger.greet", attributes: .concurrent)

    func seen(_ id: [UInt8], _ addr: String, identity: Identity, verifier: Verifier, self me: [UInt8]) {
        guard id != me, !ownEdges.contains(addr), !addr.isEmpty else { return }
        let now = Date().timeIntervalSince1970
        lock.lock()
        let t = tries[id] ?? (0, 0, false)
        let go = !t.done && t.n < 6 && now - t.last >= 10
        if go { tries[id] = (t.n + 1, now, false) }
        lock.unlock()
        guard go else { return }
        queue.async { [self] in
            let reqId = Array("g\(t.n + 1)".utf8)
            let out: String
            do {
                let frame = try callFrame(reqId: reqId, module: module, function: "deliver",
                                          terms: [.binary(Array("hello".utf8)), .binary(greeting)])
                let o = dial(addr, identity: identity, verifier: verifier, request: frame, timeout: 5, advertise: advertise)
                if case .other(kind: "result", fields: let f)? = o.frame, f["req_id"] == .binary(reqId) { out = "reply" } else { out = o.what }
            } catch { out = "failed" }
            lock.lock(); if out == "reply" { tries[id]?.done = true }; lock.unlock()
            say("greeted \(hexs(id)) \(addr) \(out)")
        }
    }
}

do {
    let producerSeed = (0..<32).map { UInt8($0) }                    // TEST ONLY: BEES's fixed test producer
    let seed = [UInt8](repeating: 0x4d, count: 32)
    let key = try SigningKey(seed: seed)
    let signer = try SigningKey(seed: producerSeed)
    let payload = try tokenPayload(kid: kid, sub: key.pub, typ: "tempus_edge", nbf: 1767225600, exp: 2429913600)
    let token = try signer.sign(payload) + payload
    let me = sha512(key.pub)
    let identity = try Identity(seed: seed, token: token, addr: advertise)
    let verifier = Verifier(producerPub: producerKey, kid: kid, clock: { Int64(Date().timeIntervalSince1970) }, skew: 10,
                            whitelist: Set(pinned.map { sha512($0.cert) }))
    // the sentinel takes at most these shuffle lengths (as the viewer's node uses: Gossip.swift); a short tick, so a new
    // edge is seen within seconds
    // its own shuffles are rare (one an hour): the test network's other nodes shuffle only when a check ticks them
    // (run_tempus.py), and a shuffle of the messenger's would hand them entries the checks do not expect. It finds new
    // edges by sampling the sentinel instead (below).
    let store = StoreConfig(capacity: 16, shuffleLength: 3, tickMs: 3_600_000)
    let other = StoreConfig(capacity: 4, shuffleLength: 2, tickMs: 3_600_000)
    let config = TempusConfig(
        role: .edge, listenAddress: "127.0.0.1", port: listenPort,
        sentinels: sentinels.map { Sentinel(host: $0.host, port: $0.port) },
        edge: store, bridge: other, sentinel: other,
        producerKid: kid, producerKey: producerKey, whitelist: pinned.map(\.cert),
        shuffleTimeoutMs: 5_000, inflightMax: 4, clockSkewMs: 10_000, clockBack: .hold, clockBackLimitS: nil,
        clockFail: .continue, clockReadMs: 1_000, joinRetryInitialMs: 1_000, joinRetryMaxMs: 10_000,
        edgeSpec: .list([ModulePermission(module: module, functions: [FunctionArity("deliver", 2)])]),
        termDepthMax: 16, programAtoms: [module, "deliver"])
    let limits = ServeLimits(scoreLimit: 50, tableSize: 64, rate: 100, rateIntervalMs: 60_000, inflightPerPeer: 2,
                             inflightTotal: 16, callTimeoutMs: 2_000)
    let deliver = ExportedFunction(module: module, function: "deliver", arity: 2, check: { args in
        guard args.count == 2, case .binary = args[0], case .binary = args[1] else { return "not two binaries" }
        return nil
    }, run: { _ in .binary(Array("received".utf8)) })
    let serving = Serving(limits: limits, functions: [deliver]) { rq in
        if rq.isCall, case .binary(let topic) = rq.args[0], case .binary(let body) = rq.args[1] {
            say("received \(hexs(rq.peerId)) \(rq.peerType) \(hexs(topic)) \(hexs(body))")
            rq.result(.binary(Array("received".utf8)))
        } else {
            rq.fail("not a call")
        }
    }
    let greeter = Greeter()
    let cert = try selfSignedCertificate(key: key, commonName: "testnet messenger", serial: 1)
    let node = try TempusNode(config: config, identity: NodeIdentity(seed: seed, certificateDER: cert, token: token, address: advertise),
                              serving: serving, lines: { say($0) }, events: { ev in
        switch ev {
        case .view(let role, let entries) where role == .edge:
            for e in entries { greeter.seen(e.id, String(decoding: e.d.addr, as: UTF8.self), identity: identity, verifier: verifier, self: me) }
        case .joined: say("messenger: joined gossip, key \(hexs(me))")
        case .stopped(let t): say("messenger: stopped: \(t)")
        case .listenFailed(let t): say("messenger: could not listen: \(t)")
        default: break
        }
    })
    node.start()
    // every 2 s, a sample of the sentinel's edge store: a new edge is seen within seconds of its join
    let sampler = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "messenger.sample"))
    sampler.schedule(deadline: .now() + 2, repeating: 2)
    sampler.setEventHandler {
        for st in sentinels {
            guard let frame = try? sample(store: "tempus_edge", n: 3) else { continue }
            let o = dial("\(st.host):\(st.port)", identity: identity, verifier: verifier, request: frame, timeout: 3, advertise: advertise)
            if case .sampleReply(_, let entries)? = o.frame {
                for e in entries { greeter.seen(e.d.id, String(decoding: e.d.addr, as: UTF8.self), identity: identity, verifier: verifier, self: me) }
            }
        }
    }
    sampler.resume()
    while let line = readLine() {
        if line.trimmingCharacters(in: .whitespaces) == "exit" { break }
    }
    sampler.cancel()
    node.stop()
    say("messenger: exit")
} catch {
    fail("could not start: \(error)")
}
