# Cryptography in the TEMPUS viewer

**Status: written 2026-12-04; rewritten 2026-12-24 for BEES's `tempus/2`, with the latest releases this repository then
built with: Silica v0.1.10, BEES v0.1.20 and PQC_encrypt v0.4.0.** This page lists every
cryptographic algorithm, protocol, key, token and certificate that this repository uses, where, and with what
parameters. It is the readable view of the machine-readable cryptographic bill of materials (CBOM),
[`cbom.cdx.json`](cbom.cdx.json) (CycloneDX 1.6).

- **Facts only.** This page and the CBOM record what the viewer does. Whether an item meets a given standard is kept
  elsewhere.
- **The viewer implements no cryptography.** All of it comes from BEES's Swift library (`TempusClient`, `TempusNode`)
  over OpenSSL's `libcrypto`, from macOS (Keychain, `codesign`), or from the `openssl` command in development and test
  tools. The viewer chooses no parameter. BEES's own CBOM (`project-bees/contract/cbom.cdx.json`) records the library's side.
- **No TLS and no certificate on the network.** Since `tempus/2` (BEES roadmap D60, 2026-12-22) a TEMPUS connection is
  a PQNoise session. There is no classical algorithm, no hybrid, no negotiation and no fallback in it.
- **No version is pinned.** Every build takes the latest release of BEES (`tools/toolchain.sh`), so the library's
  cryptography is that release's. The versions above are the ones this page was checked against.
- **Keep it in step.** A change to any item below updates this page and `cbom.cdx.json` in the same commit.

## 1. Libraries and tools

| Item | Version | Used for | Source |
|---|---|---|---|
| BEES Swift library | The latest BEES release (v0.1.20 when written), used in place from the clone `tools/toolchain.sh` makes (`BEES_ROOT`) | The PQNoise session, admission, tokens, gossip, the message listener | `viewer/app/Package.swift` |
| OpenSSL (`libcrypto`) | 4.1 or later; 4.1.0 (Homebrew) on the development machine | Under the BEES library: ML-KEM-1024, ML-DSA-87, AES-256-GCM, SHA-512, HMAC, random bytes. The `openssl` command in `tools/make_signing_cert.sh` and in the test tools | `viewer/build.sh` (refuses a version older than 4.1) |
| Security.framework | macOS 26 | The Keychain item that holds each network's key | `Networks.swift` (`Keychain`) |
| `codesign` | macOS | Signing the application bundle | `viewer/build.sh` |

## 2. Protocol: PQNoise pqIK, `tempus/2`

Every connection the viewer makes or accepts uses it: bridge requests and messages sent (`dial`), gossip and messages
received (`TempusNode`). The BEES library sets all of it (`TempusClient/PQNoise.swift`, `Connection.swift`).

| | |
|---|---|
| Protocol | `Noise_pqIK_MLKEM1024_AESGCM_SHA512` (Post Quantum Noise over the Noise Protocol Framework), prologue `tempus/2` |
| Key exchange | ML-KEM-1024 only: each side's long-term key and one ephemeral key for each handshake |
| Record protection | AES-256-GCM, one key and one 64-bit counter for each direction |
| Hash and key derivation | SHA-512; Noise's HKDF over HMAC-SHA-512 |
| Authentication | Mutual, by the two long-term keys. The dialer must hold the listener's public key before it dials: only the holder of that key completes the handshake. The listener learns the dialer's key inside the first message |
| Peer trust | The peer's producer token, whose `sub` must be the key the handshake proved. Bridges and sentinels are also pinned by their public keys, taken from the network file |
| What the viewer dials | A bridge, to the bridge's key in the network file. A sentinel, to its key in the network file. A message's recipient, to the key the person gave (requirement 18.1.2): a node that does not hold it gets nothing |

## 3. Algorithms

| Algorithm | Parameters | Where it is used | Source |
|---|---|---|---|
| ML-KEM-1024 | FIPS 203, parameter set 1024 | Every network key, and the key exchange of every connection (long-term and ephemeral keys) | BEES `Crypto.swift` (`IdentityKey`), `PQNoise.swift` |
| ML-DSA-87 | FIPS 204, parameter set 87; context string `tempus/2 token` | Verifying passes: the viewer's own on import, and every peer's at admission. The viewer signs nothing | `Networks.swift` (`checkToken`); BEES `Crypto.swift` (`mldsa87Verify`), `Admission.swift` |
| AES-256-GCM | 256-bit key, 96-bit nonce from a 64-bit counter | Sealing every message of a session | BEES `PQNoise.swift` (`CipherState`) |
| SHA-512 | | The handshake hash; peer ids, pins and key fingerprints | BEES `PQNoise.swift`; `Requests.swift` (`NetConfig.whitelist`); `Networks.swift` (`fingerprint`); `Gossip.swift` |
| HMAC-SHA-512 (Noise's HKDF) | 64-byte outputs | Deriving the session's keys | BEES `PQNoise.swift` |
| SHA-256 | | The development signing certificate's signature; the bundle's code-signing hashes | `make_signing_cert.sh:36`; `build.sh` |
| OpenSSL CSPRNG | | Making network keys and each handshake's ephemeral key and encapsulations | BEES `Crypto.swift` |
| RSA-2048, SHA-256 (PKCS#1 v1.5) | 2048-bit key | Development only: the code-signing certificate and signature | `make_signing_cert.sh:36` |
| pbeWithSHA1And3-KeyTripleDES-CBC | 2048 iterations | Development only: the key inside the temporary PKCS#12 file | `make_signing_cert.sh:40, 42` |
| pbeWithSHA1And40BitRC2-CBC | 2048 iterations | Development only: the certificate inside the PKCS#12 file (`-legacy`) | `make_signing_cert.sh:40` |
| HMAC-SHA1 | 2048 iterations, 16-byte salt | Development only: the PKCS#12 file's MAC | `make_signing_cert.sh:40, 42` |

The PKCS#12 algorithms are those OpenSSL 4.1.0 writes for `-legacy`, checked on the development machine. The Keychain
reads only these older algorithms. The file lives in a temporary directory that is removed when the script exits, and its
password is 16 random bytes from `openssl rand`.

## 4. Keys, tokens and identities

| Item | Algorithm | Size | Lifetime and handling | Source |
|---|---|---|---|---|
| Network key | ML-KEM-1024 | 1568-byte public key; the private key is a PKCS#8 PEM text | One per network, made when the network file is imported. Kept in the Keychain as a generic password item whose data is the key file's text: service is the bundle identifier, account is the network id. Readable only while the Mac is unlocked and only on this Mac (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`), never synchronized (`kSecAttrSynchronizable` false). Deleted when the network is removed. | `Networks.swift` (`Keychain`); `Requests.swift` (`Keys`) |
| Network key, in use | | | **The key is never written to disk.** The BEES library reads and writes an identity key only as a key file, so the viewer gives it a named pipe in place of a file: the key file's text passes between the Keychain and the library through the pipe, in memory. Only the pipe's name exists in the file system, for the moment of the call, in a new directory of mode 0700 under the user's temporary directory. That happens once when the key is made and once in each run of the viewer for each network; the key object is then kept in memory. | `Requests.swift` (`Keys.withPipe`, `Keys.pem(of:)`, `Keys.key(pem:)`) |
| Network key, test storage | | | TEST ONLY: with `VIEWER_TEST_KEYS=dir` the key file's text is kept as a plain file `dir/NETWORK.pem` in place of the Keychain item; it still reaches the library through the pipe | `Requests.swift` (`Keys.testDir`) |
| Peer id | SHA-512 of a 1568-byte public key | 64 bytes | Identifies a peer. A message's sender is its peer id, as admission proved it. | `network-file/v2.md` section 6 |
| Key fingerprint | First 16 bytes of SHA-512 | 16 bytes | Shown as 32 hex characters in groups of four. Equal to the first quarter of the peer id. | `Networks.swift` (`fingerprint`); `Messages.swift` (`senderFingerprint`) |
| Peer pin | A bridge's or sentinel's ML-KEM-1024 public key | 1568 bytes | From the network file: the key a connection to it is dialed to; its SHA-512 in the `Verifier` whitelist, and the key itself in `TempusConfig.whitelist` | `Requests.swift` (`NetConfig.whitelist`); `Gossip.swift`; `network-file/v2.md` section 4 |
| Pass (token) | ML-DSA-87 signature by the network's producer, context string `tempus/2 token` | 4627-byte signature, then the ETF payload `#{kid, sub, typ, nbf, exp}`; 4628 to 6675 bytes | One `tempus_edge` token per network, for bridge requests and gossip. On import the host checks the signature and the core checks `kid`, `sub`, `typ`, `nbf` and `exp`. Peers' tokens are checked with a clock skew of 10 s. Stored with the viewer's state in Application Support, not in the Keychain: it is not secret. | `Networks.swift` (`checkToken`); `network-file/v2.md` section 7 |
| Producer key | ML-DSA-87 public key | 2592 bytes, named by `kid` | From the network file | `network-file/v2.md` section 4 |
| Recipient's key | ML-KEM-1024 public key | 1568 bytes | Given by the person for a message, or taken from the sender's gossiped descriptor for a reply (kept only when its SHA-512 is the sender's peer id) | `Sending.swift`; `Gossip.swift` |

There is no proof of possession apart from the handshake: a peer that completed it holds the key it carried.

## 5. Certificates

The network uses none. One certificate remains, for code signing in development.

| Certificate | Key and signature | Validity | Handling | Source |
|---|---|---|---|---|
| TEMPUS Viewer Development | RSA-2048, sha256WithRSAEncryption, self-signed; codeSigning extended key usage | 3650 days | Development only, in the login Keychain, usable by `/usr/bin/codesign`. When it is missing, `build.sh` signs ad hoc. A shipped viewer needs a Developer ID (OI-12). | `tools/make_signing_cert.sh:36, 45`; `viewer/build.sh` |

## 6. Test only

None of these items is in the viewer's build.

- `tools/test-pass/test_pass.py` signs passes with the test network's producer key, `testnet/keys/producer.pem`, through
  the `openssl` command (`pkeyutl -sign`, ML-DSA-87, context string `tempus/2 token`). The passes are `tempus_edge`
  tokens, valid 2026-01-01 to 2047-01-01.
- The test network's producer is BEES's fixed test producer: the ML-DSA-87 key of seed bytes 00 to 1f, `kid` `k1`
  (`fixture_key(0)` of BEES's Python client). Anyone can make it, so its passes prove nothing.
  `testnet/nodes/provision.py` writes it to `testnet/keys/producer.pem` (mode 0600, ignored by git) and signs every
  node's token with it, through the Python `cryptography` package.
- `viewer/test/sender` (used by `viewer/test/test_flows.py`) is an edge that sends the viewer a message. Each sender is
  an ML-KEM-1024 key file the tool makes (`sender-N.pem`), with a pass from `test_pass.py`.
- The test network's `messenger` is an edge whose identity is the key file `testnet/keys/messenger.pem`, made with
  `openssl genpkey -algorithm ML-KEM-1024` by `provision.py`.
- The test network's Silica nodes take all their cryptography from PQC_encrypt (the latest release; v0.4.0 when
  written), compiled into each node: PQNoise pqKK (`trust/2`) between the bridge and the three TRUST nodes, PQNoise pqIK
  (`tempus/2`) for the bridge's TEMPUS side, the sentinel and the edges, ML-DSA-87 to check tokens, SHA-512 for
  fingerprints and peer ids. Each node's identity is an ML-KEM-1024 key pair that a run of the node's own program makes
  (`new`). PQC_encrypt keeps it in a key store beside the node (`pqc_keys.sildat`) and, on macOS, in the login Keychain.
  `provision.py` takes the old stores away and makes the identities again after every build. The Silica nodes use no
  OpenSSL and no TLS. PQC_encrypt's own CBOM is in its release (`ext/PQC_encrypt/contract/cbom.cdx.json` in the BEES clone).
- The checks of the test network (`testnet/nodes/client`) use BEES's Python client, whose identities are ML-KEM-1024
  keys from fixed seeds.
- The OI-12 spike (`spikes/oi-12`) used CryptoKit, `SecRandomCopyBytes` and a Keychain item with
  `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`. It is not part of the product.
