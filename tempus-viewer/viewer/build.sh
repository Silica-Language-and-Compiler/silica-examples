#!/bin/sh
# Builds the TEMPUS viewer: the Silica core (core/), the C layer (host/) and the SwiftUI host (app/, a Swift package that
# depends on BEES's Swift library in place), then the application bundle.
#
#   viewer/build.sh            core, host and bundle: build/TEMPUS Viewer.app
#   viewer/build.sh core       the core and the C layer only: build/libviewer_core.a
#   viewer/build.sh app        the host and bundle, keeping the core of the last build (when there is one)
#
#   BEES_RELEASE, BEES_ROOT, SILICA_COMPILER, TOOLCHAIN_OFFLINE   see tools/toolchain.sh. Default: the latest release
#                     of Silica (through the silica command line), and the latest release of project-bees, cloned into
#                     tempus-viewer/.deps/, whose example_tempus_clients/swift the host uses (requirement 2.7).
#   SDKROOT           the macOS SDK (default with the Command Line Tools: their newest macOS 26 SDK; see below)
#   OPENSSL_PREFIX    OpenSSL 4.1 or later (default: /opt/homebrew/opt/openssl, as BEES finds it): its libcrypto does all
#                     of the Swift library's cryptography (ML-KEM-1024, ML-DSA-87, AES-256-GCM, SHA-512). No TLS is used.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
what=${1:-all}
. "$here/../tools/toolchain.sh"

# ---- the core (skipped by `build.sh app` when it is already built)
core="$here/build/core"
if [ "$what" = "app" ] && [ -f "$here/build/libviewer_core.a" ]; then echo "core: kept from the last build"; else
rm -rf "$core"
mkdir -p "$core/dangerous_exposure_source/lib" "$core/dangerous_exposure_source/host"
python3 "$here/core/gen.py" "$core"
for u in Supervisor wire_etf; do cp "$SILICA_STDLIB/$u.silica" "$core/"; done
cp "$here/core/host/viewer_host_wrapper.meta" "$core/dangerous_exposure_source/host/"
clang -O2 -Wall -Wextra -mmacosx-version-min=26.0 -I"$here/host/include" -c "$here/host/viewer_host.c" -o "$core/viewer_host.o"
ar rcs "$core/dangerous_exposure_source/lib/libviewer_host.a" "$core/viewer_host.o"
units="dangerous_viewer vw_etf vw_address vw_term vw_files vw_send vw_networks vw_check vw_tabs vw_messages Supervisor wire_etf"
for u in $units; do echo "$u.silica"; done > "$core/silica.config"
t0=$(date +%s)
(cd "$core" && "$SILICA_COMPILER" > compile.log 2>&1) || true
if ! grep -q "Compilation complete" "$core/compile.log"; then
    grep -B1 -A9 "rror" "$core/compile.log" | grep -v "^<!--\|^-->\|errorType\|offset:\|specSection\|SILICA-ERROR" | head -40
    echo "core: compilation failed (whole log: $core/compile.log)"
    exit 1
fi
objs=""
for s in "$core"/*.sams; do
    o="${s%.sams}.o"
    clang -mmacosx-version-min=26.0 -c -x assembler "$s" -o "$o"
    objs="$objs $o"
done
rm -f "$here/build/libviewer_core.a"
# shellcheck disable=SC2086
ar rcs "$here/build/libviewer_core.a" $objs "$core/viewer_host.o"
echo "core: built in $(( $(date +%s) - t0 )) s: $here/build/libviewer_core.a"
fi
[ "$what" = core ] && exit 0

# ---- the host and the bundle
: "${OPENSSL_PREFIX:=/opt/homebrew/opt/openssl}"
[ -d "$BEES_ROOT/example_tempus_clients/swift" ] || { echo "no BEES Swift library under $BEES_ROOT (set BEES_ROOT)"; exit 2; }
[ -f "$OPENSSL_PREFIX/include/openssl/evp.h" ] || { echo "no OpenSSL at $OPENSSL_PREFIX (set OPENSSL_PREFIX)"; exit 2; }
# OpenSSL 4.1 or later (CBOM: lib/openssl): the Swift library needs its ML-KEM-1024 and ML-DSA-87
ossl_v=$(awk '/define OPENSSL_VERSION_MAJOR/ {M=$4} /define OPENSSL_VERSION_MINOR/ {m=$4} END {print M+0, m+0}' "$OPENSSL_PREFIX/include/openssl/opensslv.h")
set -- $ossl_v
[ "$1" -gt 4 ] || { [ "$1" -eq 4 ] && [ "$2" -ge 1 ]; } || { echo "OpenSSL at $OPENSSL_PREFIX is $1.$2; 4.1 or later is needed"; exit 2; }
export BEES_ROOT VIEWER_CORE_LIB="$here/build"
# The Command Line Tools (no Xcode) lack SwiftUI's macro plugin, which the macOS 27 SDK's SwiftUI needs (@State is a
# macro there: "plugin for module 'SwiftUIMacros' not found", found 2026-12-07). With those tools and no SDKROOT given, the
# newest macOS 26 SDK they hold is used instead. Set SDKROOT to choose another.
clt=/Library/Developer/CommandLineTools
if [ -z "${SDKROOT:-}" ] && [ "$(xcode-select -p 2>/dev/null)" = "$clt" ]; then
    sdk=$(ls -d "$clt"/SDKs/MacOSX26.*.sdk 2>/dev/null | sort -V | tail -1)
    if [ -n "$sdk" ]; then export SDKROOT="$sdk"; echo "SDK: $sdk (the Command Line Tools have no SwiftUI macro plugin)"; fi
fi
cp "$here/host/include/viewer_host.h" "$here/app/Sources/CViewerHost/include/viewer_host.h"
# --disable-dead-strip: a dead-stripped link removes part of the Silica core's data and the runtime faults at start
# ("[silica] fault at 0x1", status 70; found 2026-12-02). The OI-27 spike linked with swiftc, which does not dead-strip.
swift build --package-path "$here/app" -c release --disable-dead-strip --disable-sandbox \
    -Xcc -I"$OPENSSL_PREFIX/include" -Xlinker -L"$OPENSSL_PREFIX/lib"
bin=$(swift build --package-path "$here/app" -c release --disable-dead-strip --show-bin-path)
app="$here/build/TEMPUS Viewer.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin/TempusViewer" "$app/Contents/MacOS/TempusViewer"
cp "$here/app/Info.plist" "$app/Contents/Info.plist"
# Signed with the self-signed development identity when it exists (tools/make_signing_cert.sh), so every build has the
# same designated requirement and the Keychain's "Always Allow" lasts across rebuilds; ad hoc otherwise (13.1.7, OI-12).
identity="${VIEWER_SIGN_IDENTITY:-TEMPUS Viewer Development}"
if security find-certificate -c "$identity" > /dev/null 2>&1; then
    codesign --force --sign "$identity" "$app" || { echo "error: could not sign the bundle with \"$identity\""; exit 1; }
else
    echo "note: no \"$identity\" identity (tools/make_signing_cert.sh makes one); signing ad hoc"
    codesign --force --sign - "$app" > /dev/null 2>&1 || echo "warning: could not sign the bundle"
fi
echo "built $app"
