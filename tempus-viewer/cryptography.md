# Cryptography in the TEMPUS viewer

**Status: written 2026-12-04, describing this repository after `d3bbfec` (message receiving wired) with BEES `main` at `2d2b81a`.** This page lists every
cryptographic algorithm, protocol, key, token and certificate that this repository uses, where, and with what
parameters. It is the readable view of the machine-readable cryptographic bill of materials (CBOM),
[`cbom.cdx.json`](cbom.cdx.json) (CycloneDX 1.6).

- **Facts only.** This page and the CBOM record what the viewer does. Whether an item meets a given standard is kept
  elsewhere.
- **The viewer implements no cryptography.** All of it comes from BEES's Swift library (`TempusClient`, `TempusNode`)
  over OpenSSL, from macOS (Keychain, `codesign`), or from the `openssl` command in one development tool. The viewer
  chooses no TLS parameter. BEES's own CBOM (`project-bees/contract/cbom.cdx.json`) records the library's side.
- **Keep it in step.** A change to any item below updates this page and `cbom.cdx.json` in the same commit.

## 1. Libraries and tools

| Item | Version | Used for | Source |
|---|---|---|---|
| BEES Swift library | `main` 2d2b81a, used in place from `BEES_ROOT` | TLS, admission, tokens, gossip, the message listener | `viewer/app/Package.swift` |
| OpenSSL | 4.1 or later; 4.1.0 (Homebrew) on the development machine | Under the BEES library; the `openssl` command in `tools/make_signing_cert.sh` | `viewer/build.sh` (refuses a version older than 4.1) |
| Security.framework | macOS 26 | The Keychain item that holds each network's seed | `Networks.swift:24` |
| `codesign` | macOS | Signing the application bundle | `viewer/build.sh` |

## 2. Protocol: TLS 1.3, TEMPUS profile

Every connection the viewer makes or accepts uses it: bridge requests and messages sent (`dial`; a message names the recipient with `expect`, 18.1.2), gossip and messages received (`TempusNode`).
The BEES library sets all of it (`TempusClient/Connection.swift` lines 50 to 55).

| | |
|---|---|
| ALPN | `tempus/1` |
| Version | TLS 1.3 only |
| Key exchange group | `X25519MLKEM768` only (X25519 with ML-KEM-768) |
| Cipher suites | `TLS_AES_256_GCM_SHA384`, `TLS_CHACHA20_POLY1305_SHA256` |
| Signature algorithm | `ed25519` |
| Client certificate | Required (mutual TLS) |
| Peer trust | The peer's producer token and proof of possession. Bridges and sentinels are also pinned by the SHA-512 of their certificate's DER, taken from the network file. |

## 3. Algorithms

| Algorithm | Parameters | Where it is used | Source |
|---|---|---|---|
| X25519MLKEM768 | Hybrid; ML-KEM-768 is FIPS 203, parameter set 768 | TLS key exchange | BEES `Connection.swift:53` |
| AES-256-GCM | 256-bit key | TLS records | BEES `Connection.swift:52` |
| ChaCha20-Poly1305 | 256-bit key | TLS records | BEES `Connection.swift:52` |
| SHA-256 | | ChaCha20 suite key schedule; the development signing certificate's signature; the bundle's code-signing hashes | BEES `Connection.swift:52`; `make_signing_cert.sh:36`; `build.sh` |
| SHA-384 | | AES-256-GCM suite key schedule | BEES `Connection.swift:52` |
| SHA-512 | | Peer ids, certificate pins, key fingerprints | `Requests.swift:111`; `Sending.swift:35`; `Networks.swift:69` |
| Ed25519 | | Network keys, TLS certificates and signatures, passes, proof of possession | `Networks.swift:136, 155`; `Requests.swift:110`; `Sending.swift:34`; `Gossip.swift` |
| OpenSSL CSPRNG (`RAND_bytes`) | | Network key seeds, proof-of-possession nonces | `Networks.swift:135`; BEES `Crypto.swift:27` |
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
| Network key | Ed25519 | 32-byte seed | One per network, made when the network file is imported. Kept in the Keychain as a generic password item: service is the bundle identifier, account is the network id. Readable only while the Mac is unlocked and only on this Mac (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`), never synchronized (`kSecAttrSynchronizable` false); items made before 2026-12-04 keep the system defaults until the network is added again. The seed never goes to the Silica core. | `Networks.swift:27, 135` |
| Network key, test storage | | | TEST ONLY: with `VIEWER_TEST_KEYS=dir` the seed is a plain file `dir/NETWORK.seed` | `Requests.swift:21` |
| Peer id | SHA-512 of a 32-byte public key | 64 bytes | Identifies a peer. A message's sender is its peer id. | `network-file/v1.md` section 6 |
| Key fingerprint | First 16 bytes of SHA-512 | 16 bytes | Shown as 32 hex characters in groups of four. Equal to the first half of the peer id. | `Networks.swift:67`; `Messages.swift` (`senderFingerprint`) |
| Certificate pin | SHA-512 of a certificate's DER | 64 bytes | Bridges and sentinels from the network file: the `Verifier` whitelist, and the DER for `TempusConfig.whitelist` | `Requests.swift:111`; `Sending.swift:35`; `network-file/v1.md:74` |
| Pass (token) | Ed25519 signature by the network's producer | 64-byte signature, then the ETF payload `#{kid, sub, typ, nbf, exp}` | One `tempus_edge` token per network, for bridge requests and gossip. On import the host checks the signature and the core checks `kid`, `sub`, `typ`, `nbf` and `exp`. Peers' tokens are checked with a clock skew of 10 s. Stored with the viewer's state in Application Support, not in the Keychain. | `Networks.swift:155`; `Requests.swift:113`; `Sending.swift:36`; `network-file/v1.md` section 7 |
| Producer key | Ed25519 public key | 32 bytes, named by `kid` | From the network file | `network-file/v1.md:64` |
| Proof of possession | Ed25519 signature over `nonce ‖ token` | 32-byte nonces | Every connection | BEES `Connection.swift:309` |

## 5. Certificates

| Certificate | Key and signature | Validity | Handling | Source |
|---|---|---|---|---|
| Viewer TEMPUS certificate | Ed25519, self-signed over the network key; X.509 v3, no extensions | 2026-01-01 to 2046-01-01 (library default); peers do not check dates | Made in memory for each use, never stored. CN `bees tempus example client` for requests and messages sent, `tempus-viewer` for gossip. Serial 1. | `Requests.swift:110`; `Sending.swift:34`; `Gossip.swift`; BEES `Crypto.swift:171` |
| TEMPUS Viewer Development | RSA-2048, sha256WithRSAEncryption, self-signed; codeSigning extended key usage | 3650 days | Development only, in the login Keychain, usable by `/usr/bin/codesign`. When it is missing, `build.sh` signs ad hoc. A shipped viewer needs a Developer ID (OI-12). | `tools/make_signing_cert.sh:36, 45`; `viewer/build.sh` |

## 6. Test only

None of these items is in the viewer's build.

- `tools/test-pass` signs passes with BEES's fixed test producer seed (bytes 00 to 1f, `kid` `k1`). The passes are
  `tempus_edge` tokens, valid 2026-01-01 to 2047-01-01 (`main.swift:32, 35`).
- `viewer/test/sender` (used by `viewer/test/test_flows.py`) is an edge that sends the viewer a message. It signs its own
  pass with the same test producer seed (`main.swift:22, 25`), and its Ed25519 seed is 32 bytes of one chosen value, so
  a test can send as the same or another peer (`main.swift:23`).
- The test network's `messenger` is an edge with the fixed seed 32 bytes of `0x4d` and a pass it signs with the same
  test producer seed (`testnet/nodes/messenger/Sources/messenger/main.swift:76, 77, 80`).
- The test network uses BEES's test certificates from the BEES checkout: `trials/n4_trust_tls/certs` for TRUST and
  `trials/t5_tempus_tls/certs` for TEMPUS (`testnet/nodes/common.mk:21, 22`). It also uses BEES's fourteen test tokens,
  re-dated to 2026 to 2047 (`testnet/nodes/tempus_ids.py`). Its nodes talk to each other over TRUST mutual TLS on loopback.
- The OI-12 spike (`spikes/oi-12`) used CryptoKit, `SecRandomCopyBytes` and a Keychain item with
  `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`. It is not part of the product.
