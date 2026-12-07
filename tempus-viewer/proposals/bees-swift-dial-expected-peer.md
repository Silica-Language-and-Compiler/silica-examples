# Design: check the callee before sending (BEES Swift library)

Status: implemented in BEES `main` (a632ec2, PR #10; merged as 0ded3df), and used by the viewer since 2026-12-04
(`viewer/app/Sources/TempusViewer/Sending.swift`, requirement 18.1.2). Every library got the change (Swift, Rust, Python,
Kotlin, C#, Silica). Proposed 2026-12-04 against BEES `main` 2d2b81a.
Scope: the Swift TEMPUS library (`example_tempus_clients/swift`), modules `TempusClient` and `TempusNode`. The other
libraries (Rust, Python, Kotlin, C#, Silica) get the same change so that all of them behave alike (section "Other libraries").

## Summary

Let the caller say which peer it means to reach, and close the connection before sending the request when the admitted
peer is a different one. `dial` gains an optional `expect:` peer id. `TempusNode.call(store:callee:request:_:)`
checks against `callee.id`, which it already holds. The check comes after admission and before the request frame. No
frame, token or admission step changes.

## Background

A TEMPUS peer is named by its peer id, the SHA-512 of its Ed25519 public key. Its address is only where it was last
seen to listen. Admission proves who is on the other end: the advert's key is the TLS certificate's key, its token is
signed by the producer, and the peer holds the private key.

The library offers two ways to send one request to one peer:

| Function | What it does today |
| --- | --- |
| `TempusClient.dial(_:identity:verifier:request:timeout:...)` (`lib/TempusClient/Connection.swift`) | Connects, runs admission, and sends `request` as soon as admission ends. The admitted peer's descriptor is reported only afterwards, in `Outcome.advert`. |
| `TempusNode.call(store:callee:request:_:)` (`lib/TempusNode/Node.swift`, `NodeConnection.dialed`) | Checks the callee's descriptor before dialing, dials `callee.addr`, runs admission, and sends the request. It does not compare the admitted peer's id with `callee.id`. |

## Problem

Both functions send to whoever answers at the address, provided that peer passes admission. Any admitted peer passes.
So when the address is now held by another node, the request goes to that other node:

- a node moved, and another node now listens at its old address;
- a stale descriptor from gossip or an old message;
- a peer of the network that took the address on purpose.

For the TEMPUS viewer this breaks requirement 18.1.2: "After admission the viewer must check that the connected
node's id is the recipient's id, and close without sending if it is not." A message meant for one key would be
delivered to another key. The application cannot fix this afterwards. By the time `Outcome.advert` tells it who
answered, the request is already sent.

## Goals

- A caller that names the peer it means can be sure the request goes to that peer or to no one.
- The check uses the id admission established, never one a frame claims.
- Nothing changes on the wire. Existing callers keep working unchanged.

## Non-goals

- Checking anything but the id. Type, address and token are already judged by admission.
- Gossip's own dials (shuffles and samples to peers of the view). They exchange descriptors with any admitted peer and
  carry no application request. See "Open question".
- Telling the wrong peer why the connection closed. It gets the same silence as any other refusal.

## Design

### `dial`

One new parameter, last, defaulting to nil:

```swift
public func dial(_ addr: String, identity: Identity, verifier: Verifier, request: Bytes, timeout: Double,
                 nonce: Bytes? = nil, shuffleLength: Int = entriesMax, verifyEntries: Bool = true,
                 advertise: String? = nil, expect: Bytes? = nil) -> Outcome
```

`expect` is the peer id the caller means to reach (64 bytes). When it is given, `dial` compares it with the admitted
advert's id after `admit(...)` returns nil and before the request is framed and sent:

```swift
if let out = admit(conn, me: identity, addr: advertised, verifier: verifier, nonce: nonce, certDER: certDER, state: state,
                   shuffleLength: shuffleLength) {
    return out
}
if let expect, state.advert?.id != expect {
    return end(conn, "refused", "advert", state, "not the expected peer")
}
```

- The outcome is `refused` at stage `advert` with the reason `not the expected peer`. Its line is
  `refused at=advert not the expected peer`, in the form of the other refusals. `Outcome.advert` and `Outcome.typ`
  still say who answered, so the caller can report or forget that descriptor.
- `expect` of a length other than 64 is refused before connecting: `unreachable` at `tls`, reason
  `the expected peer id is not 64 bytes`. That is a caller error, so nothing is dialed.
- With `expect` nil, `dial` behaves exactly as today.

### Why after admission and not right after the advert

The advert's id is bound to the TLS key once `checkDescriptor` passes. But the peer has not yet proved it holds the
token's key, and a refusal in the middle of admission would add a new branch to admission. Checking once admission is
complete keeps admission the same at both ends, uses only a fully proven id, and still sends nothing of the request.
The cost is one challenge and one response with a peer that will be dropped.

### `TempusNode.call`

`call` already holds `callee.id`, so it needs no new parameter. The dialed connection compares it with the admitted
peer's id (`peer.id` in `NodeConnection.dialed`) after `admit()` and before `send(request)`:

```swift
if let ended = admit() { return ended }
guard let d = peer else { return .failed("closed", sent: false) }
if let want = expect, d.id != want { return .failed("unexpected_peer", sent: false) }
```

- The connection is told the expected id when the dial starts (`dial(cid, addr, request, count(store))` passes
  `callee.id` for a `.call`, and nil for gossip's dials).
- `done` gets `.closed(why: "not the expected peer", removed: true)`. The callee is removed from the store it was taken
  from, as for any callee that could not be reached or failed admission: the descriptor no longer leads to its key.
- The node writes one line, in the form of its other call lines:
  `call: to <id8> at <addr> d<cid>: not the expected peer (answered by <id8 of the admitted peer>)`.
- Nothing is sent to the wrong peer, and its score is not changed. It passed admission and did nothing wrong.

### What the check means

- Equal ids mean the same Ed25519 key, so the request reaches the key the caller named or no one.
- The compared value is the admitted descriptor's id, which admission checked against SHA-512 of the TLS key. A peer
  cannot pass the check by claiming the id in its advert (a claimed id that is not its key's hash fails admission
  first).
- Peer ids are public, so a plain comparison is fine. No constant-time comparison is needed.

## Compatibility

- **Source:** `expect` defaults to nil, so every existing `dial` call compiles and behaves as before. `call` keeps its
  signature. Its behaviour changes only when the admitted peer differs from the callee, which today silently delivers
  to the wrong peer.
- **Wire:** no frame, token or admission step changes. The peer sees a completed admission and then a close, the same
  as a dialer that sends nothing.
- **Other implementations:** a node built with another library sees nothing new.

## Security

- The check closes a misdelivery: without it, any admitted peer at a stale address receives requests meant for another
  key.
- The wrong peer learns only that someone admitted with it and left. It already learns that much from any dial.

## Alternatives considered

- **Check after sending, using `Outcome.advert`.** Rejected: the request is already delivered.
- **Check right after the advert, before the challenge.** Rejected for now: it changes admission's steps and saves
  little. See "Why after admission".
- **Have `Verifier` take an expected id.** Rejected: `Verifier` judges a network's rules (producer key, types) and is
  shared by many connections. The expected peer belongs to one dial.
- **Leave it to the application.** Rejected: the application cannot act before the request is sent.

## Testing

In `test/tempus-node-tests/main.swift` (and the client tests, where `dial` is tested):

1. `dial` with `expect` equal to the listener's id: the reply comes, as today.
2. `dial` with `expect` of another peer's id: `refused at=advert not the expected peer`, and the listener receives no
   request. The test listener counts requests, and the count stays at zero.
3. `dial` with a 63-byte `expect`: `unreachable at=tls`, and nothing connects.
4. `TempusNode.call` to a descriptor whose `addr` is served by a different node: `.closed(why: "not the expected peer",
   removed: true)`, the callee is gone from the store, the serving node's `Serving.requests` is never called, and the
   node's line names both ids.
5. `TempusNode.call` to the right node: unchanged.

The existing trials must pass unchanged.

## Documentation

- `example_tempus_clients/swift/README.md`: one sentence each for `dial`'s `expect` and for `call`'s check.
- `example_tempus_clients/writing-a-tempus-client.md` and `writing-a-tempus-node.md`: the rule every library follows.
  A caller that names its peer closes after admission, before the request, when the admitted id differs. The outcome
  is `refused at=advert not the expected peer`, or for a node's call `closed`, removed, `not the expected peer`.

## Other libraries

Each library gets the same two changes, with its own spelling, so that every library behaves alike:

| Library | `dial` | the node's call |
| --- | --- | --- |
| Rust | `DialOptions.expect: Option<Vec<u8>>` (`client.rs`) | `node/conn.rs` `dial` checks against the callee's id |
| Python | `dial(..., expect=None)` (`bees_tempus_peer.py`) | `bees_tempus_node.py`'s call |
| Kotlin | `expect: ByteArray? = null` (`Client.kt`) | `Node.kt`'s call |
| C# | `byte[]? expect = null` (`Client.cs`) | `NodeConn.cs`'s call |
| Silica | `tempus_client_dial`'s flags, or a new entry that takes the id (`bees_tempus_client.part`) | the Silica node's call, if it has one |

The outcome texts are the same in every library: `refused at=advert not the expected peer` for a dial, and
`closed`, removed, `not the expected peer` for a node's call.

## Open question

- Should gossip's shuffle and sample dials also drop a peer whose id is not the view entry's? Such a peer is admitted,
  so the exchange is not unsafe, but the view keeps a stale entry. This is left as it is today.
