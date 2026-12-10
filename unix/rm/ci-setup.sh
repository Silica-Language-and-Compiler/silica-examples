#!/usr/bin/env bash
# CI setup for unix/rm. .github/scripts/run-examples.sh runs it from the repository root before
# `silica build unix/rm`, because the build needs the fs and io extensions in unix/rm/ext.
#
# SILICA_FS_ZIP=<zip> and SILICA_IO_ZIP=<zip> install those zips instead of the releases, to
# try a local build of an extension (its tools/package.sh writes dist/fs.zip or dist/io.zip).
set -euo pipefail

cd unix/rm
if [ -n "${SILICA_FS_ZIP:-}" ]; then
  silica install "$SILICA_FS_ZIP"
else
  silica install fs -v v0.1.0
fi
if [ -n "${SILICA_IO_ZIP:-}" ]; then
  silica install "$SILICA_IO_ZIP"
else
  silica install io -v v0.1.0
fi
