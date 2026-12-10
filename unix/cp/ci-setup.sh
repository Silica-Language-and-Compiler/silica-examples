#!/usr/bin/env bash
# CI setup for unix/cp. .github/scripts/run-examples.sh runs it from the repository root before
# `silica build unix/cp`, because the build needs four extensions in unix/cp/ext.
#
# SILICA_FS_ZIP=<zip>, SILICA_PATH_ZIP, SILICA_PROCESS_ZIP and SILICA_IO_ZIP install those zips
# instead of the releases, to try a local build of an extension (its tools/package.sh writes
# dist/<name>.zip).
set -euo pipefail

cd unix/cp
if [ -n "${SILICA_FS_ZIP:-}" ]; then
  silica install "$SILICA_FS_ZIP"
else
  silica install fs -v v0.1.0
fi
if [ -n "${SILICA_PATH_ZIP:-}" ]; then
  silica install "$SILICA_PATH_ZIP"
else
  silica install path -v v0.3.0   # the first release with :stat
fi
if [ -n "${SILICA_PROCESS_ZIP:-}" ]; then
  silica install "$SILICA_PROCESS_ZIP"
else
  silica install process -v v0.1.0
fi
if [ -n "${SILICA_IO_ZIP:-}" ]; then
  silica install "$SILICA_IO_ZIP"
else
  silica install io -v v0.1.0
fi
