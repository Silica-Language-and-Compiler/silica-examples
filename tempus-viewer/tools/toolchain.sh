#!/bin/sh
# What every build of this example builds with: the latest published release of the Silica compiler, of Project BEES
# and of PQC_encrypt (requirement 2.9: always the latest release; no version is pinned). Sourced by a build script,
# never run alone. It needs the silica command line (https://github.com/Silica-Language-and-Compiler/silica-cli), on
# PATH or in ~/.silica/bin: BEES itself takes the compiler, the standard library and PQC_encrypt through it.
#
#   Silica        `silica update` moves the compiler and the standard library sources (~/.silica/bin/silica-compiler,
#                 ~/.silica/stdlib) to the latest release.
#   BEES          a clone of project-bees in tempus-viewer/.deps/project-bees, checked out at the tag of its latest
#                 release (looked up on GitHub at every build). The release's zip holds only BEES's Silica sources; the
#                 tools, the native code and the Swift library this example also uses are in the repository, so the
#                 repository at the release's tag is what is used.
#   PQC_encrypt   BEES's `make ext` installs the latest release into the clone's ext/PQC_encrypt, with `silica install`,
#                 which checks the zip against the release's published SHA-256.
#
# Before sourcing, the caller may set:
#   BEES_RELEASE       a release tag of project-bees (vX.Y.Z) to use instead of the latest.
#   BEES_ROOT          a project-bees checkout to use as it stands (for BEES work not yet released). Nothing is checked
#                      out in it and PQC_encrypt is not moved: it must hold ext/PQC_encrypt already (`make ext` there).
#   SILICA_COMPILER    a compiler binary to use instead; SILICA_STDLIB must then name the standard library sources of
#                      the same release. `silica update` is not run.
#   TOOLCHAIN_OFFLINE  1: ask the network nothing. Whatever an earlier build installed is used.
# Afterwards SILICA_COMPILER, SILICA_STDLIB and BEES_ROOT are set and exported, or the script has exited.
tv_tools=$(cd "$(dirname "$0")" && pwd)
while [ ! -f "$tv_tools/tools/toolchain.sh" ]; do
    [ "$tv_tools" != / ] || { echo "toolchain.sh: tempus-viewer was not found above $0"; exit 2; }
    tv_tools=$(dirname "$tv_tools")
done
TEMPUS_VIEWER=$tv_tools
: "${SILICA_HOME:=$HOME/.silica}"
offline=${TOOLCHAIN_OFFLINE:-0}
silica_cli=$(command -v silica 2>/dev/null || true)
[ -n "$silica_cli" ] || silica_cli="$SILICA_HOME/bin/silica"
[ -x "$silica_cli" ] || { echo "the silica command line was not found (on PATH or in $SILICA_HOME/bin): install it, see the README of silica-examples"; exit 2; }
case ":$PATH:" in *":$(dirname "$silica_cli"):"*) ;; *) PATH="$(dirname "$silica_cli"):$PATH"; export PATH ;; esac

# ---- Silica
if [ -z "${SILICA_COMPILER:-}" ]; then
    if [ "$offline" != 1 ]; then
        "$silica_cli" update > "$TEMPUS_VIEWER/.silica_update.log" 2>&1 \
            || { cat "$TEMPUS_VIEWER/.silica_update.log"; rm -f "$TEMPUS_VIEWER/.silica_update.log"; echo "silica update failed (TOOLCHAIN_OFFLINE=1 builds with what is installed)"; exit 2; }
        rm -f "$TEMPUS_VIEWER/.silica_update.log"
    fi
    SILICA_COMPILER="$SILICA_HOME/bin/silica-compiler"
    : "${SILICA_STDLIB:=$SILICA_HOME/stdlib}"
    echo "Silica release $(cat "$SILICA_HOME/stdlib.release" 2>/dev/null || echo '?'), compiler $(readlink "$SILICA_COMPILER" 2>/dev/null || echo "$SILICA_COMPILER")"
else
    : "${SILICA_STDLIB:?SILICA_COMPILER is set: set SILICA_STDLIB to the standard library sources of the same release}"
    echo "Silica compiler $SILICA_COMPILER (given), standard library $SILICA_STDLIB"
fi
[ -x "$SILICA_COMPILER" ] || { echo "no compiler at $SILICA_COMPILER"; exit 2; }
[ -f "$SILICA_STDLIB/Supervisor.silica" ] || { echo "no standard library sources at $SILICA_STDLIB"; exit 2; }

# ---- BEES and PQC_encrypt
bees_repo=Silica-Language-and-Compiler/project-bees
if [ -n "${BEES_ROOT:-}" ]; then
    [ -d "$BEES_ROOT/example_tempus_clients/swift" ] || { echo "no project-bees checkout at $BEES_ROOT"; exit 2; }
    BEES_ROOT=$(cd "$BEES_ROOT" && pwd)
    echo "BEES at $BEES_ROOT (given): $(git -C "$BEES_ROOT" describe --tags --always 2>/dev/null || echo '?')"
    python3 "$BEES_ROOT/tools/bees_pqc.py" check || { echo "run 'make ext' in $BEES_ROOT"; exit 2; }
else
    BEES_ROOT="$TEMPUS_VIEWER/.deps/project-bees"
    mkdir -p "$TEMPUS_VIEWER/.deps"
    if [ "$offline" != 1 ]; then
        if [ -z "${BEES_RELEASE:-}" ]; then
            BEES_RELEASE=$(curl -fsSL "https://api.github.com/repos/$bees_repo/releases/latest" | python3 -c 'import json,sys; print(json.load(sys.stdin)["tag_name"])') \
                || { echo "could not look up the latest release of project-bees; set BEES_RELEASE"; exit 2; }
        fi
        [ -d "$BEES_ROOT/.git" ] || git clone -q "https://github.com/$bees_repo" "$BEES_ROOT"
        git -C "$BEES_ROOT" rev-parse -q --verify "refs/tags/$BEES_RELEASE" > /dev/null || git -C "$BEES_ROOT" fetch -q origin --tags
        # the clone is this example's own: `make ext` writes the PQC_encrypt release into its silica.bom, so -f
        git -C "$BEES_ROOT" checkout -q -f "refs/tags/$BEES_RELEASE" || { echo "project-bees has no release $BEES_RELEASE"; exit 2; }
        make --no-print-directory -C "$BEES_ROOT" ext || { echo "PQC_encrypt could not be installed"; exit 2; }
    fi
    [ -d "$BEES_ROOT/.git" ] || { echo "no project-bees clone at $BEES_ROOT yet: build once without TOOLCHAIN_OFFLINE"; exit 2; }
    python3 "$BEES_ROOT/tools/bees_pqc.py" check || exit 2
    echo "BEES release $(git -C "$BEES_ROOT" describe --tags --always) at $BEES_ROOT"
fi
echo "PQC_encrypt: $(sed -n 's/^PQC_encrypt *= *"\(.*\)"/\1/p' "$BEES_ROOT/silica.bom")"
export SILICA_COMPILER SILICA_STDLIB BEES_ROOT
