#!/usr/bin/env bash
# CI check for gpu/housing-prices. .github/scripts/run-examples.sh runs it from the repository
# root after the build. Runs the example and checks that it read the whole file, and that the
# network ends well under what a linear model misses by in the test ($65,630).
set -euo pipefail

out="$(silica run gpu/housing-prices)"
printf '%s\n' "$out"

has() { grep -qF -- "$1" <<< "$out" || { echo "expected: $1" >&2; exit 1; }; }
has "districts: 16347 to train on"
has "           4086 to test on"
has "epoch 2000: "
# The mean's miss depends on the data alone. 115162 with NumPy; GPUs may round differently.
has "always saying the mean price is off by \$11516"

miss="$(sed -n 's/^the network is off by \$\([0-9]*\)$/\1/p' <<< "$out")"
if [ -z "$miss" ] || [ "$miss" -lt 45000 ] || [ "$miss" -gt 55000 ]; then
  echo "the network is off by \$$miss; expected 45000 to 55000" >&2
  exit 1
fi

# The data is found from the example's own folder as well, and gives the same.
same="$(cd gpu/housing-prices && silica run .)"
if [ "$(grep -v '^GPU time' <<< "$same")" != "$(grep -v '^GPU time' <<< "$out")" ]; then
  printf 'run from its own folder it says otherwise:\n%s\n' "$same" >&2
  exit 1
fi
