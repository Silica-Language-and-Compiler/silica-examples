#!/usr/bin/env bash
# CI check for gpu/linear-regression. .github/scripts/run-examples.sh runs it from the repository
# root after the build. Runs the example and checks that it learns the weights the data was made
# with, and that the loss ends at that of the noise alone (1/12).
set -euo pipefail

out="$(silica run gpu/linear-regression)"
printf '%s\n' "$out"

# near <label> <want> <tolerance>: the last number after "<label>:" is within tolerance of want.
near() {
  awk -v label="$1:" -v want="$2" -v tol="$3" '
    { line = $0; sub(/^ +/, "", line) }
    index(line, label) == 1 { found = 1; got = $NF }
    END {
      if (!found) { print "no " label " line" > "/dev/stderr"; exit 1 }
      d = got - want; if (d < 0) d = -d
      if (d > tol) { print label " " got " is not within " tol " of " want > "/dev/stderr"; exit 1 }
    }' <<< "$out"
}
near "steps" 40 0
near "loss" 0.08333 0.0005
near "weight a" 2.5 0.005
near "weight b" -1.25 0.005
near "weight c" 0.75 0.005
near "intercept" 4.0 0.005
