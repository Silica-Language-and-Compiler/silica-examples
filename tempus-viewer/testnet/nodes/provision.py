#!/usr/bin/env python3
"""Makes the test network's identities and tells every node its values: TEST ONLY.

    BEES_ROOT=... provision.py        (testnet/build.sh runs it after every build)

Since BEES's tempus/2 (PQNoise; no TLS and no certificate) a node's identity is an ML-KEM-1024 key pair that a run of the
node's own program makes (`new`) and PQC_encrypt keeps: in a key store in the directory the node runs in, and on macOS in
the Keychain, where an item belongs to the program that made it. So a program built afresh cannot open the store of an
earlier build: this script takes the old stores away and makes every identity again, after every build.

  testnet/keys/producer.pem   the producer's ML-DSA-87 private key (PKCS#8 PEM): BEES's fixed TEST producer (seed 00..1f,
                              the Python client's fixture_key(0)), which anyone can make. It signs every token here, and
                              tools/test-pass signs a person's test pass with it.
  testnet/keys/messenger.pem  the messenger's identity key (an ML-KEM-1024 key file: the Swift library reads a file)
  testnet/keys/keys.json      what is public: for each node its TEMPUS public key and peer id (`key`, `id`) and, for a
                              node with a TRUST side, its TRUST public key and fingerprint (`trust_key`, `fp`); the
                              producer's public key and kid
  testnet/keys/args/NAME      the arguments network.sh starts the node NAME with, one on each line
  nodes/messenger/bees-test.tempusnet   the network file (network_file.py)

Tokens are valid 2026-01-01 to 2047-01-01 and the nodes' clock is fixed at 2026-12-01 (testnet_time.py). The tempus
whitelist of every node holds the peer ids of the sentinel, the bridge and x4 (the bridge-typed client of the checks in
client/run_tempus.py, seed 224)."""
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
TESTNET = os.path.dirname(HERE)
ROOT = os.environ.get("BEES_ROOT") or sys.exit("set BEES_ROOT to the project-bees clone (tempus-viewer/.deps/project-bees)")
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(ROOT, "tools"))
sys.path.insert(0, os.path.join(ROOT, "example_tempus_clients", "python"))
import bees_pqc  # noqa: E402
import bees_tempus_pq as pq  # noqa: E402
import bees_tempus_client as c  # noqa: E402
import testnet_time as tt  # noqa: E402

KEYS = os.path.join(TESTNET, "keys")
STORE = "pqc_keys.sildat"
KID = "k1"
SENTINEL_AT = "127.0.0.1:24430"
# name -> (the directory it runs in, its program, there)
TRUST = {n: ("nodes/" + n, "./dangerous_" + n) for n in ("content", "data", "authority")}
BRIDGE = ("nodes/bridge", "./dangerous_bridge")
TEMPUS = {n: ("nodes/tempus/nodes/" + n, "../../dangerous_" + n) for n in ("sentinel", "edge1", "edge2", "edge3")}
TYP = {"sentinel": "tempus_sentinel", "edge1": "tempus_edge", "edge2": "tempus_edge", "edge3": "tempus_edge",
       "bridge": "tempus_bridge", "messenger": "tempus_edge"}


def path(rel):
    return os.path.join(TESTNET, rel)


def made(got, out, name, what):
    if got is None:
        sys.exit("provision: %s made no %s identity:\n%s" % (name, what, out))
    return got


def producer():
    """BEES's fixed TEST producer, as a key object and as testnet/keys/producer.pem"""
    from cryptography.hazmat.primitives import serialization as s
    key = c.fixture_key(0)
    pem = key.private_bytes(s.Encoding.PEM, s.PrivateFormat.PKCS8, s.NoEncryption())
    p = os.path.join(KEYS, "producer.pem")
    fd = os.open(p, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "wb") as f:
        f.write(pem)
    return key


def messenger_key():
    """the messenger's key file, made once and kept (it is a file, not a store entry); its public key"""
    p = os.path.join(KEYS, "messenger.pem")
    ssl = pq.openssl()
    if not os.path.exists(p):
        subprocess.run([ssl, "genpkey", "-algorithm", "ML-KEM-1024", "-out", p], check=True, stdout=subprocess.DEVNULL,
                       stderr=subprocess.DEVNULL)
        os.chmod(p, 0o600)
    der = subprocess.run([ssl, "pkey", "-in", p, "-pubout", "-outform", "DER"], check=True, stdout=subprocess.PIPE).stdout
    return der[-pq.KEY_BYTES:]                      # SubjectPublicKeyInfo: the key is the bit string at its end


def main():
    os.makedirs(os.path.join(KEYS, "args"), exist_ok=True)
    dirs = [d for d, _p in list(TRUST.values()) + [BRIDGE] + list(TEMPUS.values())]
    for d in dirs:
        os.makedirs(path(d), exist_ok=True)
    problems, _ = bees_pqc.forget([path(os.path.join(d, STORE)) for d in dirs if os.path.exists(path(os.path.join(d, STORE)))])
    for p in problems:
        print("provision: " + p)
    keys, tids = {}, {}
    for n, (d, prog) in TRUST.items():
        tids[n] = made(*pq.provision_trust(os.path.join(path(d), prog), path(d)), n, "TRUST")
    d, prog = BRIDGE
    tids["bridge"] = made(*pq.provision_trust(os.path.join(path(d), prog), path(d), args=("new", "trust")), "bridge", "TRUST")
    keys["bridge"] = made(*pq.provision(os.path.join(path(d), prog), path(d), args=("new", "tempus")), "bridge", "TEMPUS")
    for n, (d, prog) in TEMPUS.items():
        keys[n] = made(*pq.provision(os.path.join(path(d), prog), path(d)), n, "TEMPUS")
    mpub = messenger_key()
    keys["messenger"] = {"handle": "", "key": mpub.hex(), "id": c.peer_id(mpub).hex()}

    signer = producer()
    ppub = c.producer_pub(signer)
    token = {n: c.make_token(signer, KID, bytes.fromhex(keys[n]["key"]), TYP[n], tt.VALID_FROM, tt.VALID_UNTIL) for n in keys}
    x4 = c.fixture_identity(224, "tempus_bridge", tt.VALID_FROM, tt.VALID_UNTIL)
    wl = keys["sentinel"]["id"] + keys["bridge"]["id"] + x4.peer_id.hex()

    def tempus_args(n):
        first = n == "sentinel"
        k = keys[n]
        return [k["handle"], k["key"], k["id"], token[n].hex(), ppub.hex(), wl, "-" if first else SENTINEL_AT,
                "-" if first else keys["sentinel"]["key"], str(tt.CLOCK)]

    args = {n: [tids[n]["handle"], tids[n]["fp"], tids["bridge"]["fp"], tids["bridge"]["key"]] for n in TRUST}
    for n in TEMPUS:
        args[n] = tempus_args(n)
    args["bridge"] = tempus_args("bridge") + ["trust.handle", tids["bridge"]["handle"], "trust.fp", tids["bridge"]["fp"]]
    for n in TRUST:
        args["bridge"] += [n + ".fp", tids[n]["fp"], n + ".key", tids[n]["key"]]
    for n, a in args.items():
        with open(os.path.join(KEYS, "args", n), "w") as f:
            f.write("".join(x + "\n" for x in a))
    with open(os.path.join(KEYS, "messenger.token"), "wb") as f:
        f.write(token["messenger"])
    out = {n: {"key": k["key"], "id": k["id"]} for n, k in keys.items()}
    for n, t in tids.items():
        out.setdefault(n, {}).update({"trust_key": t["key"], "fp": t["fp"]})
    out["producer"] = {"kid": KID, "key": ppub.hex()}
    with open(os.path.join(KEYS, "keys.json"), "w") as f:
        json.dump(out, f, indent=1, sort_keys=True)
        f.write("\n")
    import network_file
    nf = path("nodes/messenger/bees-test.tempusnet")
    with open(nf, "wb") as f:
        f.write(network_file.network_file(out))
    print("provision: %d identities made; wrote %s and %s" % (len(keys) + len(tids), os.path.join(KEYS, "keys.json"), nf))


if __name__ == "__main__":
    main()
