#!/usr/bin/env python3
"""TEST ONLY (requirement 4.9): signs a pass for a key file the viewer exported, as the test network's owner would.

    tools/test-pass/test_pass.py KEYFILE [--producer PEM] [--typ tempus_edge]

KEYFILE is a format-2 key file (network-file/v2.md 5.4): #{format => 2, kind => tempus_key, network, key}, the key an
ML-KEM-1024 public key of 1568 bytes. The pass (section 7) is written beside it, with the extension .tempuspass:
#{format => 2, kind => tempus_pass, token}. The token is the producer's ML-DSA-87 signature (4627 bytes, context string
"tempus/2 token") and then its payload, the ETF map #{exp, kid, nbf, sub, typ}: kid "k1", valid 2026-01-01 to
2047-01-01.

The producer is the TEST network's: its private key is the file testnet/keys/producer.pem (ML-DSA-87, PKCS#8 PEM), which
testnet/build.sh writes; --producer names another. The signature is made by the OpenSSL command line (4.1 or later),
found and used as BEES's own trial tool does (tools/bees_tempus_pq.py in the project-bees clone: BEES_ROOT, default
tempus-viewer/.deps/project-bees). Anyone who has that file can sign a pass: it must never be a real network's key."""
import argparse
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
BEES = os.environ.get("BEES_ROOT") or os.path.join(ROOT, ".deps", "project-bees")
sys.path.insert(0, os.path.join(ROOT, "testnet", "data"))
sys.path.insert(0, os.path.join(BEES, "tools"))
from etf import Atom as A, dec, enc  # noqa: E402

KID = "k1"
NBF, EXP = 1767225600, 2429913600          # 2026-01-01 and 2047-01-01, UTC
KEY_BYTES = 1568


def sign(producer_pem, message):
    """the producer's ML-DSA-87 signature of `message`, as tools/bees_tempus_pq.py's Producer.sign makes it"""
    import bees_tempus_pq as pq
    with tempfile.TemporaryDirectory() as d:
        msg, sig = os.path.join(d, "msg.bin"), os.path.join(d, "sig.bin")
        with open(msg, "wb") as f:
            f.write(message)
        r = subprocess.run([pq.openssl(), "pkeyutl", "-sign", "-inkey", producer_pem, "-rawin", "-in", msg, "-out", sig,
                            "-pkeyopt", "context-string:" + pq.CONTEXT], stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
        if r.returncode != 0:
            sys.exit("openssl could not sign with %s: %s" % (producer_pem, r.stderr.decode("utf-8", "replace").strip()))
        with open(sig, "rb") as f:
            s = f.read()
    if len(s) != pq.SIG_BYTES:
        sys.exit("%s is not an ML-DSA-87 key: its signature is %d bytes, not %d" % (producer_pem, len(s), pq.SIG_BYTES))
    return s


def token(producer_pem, sub, typ):
    import bees_tempus_pq as pq
    p = pq.payload(KID, sub, typ, NBF, EXP)
    return sign(producer_pem, p) + p


def main(argv):
    ap = argparse.ArgumentParser(description="TEST ONLY: sign a pass for a .tempuskey file with the test network's producer key")
    ap.add_argument("keyfile")
    ap.add_argument("--producer", default=os.path.join(ROOT, "testnet", "keys", "producer.pem"))
    ap.add_argument("--typ", default="tempus_edge", choices=["tempus_edge", "tempus_bridge", "tempus_sentinel"])
    a = ap.parse_args(argv[1:])
    if not os.path.isdir(os.path.join(BEES, "tools")):
        sys.exit("no project-bees clone at %s: build once (viewer/build.sh or testnet/build.sh), or set BEES_ROOT" % BEES)
    if not os.path.exists(a.producer):
        sys.exit("no producer key at %s: run testnet/build.sh, or give --producer" % a.producer)
    try:
        f = {str(k): v for k, v in dec(open(a.keyfile, "rb").read()).items()}
    except Exception as e:                                # noqa: BLE001
        sys.exit("%s is not a key file: %s" % (a.keyfile, e))
    if f.get("format") != 2 or str(f.get("kind")) != "tempus_key" or not isinstance(f.get("key"), bytes) or len(f["key"]) != KEY_BYTES:
        sys.exit("%s is not a format-2 key file with a key of %d bytes" % (a.keyfile, KEY_BYTES))
    out = os.path.splitext(a.keyfile)[0] + ".tempuspass"
    with open(out, "wb") as o:
        o.write(enc({A("format"): 2, A("kind"): A("tempus_pass"), A("token"): token(a.producer, f["key"], a.typ)}))
    print("wrote %s (TEST ONLY: a %s pass for network %s, valid 2026-01-01 to 2047-01-01)"
          % (out, a.typ, f.get("network", b"?").decode("utf-8", "replace")))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
