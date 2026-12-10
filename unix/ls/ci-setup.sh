#!/usr/bin/env bash
# CI setup for unix/ls. .github/scripts/run-examples.sh runs it from the repository root before
# `silica build unix/ls`, because the build needs the path extension in unix/ls/ext/path.
#
# SILICA_PATH_ZIP=<zip> installs that zip instead of the release, to try a local build of
# extension-path (its tools/package.sh writes dist/path.zip).
set -euo pipefail

cd unix/ls
if [ -n "${SILICA_PATH_ZIP:-}" ]; then
  silica install "$SILICA_PATH_ZIP"
else
  silica install path -v v0.2.0   # the first release with :terminal and :utc_offsets
fi
