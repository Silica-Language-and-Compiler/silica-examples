#!/usr/bin/env bash
# CI check for gpu/mnist. .github/scripts/run-examples.sh runs it from the repository root after
# the build. Downloads the images, runs the example and checks that it learned to read digits.
set -euo pipefail

gpu/mnist/get_data.sh
out="$(silica run gpu/mnist)"
printf '%s\n' "$out"

right="$(sed -n 's/^epoch 8: .* learning, \([0-9.]*\)% in the test$/\1/p' <<< "$out")"
awk -v got="$right" 'BEGIN { exit !(got >= 97 && got < 99) }' || {
  echo "epoch 8 got '$right'% of the test right; expected 97 to 99" >&2
  exit 1
}
grep -q '^guess 7, is 7  *guess 2, is 2  *guess 1, is 1  ' <<< "$out" || { echo "expected 7, 2 and 1" >&2; exit 1; }

# The data is found from the example's own folder as well, and gives the same.
same="$(cd gpu/mnist && silica run .)"
if [ "$(grep -v '^GPU time' <<< "$same")" != "$(grep -v '^GPU time' <<< "$out")" ]; then
  printf 'run from its own folder it says otherwise:\n%s\n' "$same" >&2
  exit 1
fi
