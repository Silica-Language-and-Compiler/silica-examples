#!/usr/bin/env bash
# CI setup for unix/pwd. .github/scripts/run-examples.sh runs it from the repository root before
# `silica build unix/pwd`, because the build needs the path and process extensions in
# unix/pwd/ext.
#
# SILICA_PATH_ZIP=<zip> and SILICA_PROCESS_ZIP=<zip> install those zips instead of the releases,
# to try local builds (each extension's tools/package.sh writes one into its dist/).
set -euo pipefail

cd unix/pwd
if [ -n "${SILICA_PATH_ZIP:-}" ]; then
  silica install "$SILICA_PATH_ZIP"
else
  silica install path -v v0.3.0   # the first release with :stat_follow
fi
if [ -n "${SILICA_PROCESS_ZIP:-}" ]; then
  silica install "$SILICA_PROCESS_ZIP"
else
  silica install process -v v0.1.0
fi
