// TEST ONLY (requirement 18.9.4): sends one message to a viewer, as another edge of the test network would: a TRUST
// `call` to viewer_message:deliver with [Topic, Body] on its own admitted tempus/1 connection (proposal section 0).
//
//   test-sender ADDR SEED TOPIC BODY [--cast] [--three] [--module=NAME]
//
// SEED (0 to 255) makes the sender's key (32 bytes of that value), so a test can send as the same or another peer.
// Its pass is a tempus_edge token signed with BEES's fixed test producer (seed 00..1f, kid "k1"), valid 2026 to 2047.
// --cast sends a cast; --three sends three arguments; --module names the module (default viewer_message). Prints one line: the outcome (`reply HEX`, or what dial said),
// then the sender's peer id in hex.
import Foundation
import TempusClient

func fail(_ s: String) -> Never { FileHandle.standardError.write((s + "\n").data(using: .utf8)!); exit(2) }

var args = Array(CommandLine.arguments.dropFirst())
let cast = args.contains("--cast"), three = args.contains("--three")
let module = args.first { $0.hasPrefix("--module=") }.map { String($0.dropFirst(9)) } ?? "viewer_message"
args.removeAll { $0.hasPrefix("--") }
guard args.count == 4, let s = UInt8(args[1]) else { fail("usage: test-sender ADDR SEED TOPIC BODY [--cast] [--three]") }

do {
    let producer = try SigningKey(seed: (0..<32).map { UInt8($0) })      // TEST ONLY: BEES's fixed test producer
    let seed = [UInt8](repeating: s, count: 32)
    let key = try SigningKey(seed: seed)
    let payload = try tokenPayload(kid: Array("k1".utf8), sub: key.pub, typ: "tempus_edge", nbf: 1767225600, exp: 2429913600)
    let identity = try Identity(seed: seed, token: try producer.sign(payload) + payload)
    let verifier = Verifier(producerPub: producer.pub, kid: Array("k1".utf8), clock: { Int64(Date().timeIntervalSince1970) },
                            skew: 10, whitelist: [])
    var terms: [Term] = [.binary(Array(args[2].utf8)), .binary(Array(args[3].utf8))]
    if three { terms.append(.binary([])) }
    let reqId = Array("m1".utf8)
    let frame = try callFrame(kind: cast ? "cast" : "call", reqId: reqId, module: module, function: "deliver", terms: terms)
    let out = dial(args[0], identity: identity, verifier: verifier, request: frame, timeout: 5, advertise: "127.0.0.1:1")
    let id = sha512(key.pub).map { String(format: "%02x", $0) }.joined()
    if case .other(kind: "result", fields: let f)? = out.frame, f["req_id"] == .binary(reqId), case .binary(let v)? = f["value"] {
        print("reply \(v.map { String(format: "%02x", $0) }.joined()) \(id)")
    } else {
        print("\(out.what) \(id) \(out.stage) \(out.reason)")
    }
} catch {
    fail("could not send: \(error)")
}
