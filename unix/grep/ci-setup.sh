#!/usr/bin/env bash
# CI setup for unix/grep. .github/scripts/run-examples.sh runs it from the repository root
# before `silica build unix/grep`, because the build needs three extensions in unix/grep/ext.
#
# SILICA_PATH_ZIP, SILICA_IO_ZIP and SILICA_PROCESS_ZIP install that zip instead of the release,
# to try a local build of an extension (its tools/package.sh writes dist/<name>.zip).
set -euo pipefail

cd unix/grep
if [ -n "${SILICA_PATH_ZIP:-}" ]; then
  silica install "$SILICA_PATH_ZIP"
else
  silica install path -v v0.3.0   # the first release with :list_kinds
fi
if [ -n "${SILICA_IO_ZIP:-}" ]; then
  silica install "$SILICA_IO_ZIP"
else
  silica install io -v v0.1.0
fi
if [ -n "${SILICA_PROCESS_ZIP:-}" ]; then
  silica install "$SILICA_PROCESS_ZIP"
else
  silica install process -v v0.1.0
fi
