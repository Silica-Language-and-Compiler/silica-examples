# Running the TEMPUS viewer

(In `silica-examples/tempus-viewer` since 2026-12-07.)

This guide takes you from a fresh checkout to the viewer showing pages from a local TEMPUS network, and sending and
receiving messages on it. Everything runs on one Mac. The network is a **test network**: its producer key is BEES's
fixed test key, which anyone can make, so its passes prove nothing. It must never be used for anything real.

The builds use the **latest published release** of the Silica compiler, of
[Project BEES](https://github.com/Silica-Language-and-Compiler/project-bees) and of
[PQC_encrypt](https://github.com/Silica-Language-and-Compiler/PQC_encrypt), looked up at every build. No version is
pinned. BEES's networks use post-quantum cryptography only (ML-KEM-1024, ML-DSA-87, AES-256-GCM, SHA-512, through
PQC_encrypt): there is no TLS and no certificate.

## 1. What you need

- A Mac with Apple silicon, running macOS 26 or later.
- Xcode, or Apple's Command Line Tools (Swift 6). With the Command Line Tools alone, `viewer/build.sh` builds against
  their macOS 26 SDK, because they lack the SwiftUI macro plugin that the macOS 27 SDK needs. Keep a macOS 26 SDK
  installed with them (`/Library/Developer/CommandLineTools/SDKs/MacOSX26.*.sdk`), or install Xcode.
- Homebrew's OpenSSL 4.1 or later: `brew install openssl`. The builds look for it in `/opt/homebrew/opt/openssl`.
  Set `OPENSSL_PREFIX` if yours is elsewhere. The viewer's build refuses an older OpenSSL. BEES's Swift library takes
  its cryptography from OpenSSL's `libcrypto`, and the test tools use the `openssl` command. The Silica nodes do not
  use OpenSSL.
- Python 3 with the `cryptography` package, 50.0.2 or later (`pip3 install cryptography`), for the test network's
  producer key and its checks. And git.
- The [`silica` command line](https://github.com/Silica-Language-and-Compiler/silica-cli), installed as the
  [README of this repository](../README.md#install-the-cli) says. The builds get the compiler, the standard library and
  PQC_encrypt through it.
- An internet connection for the builds. Each one runs `silica update`, looks up the latest BEES release on GitHub,
  and clones it into `.deps/project-bees` here (requirement 2.9: always the latest release). Set `TOOLCHAIN_OFFLINE=1`
  to build again with what an earlier build fetched.

Nothing has to sit beside the repository: the BEES the builds use is their own clone, in `tempus-viewer/.deps/`. To
build against a `project-bees` checkout of your own instead (for BEES work not yet released), set `BEES_ROOT` to it; to
build against an older BEES release, set `BEES_RELEASE` to its tag. `tools/toolchain.sh` describes these.

Run every command below from `silica-examples/tempus-viewer/`.

Unlike the other examples in this repository, this one is not built with the `silica` CLI: it is a Swift app with a
Silica core, plus a test network of Silica nodes, so it has its own build scripts. They call the `silica` command line
for the compiler and for PQC_encrypt.

## 2. Build (once, and again after changes)

    tools/make_signing_cert.sh     # once per Mac: a self-signed identity to sign the app
    testnet/build.sh               # the test network (about 20 minutes: PQC_encrypt is compiled into each of its nodes)
    viewer/build.sh                # the viewer (about 5 minutes; the Silica core is most of it)
    swift build -c release --package-path viewer/test/sender --disable-sandbox \
        -Xcc -I/opt/homebrew/opt/openssl/include -Xlinker -L/opt/homebrew/opt/openssl/lib   # optional: the TEST ONLY sender, for the flow tests

What they make:

- `testnet/build.sh` builds every node, then makes each node's identity. A node's identity is a key pair that the
  node's own program makes and PQC_encrypt keeps, in a key store beside the node and in your login Keychain. It also
  writes `testnet/keys/` (the test producer's key, each node's public key, each node's start arguments) and the test
  network file, `testnet/nodes/messenger/bees-test.tempusnet`. Stop the network before you build again:
  the identities are made anew by every build, so after a rebuild import the new network file into the viewer
  (it updates the network) and sign a new pass only if the viewer says it needs one.
- `viewer/build.sh` makes `viewer/build/TEMPUS Viewer.app`.
- `tools/test-pass/test_pass.py` is the TEST ONLY tool that signs a pass for your key. It needs no build.

The signing identity lets the app keep using its Keychain items across rebuilds, so macOS does not ask each time.

## 3. Start the test network

    testnet/network.sh start      # starts every node and prints a table when all are ready
    testnet/network.sh status     # what runs, and on which port
    testnet/network.sh stop       # stops them all

The nodes listen on localhost only:

| Node | Port | What it does |
| --- | --- | --- |
| bridge | 24401 | The address the viewer talks to. It routes requests to the three nodes below. |
| content, data, authority | 24400, 24410, 24420 | The pages and their data, and the marks (look-only or does-something). |
| sentinel | 24430 | Where new nodes join gossip. |
| edge1 to edge3 | 24431 to 24433 | Ordinary edges, for gossip. |
| messenger | 24440 | An edge that greets new edges and receives messages. Use it to try messaging. |

Each node writes its log to `testnet/run/NAME.log`. The messenger's log lists every message it receives.

## 4. Open the viewer and add the network

1. Open the app: `open "viewer/build/TEMPUS Viewer.app"`.
2. **Import the network file.** Choose File > Import Network or Pass… (⌘O), then pick
   `testnet/nodes/messenger/bees-test.tempusnet`. The viewer shows what the file holds and asks you to confirm. Choose
   Add Network. The viewer makes a key for this network and keeps it in your Keychain.
3. **Export your key.** Choose File > Export My Key…, or use the Networks window (Window > Networks, ⌥⌘1), and save
   `bees-test.tempuskey`. It holds only your public key (an ML-KEM-1024 key, 1568 bytes).
4. **Sign a pass for it (TEST ONLY).** On a real network you would send the key file to the network's owner. Here the
   test tool plays the owner:

       tools/test-pass/test_pass.py ~/Downloads/bees-test.tempuskey

   Use the path you saved to. The tool signs with the test producer's key, `testnet/keys/producer.pem`, and writes
   `bees-test.tempuspass` next to the key file.
5. **Import the pass.** Choose File > Import Network or Pass… again and pick the `.tempuspass` file. The Networks window
   now says "Pass valid until …" instead of "Needs a pass".

The viewer holds one network at a time. To start over, remove the network in the Networks window, then import again.

## 5. Browse

Choose File > Open Address… (⌘L), type an address, and press Return. Start with:

    tempus://127.0.0.1:24401/home

From there, follow the links. Some places to try:

| Address | Shows |
| --- | --- |
| `tempus://127.0.0.1:24401/directory` | A list of links to the rest. |
| `tempus://127.0.0.1:24401/gallery` | Images loaded in parts. |
| `tempus://127.0.0.1:24401/search` | A form. |
| `tempus://127.0.0.1:24401/node?a0=n01` | A button that does something (a does-something name runs only when you press it). |
| `tempus://127.0.0.1:24401/events` | A long list in pages. |
| `tempus://127.0.0.1:24401/fail` | What a failed request looks like. |

The usual browser controls work: tabs (⌘T), Back and Forward (⌘[ and ⌘]), Reload (⌘R), Stop (⌘.), Find (⌘F), text
size (⌘+ and ⌘−), and the details panel (View > Show Details, ⌥⌘I), which shows the network, the bridge and your pass.

## 6. Messages

### Receive

1. In the Networks window, turn on **Receive messages** for the network, and tick **edge** under "From". Only edges
   can send to an edge.
2. Within a few seconds the messenger greets you. Open the Messages window (Window > Messages, ⌥⌘2) to read it.

### Send

1. In the Messages window, select the messenger's greeting and choose **Reply**. This fills in the messenger's key.
   A message is sent to a public key: only the holder of that key can complete the connection.
2. If the address is empty, type `127.0.0.1:24440`.
3. Type a topic (1 to 32 bytes) and a body, then choose **Send**. The form shows the messenger's reply, `received`.
   You can also see the message in `testnet/run/messenger.log`.

Try changing one digit of the key: the form says "Not delivered", and the messenger never sees the message.

You can also start a new message with File > New Message…. You then give the key (3136 hexadecimal digits: paste it)
and the address yourself. The messenger's key is the value of `messenger.key` in `testnet/keys/keys.json`.

### Settings

TEMPUS Viewer > Settings (⌘,) > Messages holds the listening port (24481), the advertised address, the messages a
minute from one sender, and how many messages are kept. These values are meant to be changed. Read "Message listening
port and limits" in [README.md](README.md) first: it explains how to change each one and what changing it exposes.

## 7. Stop

Quit the viewer (⌘Q), then run `testnet/network.sh stop`. Messages are kept in memory only, so quitting clears them.
Your network, key and pass stay: the key in the Keychain, the rest in the app's state in Application Support.

## 8. Run the tests (optional)

    testnet/run_all.sh             # the test network's own checks (starts and stops the network)
    python3 viewer/test/test_flows.py   # the built app against the live network (starts it if it is not running); needs the TEST ONLY sender

`test_flows.py` uses its own temporary state and test keys, so it does not touch the network you added by hand. The
other suites are listed in `viewer/README.md`.

## When something goes wrong

| What you see | What to do |
| --- | --- |
| `network.sh start` says the nodes have no identities yet | Run `testnet/build.sh`. It makes them as its last step. |
| A node does not become ready after a rebuild of one node | Run `testnet/build.sh` (with the node's name to build only it): a program built afresh cannot open the key store an earlier build made, so the identities must be made again. |
| The build says the silica command line was not found | Install it (see section 1), or add `~/.silica/bin` to your `PATH`. |
| `start: ... is still there`, or a port is in use | Run `testnet/network.sh stop`, then start again. |
| The viewer says the address belongs to no network you have added | Import the network file (section 4). |
| A page says the network has no valid pass | Import the pass (section 4, steps 3 to 5). |
| "Could not be fetched" everywhere | Is the network running? Check with `testnet/network.sh status`. |
| No greeting arrives | Receiving must be on, and edge ticked. Look in `testnet/run/messenger.log` for `greeted` lines. |
| The viewer cannot listen | Another program uses port 24481. Change the port in Settings. The reason is in Console: process `TempusViewer`, lines starting `viewer: node:`. |
| The build fails with "plugin for module 'SwiftUIMacros' not found" | The Command Line Tools have no macOS 26 SDK. Install Xcode, or set `SDKROOT` to a macOS 26 SDK. |
| `viewer/build.sh` stops at the OpenSSL check | Install OpenSSL 4.1 or later, or set `OPENSSL_PREFIX`. |
| A build cannot reach GitHub | The builds look up the latest releases. Set `TOOLCHAIN_OFFLINE=1` to use what an earlier build fetched. |
