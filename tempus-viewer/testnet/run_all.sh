#!/bin/sh
# Starts the whole network (network.sh start), calls every published name (and page, image part and mark) through the bridge and
# compares with data/out (nodes/client/run_all.py), checks that each TEMPUS node is up and does its role
# (nodes/client/run_tempus.py), and stops the network again, whatever happened. Needs the builds of build.sh; BEES_ROOT
# defaults to the clone they used (tempus-viewer/.deps/project-bees). With --keep the network is left running (stop it with network.sh stop).
set -u
here=$(cd "$(dirname "$0")" && pwd)
: "${BEES_ROOT:=$here/../.deps/project-bees}"
[ -d "$BEES_ROOT/example_tempus_clients/python" ] || { echo "no project-bees clone at $BEES_ROOT (testnet/build.sh makes it)"; exit 2; }
export BEES_ROOT
keep=0
[ "${1:-}" = "--keep" ] && keep=1
python3 "$here/data/gen.py" --check || exit 1
python3 "$here/data/test_etf.py" | grep -c PASS | sed 's/^/test_etf.py: PASS lines: /'
# the messenger is for the viewer's tests (viewer/test/test_flows.py); these checks are about the Silica nodes alone
export TESTNET_MESSENGER=0
if ! "$here/network.sh" start; then exit 1; fi
if [ "$keep" = 0 ]; then trap '"$here/network.sh" stop' EXIT INT TERM; fi
python3 "$here/nodes/client/run_all.py"
rc1=$?
python3 "$here/nodes/client/run_tempus.py"
rc2=$?
python3 "$here/data/gen.py" --check
rc3=$?
[ "$rc1" = 0 ] && [ "$rc2" = 0 ] && [ "$rc3" = 0 ]
