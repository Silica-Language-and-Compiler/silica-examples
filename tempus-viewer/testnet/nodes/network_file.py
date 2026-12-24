#!/usr/bin/env python3
"""Writes the test network's network file (network-file/v2.md section 4): TEST ONLY.

    network_file.py OUT.tempusnet        (from testnet/keys/keys.json, which provision.py writes; it writes this file too)

The producer key and kid are BEES's fixed test producer (the Python client's fixture_key(0)); the bridge (127.0.0.1:24401)
and the sentinel (127.0.0.1:24430) are the test network's, each with the ML-KEM-1024 public key its node made when the
network was built. Anyone can make this file and the producer's key: it is for the test network only and must never be
published as a real network's."""
import json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "data"))
from etf import Atom as A, enc  # noqa: E402


def network_file(keys):
    def peer(name, port):
        return {A("host"): b"127.0.0.1", A("port"): port, A("key"): bytes.fromhex(keys[name]["key"])}
    return enc({
        A("format"): 2,
        A("kind"): A("tempus_network"),
        A("id"): b"bees-test",
        A("label"): "TEMPUS test network".encode(),
        A("producer"): {A("kid"): keys["producer"]["kid"].encode(), A("key"): bytes.fromhex(keys["producer"]["key"])},
        A("bridges"): [peer("bridge", 24401)],
        A("sentinels"): [peer("sentinel", 24430)],
    })


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    keys = json.load(open(os.path.join(HERE, "..", "keys", "keys.json")))
    open(sys.argv[1], "wb").write(network_file(keys))
    print("wrote", sys.argv[1])
