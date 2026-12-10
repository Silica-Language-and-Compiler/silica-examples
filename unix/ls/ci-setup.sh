#!/usr/bin/env bash
# CI setup for unix/ls. .github/scripts/run-examples.sh runs it from the repository root before
# `silica build unix/ls`, because the build needs the path and io extensions in unix/ls/ext.
#
# SILICA_PATH_ZIP=<zip> and SILICA_IO_ZIP=<zip> install those zips instead of the releases, to
# try a local build of an extension (its tools/package.sh writes dist/path.zip or dist/io.zip).
set -euo pipefail

cd unix/ls
if [ -n "${SILICA_PATH_ZIP:-}" ]; then
  silica install "$SILICA_PATH_ZIP"
else
  silica install path -v v0.2.0   # the first release with :terminal and :utc_offsets
fi
if [ -n "${SILICA_IO_ZIP:-}" ]; then
  silica install "$SILICA_IO_ZIP"
else
  silica install io -v v0.1.0
fi
