#!/usr/bin/env bash
# CI setup for unix/chmod. .github/scripts/run-examples.sh runs it from the repository root
# before `silica build unix/chmod`, because the build needs the fs, path, process and io
# extensions in unix/chmod/ext.
#
# SILICA_FS_ZIP, SILICA_PATH_ZIP, SILICA_PROCESS_ZIP and SILICA_IO_ZIP name zips to install
# instead of the releases, to try local builds (each extension's tools/package.sh writes one
# into its dist/).
set -euo pipefail

cd unix/chmod
if [ -n "${SILICA_FS_ZIP:-}" ]; then
  silica install "$SILICA_FS_ZIP"
else
  silica install fs -v v0.1.0
fi
if [ -n "${SILICA_PATH_ZIP:-}" ]; then
  silica install "$SILICA_PATH_ZIP"
else
  silica install path -v v0.3.0   # the first release with :stat_both and :list_kinds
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
