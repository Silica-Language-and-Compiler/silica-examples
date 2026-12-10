#!/usr/bin/env bash
# CI setup for unix/mv. .github/scripts/run-examples.sh runs it from the repository root before
# `silica build unix/mv`, because the build needs four extensions in unix/mv/ext.
#
# SILICA_FS_ZIP, SILICA_PATH_ZIP, SILICA_PROCESS_ZIP and SILICA_IO_ZIP name zips to install
# instead of the releases, to try a local build of an extension.
set -euo pipefail

# get <extension> <version> <zip or "">
get() {
  if [ -n "$3" ]; then silica install "$3"; else silica install "$1" -v "$2"; fi
}

cd unix/mv
get fs v0.1.0 "${SILICA_FS_ZIP:-}"
get path v0.3.0 "${SILICA_PATH_ZIP:-}"
get process v0.1.0 "${SILICA_PROCESS_ZIP:-}"
get io v0.1.0 "${SILICA_IO_ZIP:-}"
