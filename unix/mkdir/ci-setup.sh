#!/usr/bin/env bash
# CI setup for unix/mkdir. .github/scripts/run-examples.sh runs it from the repository root
# before `silica build unix/mkdir`, because the build needs the fs and process extensions in
# unix/mkdir/ext.
#
# SILICA_FS_ZIP=<zip> and SILICA_PROCESS_ZIP=<zip> install those zips instead of the releases,
# to try local builds (each extension's tools/package.sh writes one into its dist/).
set -euo pipefail

cd unix/mkdir
if [ -n "${SILICA_FS_ZIP:-}" ]; then
  silica install "$SILICA_FS_ZIP"
else
  silica install fs -v v0.1.0
fi
if [ -n "${SILICA_PROCESS_ZIP:-}" ]; then
  silica install "$SILICA_PROCESS_ZIP"
else
  silica install process -v v0.1.0
fi
