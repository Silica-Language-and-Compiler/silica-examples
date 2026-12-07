// Messages, sending (requirement 18.1; phase 2): one message to one node, on its own TLS 1.3 connection through BEES's
// Swift library: one `call` to `viewer_message:deliver/2`, one reply, then close (18.1.1).
//
// The recipient check (18.1.2): `dial`'s `expect` (BEES main a632ec2) compares the admitted peer's id, the one admission
// proved against the TLS key, with the recipient's key, after admission and before the request is sent. A different
// peer is refused ("not the expected peer") and is sent nothing.
//
// The core decides what may be sent (core/vw_messages: compose); the host only dials. Every failure, whether refused,
// unreachable, timed out, not the expected peer or an answer that is not a result, is `failed`, shown as "not
// delivered" (18.1.3). Nothing is retried, queued or sent without the person acting (18.1.5).
import Foundation
import TempusClient

enum Sending {
    /// `send_message` (host-interface section 12), called on the main thread; answered by `sent` from a thread of its own.
    @MainActor static func send(req: Int64, network: String, to: [UInt8], addr: String, topic: [UInt8], body: [UInt8]) {
        let cfg = HostNetworks.shared.configs[network]
        let advertise = MessageNodes.shared.advertised(network: network) ?? phase1Advertise
        Thread.detachNewThread {
            let reply = deliver(req: req, network: network, cfg: cfg, to: to, addr: addr, topic: topic, body: body, advertise: advertise)
            CoreLink.shared.push("sent", ["req": .int(req), "result": .atom(reply == nil ? "failed" : "ok"), "reply": .bin(reply ?? [])])
        }
    }

    /// The reply's bytes, or nil when the message was not delivered.
    private static func deliver(req: Int64, network: String, cfg: NetConfig?, to: [UInt8], addr: String, topic: [UInt8],
                                body: [UInt8], advertise: String) -> [UInt8]? {
        guard let cfg, !cfg.token.isEmpty, let seed = Seeds.seed(network: network) else {
            NSLog("viewer: message \(req): no key or pass for \(network)")
            return nil
        }
        guard to.count == 64, let target = dialAddress(addr) else { return nil }
        do {
            let identity = try Identity(seed: seed, token: cfg.token)
            let whitelist = Set((cfg.bridges + cfg.sentinels).map { sha512($0.cert) })
            let verifier = Verifier(producerPub: cfg.producerKey, kid: cfg.producerKid,
                                    clock: { Int64(Date().timeIntervalSince1970) }, skew: 10, whitelist: whitelist)
            let reqId = Array("m\(req)".utf8)
            let frame = try callFrame(reqId: reqId, module: messageModule, function: "deliver", terms: [.binary(topic), .binary(body)])
            let out = dial(target, identity: identity, verifier: verifier, request: frame, timeout: requestTimeout,
                           advertise: advertise, expect: to)
            guard case .other(kind: "result", fields: let f)? = out.frame, f["req_id"] == .binary(reqId), let value = f["value"] else {
                NSLog("viewer: message \(req) to \(senderFingerprint(to)) at \(target): \(out.line)")
                return nil
            }
            // the viewer's own reply is the empty binary (18.2.7); another node may answer any term, shown as given
            if case .binary(let b) = value { return b }
            return (try? etfEncode(value, profile: .trust)) ?? []
        } catch {
            NSLog("viewer: message \(req) could not be made: \(error)")
            return nil
        }
    }

    /// host:port as the library's dial wants it: an IPv6 literal without its brackets. nil when it is not host:port.
    static func dialAddress(_ addr: String) -> String? {
        guard let colon = addr.lastIndex(of: ":"), let port = Int(addr[addr.index(after: colon)...]), (1...65535).contains(port) else { return nil }
        var host = String(addr[..<colon])
        if host.hasPrefix("[") && host.hasSuffix("]") { host = String(host.dropFirst().dropLast()) }
        return host.isEmpty ? nil : "\(host):\(port)"
    }
}
