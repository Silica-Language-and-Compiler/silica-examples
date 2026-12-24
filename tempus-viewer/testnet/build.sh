#!/bin/sh
# Builds the test network from a clean state: the content, data and authority nodes, the bridge, the sentinel and the
# edges and the reply check, each in its own directory under nodes/, then the messenger, and then makes every node's
# identity (nodes/provision.py). Nothing is pinned: every build uses the latest release of the Silica compiler, of
# Project BEES and of PQC_encrypt (tools/toolchain.sh, which says how to choose another: BEES_RELEASE, BEES_ROOT,
# SILICA_COMPILER, TOOLCHAIN_OFFLINE).
#
#   testnet/build.sh              everything
#   testnet/build.sh NODE...      only these leaves (content data authority bridge tempus replycheck messenger), then the
#                                 identities again: a program built afresh cannot open the key store an earlier build made
#
#   OPENSSL_PREFIX    OpenSSL 4.1 or later, for the messenger (BEES's Swift library) and for the producer's test key.
#                     Default: /opt/homebrew/opt/openssl. The Silica nodes need no OpenSSL: their cryptography is PQC_encrypt's.
# The network must not be running (network.sh stop): a node's program is replaced, and its identity made again.
set -eu
t0=$(date +%s)
here=$(cd "$(dirname "$0")" && pwd)
. "$here/../tools/toolchain.sh"
for n in authority content data sentinel edge1 edge2 edge3 bridge messenger; do
    if [ -f "$here/run/$n.pid" ] && kill -0 "$(cat "$here/run/$n.pid")" 2>/dev/null; then echo "the test network is running: testnet/network.sh stop first"; exit 2; fi
done
leaves=${*:-content data authority bridge tempus replycheck messenger}
for leaf in $leaves; do
    start=$(date +%s)
    case "$leaf" in
        messenger)
            # the messenger (TEST ONLY, nodes/messenger): an edge on BEES's Swift library
            : "${OPENSSL_PREFIX:=/opt/homebrew/opt/openssl}"
            swift build --package-path "$here/nodes/messenger" -c release --disable-sandbox \
                -Xcc -I"$OPENSSL_PREFIX/include" -Xlinker -L"$OPENSSL_PREFIX/lib"
            cp "$(swift build --package-path "$here/nodes/messenger" -c release --show-bin-path)/messenger" "$here/nodes/messenger/messenger" ;;
        content|data|authority|bridge|tempus|replycheck)
            make -C "$here/nodes/$leaf" clean-generated SILICA_COMPILER="$SILICA_COMPILER"
            make -C "$here/nodes/$leaf" build SILICA_COMPILER="$SILICA_COMPILER" ;;
        *) echo "no such leaf: $leaf"; exit 2 ;;
    esac
    echo "[build.sh] $leaf: $(( $(date +%s) - start )) s"
done
# every node's identity, its token and its arguments, and the network file (TEST ONLY)
python3 "$here/nodes/provision.py"
echo "[build.sh] total: $(( $(date +%s) - t0 )) s"
