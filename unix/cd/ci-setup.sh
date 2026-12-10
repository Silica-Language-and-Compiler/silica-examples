#!/usr/bin/env bash
# CI setup for unix/cd. .github/scripts/run-examples.sh runs it from the repository root before
# `silica build unix/cd`, because the build needs two extensions in unix/cd/ext.
#
# SILICA_PATH_ZIP=<zip> and SILICA_PROCESS_ZIP=<zip> install those zips instead of the releases,
# to try a local build of an extension (its tools/package.sh writes dist/<name>.zip).
set -euo pipefail

cd unix/cd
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
