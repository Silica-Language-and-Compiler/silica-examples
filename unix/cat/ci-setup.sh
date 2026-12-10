#!/usr/bin/env bash
# CI setup for unix/cat. .github/scripts/run-examples.sh runs it from the repository root before
# `silica build unix/cat`, because the build needs extension-io in unix/cat/ext/io.
#
# SILICA_IO_ZIP=<zip> installs that zip instead of the release, to try a local build of
# extension-io (its tools/package.sh writes dist/io.zip).
set -euo pipefail

cd unix/cat
if [ -n "${SILICA_IO_ZIP:-}" ]; then
  silica install "$SILICA_IO_ZIP"
else
  silica install io -v v0.1.0
fi
