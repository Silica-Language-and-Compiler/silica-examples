// TEST ONLY (requirement 18.9.4): sends one message to a viewer, as another edge of the test network would: a TRUST
// `call` to viewer_message:deliver with [Topic, Body] on its own admitted tempus/2 connection (proposal section 0).
//
//   test-sender key DIR N
//   test-sender ADDR NET.tempusnet TO.tempuskey DIR N TOPIC BODY [--cast] [--three] [--module=NAME]
//
// A sender is a number N: its identity (an ML-KEM-1024 key) is the key file DIR/sender-N.pem, so a test can send as
// the same or another peer. `key` makes that key when it is not there, writes its public half as the format-2 key file
// DIR/sender-N.tempuskey (network-file/v2.md 5.4), and prints the peer id and the public key in hex. The test then has
// tools/test-pass/test_pass.py sign DIR/sender-N.tempuspass for it with the test network's producer key.
// Sending reads DIR/sender-N.pem and DIR/sender-N.tempuspass, and dials ADDR as the holder of the key in TO.tempuskey
// (a connection is dialed to a key: the viewer's exported key file), and checks the peer's token with the producer key
// and kid of the network file NET.tempusnet (network-file/v2.md 4).
// --cast sends a cast; --three sends three arguments; --module names the module (default viewer_message). Prints one
// line: the outcome (`reply HEX`, or what dial said), then the sender's peer id in hex.
import Foundation
import TempusClient

func fail(_ s: String) -> Never { FileHandle.standardError.write((s + "\n").data(using: .utf8)!); exit(2) }

/// One field of a format-2 file (an ETF map with atom keys).
func field(_ path: String, _ name: String) -> Term? {
    guard let d = FileManager.default.contents(atPath: path), case .map(let m)? = try? etfDecode(Array(d), sizeMax: 65536, profile: .term) else { return nil }
    return m[name]
}

var args = Array(CommandLine.arguments.dropFirst())
let cast = args.contains("--cast"), three = args.contains("--three")
let module = args.first { $0.hasPrefix("--module=") }.map { String($0.dropFirst(9)) } ?? "viewer_message"
args.removeAll { $0.hasPrefix("--") }
let usage = "usage: test-sender key DIR N | test-sender ADDR NET.tempusnet TO.tempuskey DIR N TOPIC BODY [--cast] [--three] [--module=NAME]"

do {
    if args.count == 3, args[0] == "key" {
        let base = args[1] + "/sender-" + args[2]
        let key: IdentityKey
        if FileManager.default.fileExists(atPath: base + ".pem") {
            key = try IdentityKey(pemFile: base + ".pem")
        } else {
            key = try IdentityKey()
            try key.write(pemFile: base + ".pem")
        }
        let file = try etfEncode(.map(["format": .int(2), "kind": .atom("tempus_key"), "network": .binary(Array("bees-test".utf8)),
                                       "key": .binary(key.pub)]), profile: .term)
        guard FileManager.default.createFile(atPath: base + ".tempuskey", contents: Data(file)) else { fail("could not write \(base).tempuskey") }
        print("\(hex(key.peerId)) \(hex(key.pub))")
        exit(0)
    }
    guard args.count == 7 else { fail(usage) }
    let base = args[3] + "/sender-" + args[4]
    guard case .map(let producer)? = field(args[1], "producer"), case .binary(let producerKey)? = producer["key"],
          case .binary(let kid)? = producer["kid"] else { fail("\(args[1]) is not a network file") }
    guard case .binary(let to)? = field(args[2], "key"), to.count == publicKeyBytes else { fail("\(args[2]) is not a key file") }
    guard case .binary(let token)? = field(base + ".tempuspass", "token") else { fail("\(base).tempuspass is not a pass file") }
    let key = try IdentityKey(pemFile: base + ".pem")
    let identity = Identity(key: key, token: token)
    let verifier = Verifier(producerPub: producerKey, kid: kid, clock: { Int64(Date().timeIntervalSince1970) }, skew: 10, whitelist: [])
    var terms: [Term] = [.binary(Array(args[5].utf8)), .binary(Array(args[6].utf8))]
    if three { terms.append(.binary([])) }
    let reqId = Array("m1".utf8)
    let frame = try callFrame(kind: cast ? "cast" : "call", reqId: reqId, module: module, function: "deliver", terms: terms)
    let out = dial(args[0], key: to, identity: identity, verifier: verifier, request: frame, timeout: 5, advertise: "127.0.0.1:1")
    let id = hex(key.peerId)
    if case .other(kind: "result", fields: let f)? = out.frame, f["req_id"] == .binary(reqId), case .binary(let v)? = f["value"] {
        print("reply \(hex(v)) \(id)")
    } else {
        print("\(out.what) \(id) \(out.stage) \(out.reason)")
    }
} catch {
    fail("could not send: \(error)")
}
