# TEMPUS viewer

A TEMPUS viewer is a native application that a person uses to visit places on TEMPUS networks. It is what a web
browser is to the web, with one large difference: it does not speak HTTP and it does not receive pages. This
folder (`silica-examples/tempus-viewer`) holds the design, the requirements and one implementation of a viewer, for
macOS.

> - **[Running the viewer](RUNNING.md)**: build it, start the local test network, add the network, browse, and send and receive messages.
> - **[Cryptography in the TEMPUS viewer](cryptography.md)**: every algorithm, protocol, key and token the viewer uses, with parameters and source locations.
> - **[Cryptographic bill of materials (CBOM)](cbom.cdx.json)**: the same facts in machine-readable form (CycloneDX 1.6).
> - **[The test network's nodes (PDF)](testnet-nodes.pdf)**: a diagram of the local test network and one page per node, with footnotes on what each node does and is responsible for.

## ⚠️ The test network is deliberately simple: not a production layout

The test network runs one node for each job: one bridge, one sentinel, and one TRUST node each for content, data and
the authority, all on one machine. That keeps it easy to build, run and read. It also makes every one of those nodes a
single point of failure: if the bridge stops, no viewer can reach the network, and if the data node stops, none of the
names it serves can be answered.

Inside each node, Silica's supervised actors already give high uptime: an actor that fails is restarted by its
supervisor, and the rest of the node keeps running. Supervision cannot help when the whole node, or the machine it runs
on, is lost. A production network would add redundancy across nodes to raise uptime beyond what supervision gives
within one node:

- **Several bridges**, so a viewer can turn to another when one is down. The network file already lists bridges and
  sentinels as lists.
- **Several sentinels**, so nodes can still join and gossip when one is unreachable.
- **More than one TRUST node for each set of names**, with the bridges routing to whichever is up.
- **Nodes on separate machines and, ideally, separate sites**, so one hardware, power or network failure does not
  take down every copy.

Status (2026-12-07): phase 1 is built: the viewer visits places on a TEMPUS network, with tabs, history, kept
copies, forms, images and the full window (`viewer/`), against a local test network (`testnet/`). Phase 2, messages,
is under way: sending and receiving are built and checked against the test network's messenger. See
`viewer/README.md`.

## ⚠️ Message listening port and limits: meant to be changed

The values below are the starting values chosen for this application (owner, 2026-12-07). **They are intended to be
changed** by whoever runs or builds the viewer, to suit their machine and network. Read the security notes before
changing them.

### The listening port (default 24481)

While receiving is on, the viewer listens for messages on one TCP port, on every interface of the Mac (`0.0.0.0`).
Other nodes connect to the advertised address, which defaults to the Mac's LAN address and this port.

To change it: **TEMPUS Viewer > Settings > Messages > Listening port**. Type a number from 1 to 65535 and press Return.
The viewer passes the new port to the listener, which restarts on it at once. The old port is closed. If you changed
the advertised address yourself, change its port to match. The advertised address is in the same section; leave it
empty for the default. The starting value for a new install is `default_port()` in
`viewer/core/vw_messages.silica.in`.

### The limits

| Limit | Value | How to change it |
| --- | --- | --- |
| Messages a minute from one sender (the viewer's own rule) | 10 | Settings > Messages |
| Messages kept (in memory only, never on disk) | 1000 | Settings > Messages |
| Calls per peer | 10 per 60 s | `messageServeLimits` in `viewer/app/Sources/TempusViewer/Gossip.swift` |
| Calls in flight per peer | 1 | the same |
| Calls in flight in total | 8 | the same |
| Call timeout | 2 s | the same |
| Misbehaviour score at which BEES stops serving a peer | 5 | the same |
| Peers BEES keeps counts for | 64 | the same |

The first two take effect at once. The others are the bounds BEES's Swift library applies to incoming calls before
the viewer's own rules see them (`ServeLimits`). They are set when the viewer is built: edit the values, then rebuild
with `viewer/build.sh`. BEES refuses to start serving if a value is outside its bounds. The viewer then does not listen, and the reason
is written to the system log (Console, process `TempusViewer`, lines starting `viewer: node:`).

### Security notes

- **Listening exposes the viewer.** Anyone who can reach the port can connect to it. Only a peer that completes the
  PQNoise handshake to the viewer's key and holds a pass signed by the network's producer is admitted. Only an edge may call
  an edge. Any admitted peer may still try to send, and the viewer's rules decide (accepted sender types, blocked keys,
  rate). Receiving is off by default. Turn it on only for a network whose pass holders you are willing to hear from.
- **The advertised address is published.** Gossip gives it to the other nodes of the network, so they learn your LAN
  address and port. It is a claim. The viewer cannot tell whether it is reachable, and does nothing about NAT or a
  closed firewall.
- **Choose a port nothing else uses.** If the port is taken, the viewer cannot listen, and the system log says so (`viewer: node:`). The window does not show this yet. After
  a change, other nodes may still try the old address until gossip carries the new one. A message sent there is not
  delivered, and a node that has since taken that port is refused by the sender's own key check.
- **Raising a limit raises exposure.** Higher rates, more calls in flight, a longer timeout or a larger cap let a
  peer, or many peers, use more of the Mac's memory and time. Messages are kept in memory only, so a larger cap holds
  more in memory. Lowering a limit refuses messages a sender meant you to have. A refused message is closed without a
  reply, and the sender learns only "not delivered".
- **A rate is counted per key.** A network owner who issues many passes can give one sender many keys. The node-wide
  bound (calls in flight in total) is what caps everyone together.
- **A changed build is a different program.** Editing the limits in the source means rebuilding, signing and
  shipping your own build. Keep the change under review like any other source change.

## What a viewer is

TEMPUS is the part of SEMP for nodes that come and go. A viewer is an ordinary peer of such a network. It follows these
rules:

- **It asks a node for commands.** The person gives an address of the form `tempus://host/name?arguments`. The
  viewer sends the request that the address names to the bridge at that host. The bridge answers with one term, a
  list of commands.
- **A command is data, never code.** A command says to show a heading, add an item to a list, fill a table, show an
  image, or send another request. It selects something the viewer already knows how to do. A reply holds no script,
  expression, condition or loop. All logic runs on the nodes. The viewer checks every command against a fixed
  vocabulary and refuses what it does not know.
- **The viewer decides how things look.** A command says what a thing is. The viewer shows it with the controls of the
  machine it runs on, so every network is usable with a keyboard, a screen reader, dark mode and the person's text
  size, with no extra work by the author.
- **A screen can be built from several requests.** A reply may name further requests that fill named regions, so the
  size of one message does not limit what can be shown.
- **Identity is a key and a pass, not a domain and a certificate authority.** A person adds a network by importing a
  file, the viewer makes a key for that network and keeps it in the Keychain, and the network's owner issues a pass for
  that key.
- **Only `tempus://` links exist.** The host is a domain name or an IP address and names one bridge.

## What this implementation is for

This is a viewer for macOS, with a SwiftUI window and a Silica core: a root supervisor, a tree of actors that each have
one job, and `cast` in preference to `call`. A small Swift host owns the window and reaches the Silica program through
FFI.

It has two purposes.

1. **To be a viewer.** A general tool for visiting TEMPUS networks, with tabs, history, tables, images, forms, an
   address bar and a list of the networks the person has added.
2. **To exercise the node code of [Project BEES](https://github.com/Silica-Language-and-Compiler/project-bees).** The viewer is a demanding, real client of what
   BEES builds. Running it against a test network (one bridge, several TRUST nodes and several TEMPUS nodes, built
   with the Silica compiler) uses the bridge, admission, the TRUST call path, the node's limits and scoring, and the
   Swift TEMPUS client library as a person would, and it shows where they fall short. Defects found in the Swift client
   are fixed in BEES, in place. Things the viewer needs that BEES lacks, such as arguments of more than one type in a
   `call` and a way to learn a request's mark before sending it, are reported and built there.

The viewer's own conformance set, a fixed collection of valid and invalid replies with their expected results, is also
a test of any node or server that builds replies.

## Documents

- [TEMPUS-viewer-requirements.md](TEMPUS-viewer-requirements.md): what the viewer must do, as ruled by the owner, with
  the open items listed apart from the requirements. Start here.
- [TEMPUS-viewer-design.md](TEMPUS-viewer-design.md): the first design notes. Each question is numbered BQ-n, with the
  options considered, their costs and a recommendation.

## What is needed to build it

Every build uses the **latest published release** of each of these, looked up when the build runs (requirement 2.9; no
version is pinned; `tools/toolchain.sh`):

- the Silica compiler and its standard library, from the [releases of the Silica repository](https://github.com/Silica-Language-and-Compiler/silica/releases),
  through the [`silica` command line](https://github.com/Silica-Language-and-Compiler/silica-cli);
- [Project BEES](https://github.com/Silica-Language-and-Compiler/project-bees/releases), cloned at the release's tag into `.deps/`;
- [PQC_encrypt](https://github.com/Silica-Language-and-Compiler/PQC_encrypt/releases), which BEES installs for the test network's nodes.

Also the Swift toolchain, and OpenSSL 4.1.0 or later for the Swift host, as
[BEES's requirements page](https://github.com/Silica-Language-and-Compiler/project-bees/blob/main/contract/what-is-required-to-use.md) requires.
Since BEES's `tempus/2` (2026-12-22) the networks use no TLS and no certificate: a connection is a PQNoise session with
ML-KEM-1024, and a pass is signed with ML-DSA-87. This example moved to it on 2026-12-24, with Silica v0.1.10, BEES
v0.1.20 and PQC_encrypt v0.4.0. [RUNNING.md](RUNNING.md) has the steps.

## Where it is going

The first steps are two spikes and a measurement:

1. A SwiftUI application that owns the main thread while the Silica runtime runs beside it, with a click arriving as
   a cast to an actor.
2. A key held in the macOS Keychain that the TLS client certificate can use. (TEMPUS used TLS until BEES's `tempus/2`
   of 2026-12-22. The viewer's key is now an ML-KEM-1024 key, kept in the Keychain as its key file's text.)
3. A command-line program that sends a request to a test bridge, checks the commands and prints what it would show,
   and measures how long requests take.
