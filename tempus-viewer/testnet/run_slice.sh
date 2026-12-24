#!/bin/sh
# Runs the first slice: starts the content node and the bridge built by build.sh, has the client call viewer:home/0 through the
# bridge, compares the decoded reply with data/out/replies/home.etf and stops both. BEES_ROOT defaults to the clone the
# builds used (tempus-viewer/.deps/project-bees).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
: "${BEES_ROOT:=$here/../.deps/project-bees}"
[ -d "$BEES_ROOT/example_tempus_clients/python" ] || { echo "no project-bees clone at $BEES_ROOT (testnet/build.sh makes it)"; exit 2; }
export BEES_ROOT
exec python3 "$here/nodes/client/run_slice.py" "$@"
