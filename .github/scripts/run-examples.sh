#!/usr/bin/env bash
# Builds and runs every example in this repository and checks that each one works.
#
#   .github/scripts/run-examples.sh                      every example
#   .github/scripts/run-examples.sh general/hello-world unix/ls  only these
#
# An example is a folder with a .silica file directly in it: a top-level folder, or a folder
# one level down in a top-level folder that groups examples (unix/ls), so a new example is
# picked up without changing this script or the workflow.
#
# An example that cannot run everywhere has a file named platforms, with the platforms it runs on
# (as `silica version` names them), one to a line; # starts a comment. Elsewhere it is skipped.
#
# For each example:
#
#   0. If the folder has a ci-setup.sh, it runs first, with bash from the repository root, and
#      must exit 0. Add one when the build needs something first. Extensions need none:
#      `silica build` installs those that the example's silica.bom lists.
#   1. `silica build <example>` must succeed.
#   2. If the folder has a ci.sh, it runs with bash from the repository root and must exit 0.
#      Add one when the example needs setup first, never exits on its own (a server), or prints
#      output worth checking. SILICA_EXAMPLE holds the folder name.
#      Without a ci.sh, `silica run <example>` must exit 0 or 2. A `main` that returns an atom
#      exits with that atom's index, and :ok is 2. A runtime failure exits 1, 70 or 71.
#
# A build gets BUILD_TIMEOUT seconds (default 900). A run or ci.sh gets RUN_TIMEOUT seconds
# (default 180). Running out of time is a failure. Each one runs in its own process group,
# and the whole group is killed afterwards, so nothing it started (a server, say) is left running.
#
# Steps 0 and 1 come first for every example, JOBS of them at a time (default 1). The compiler
# uses one core and almost all of the time, so JOBS near the core count cuts the wait; a build
# of an example that uses the larger library modules can take about 4 GB of memory. Step 2 then
# goes one example at a time, in order, since examples may listen on the same port.
#
# `silica build` keeps its output in <example>/.silica-build and reuses what is still valid, so
# a second pass over unchanged examples takes seconds. The workflow caches those folders.
#
# Needs `silica` on PATH. Works with the bash 3.2 that ships with macOS.
set -uo pipefail

BUILD_TIMEOUT="${BUILD_TIMEOUT:-900}"
RUN_TIMEOUT="${RUN_TIMEOUT:-180}"
JOBS="${JOBS:-1}"
case "$JOBS" in ''|*[!0-9]*|0) echo "error: JOBS must be a positive number, not '$JOBS'" >&2; exit 1 ;; esac

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
cd "$root" || exit 1

command -v silica >/dev/null 2>&1 || {
  echo "error: silica is not on PATH; install it from https://github.com/Silica-Language-and-Compiler/silica-cli" >&2
  exit 1
}

on_github=0
[ "${GITHUB_ACTIONS:-}" = true ] && on_github=1

logs="$(mktemp -d "${TMPDIR:-/tmp}/silica-examples.XXXXXX")"
trap 'rm -rf "$logs"' EXIT

# A folder with a .silica file directly in it.
is_example() {
  [ -d "$1" ] && [ -n "$(find "$1" -mindepth 1 -maxdepth 1 -name '*.silica' -print -quit)" ]
}

examples=()
if [ $# -gt 0 ]; then
  for arg in "$@"; do
    arg="${arg%/}"
    is_example "$arg" || { echo "error: $arg is not an example folder (no .silica file in it)" >&2; exit 1; }
    examples+=("$arg")
  done
else
  for dir in */; do
    dir="${dir%/}"
    if is_example "$dir"; then
      examples+=("$dir")
    else
      for sub in "$dir"/*/; do
        sub="${sub%/}"
        is_example "$sub" && examples+=("$sub")
      done
    fi
  done
fi
[ ${#examples[@]} -gt 0 ] || { echo "error: no examples found in $root" >&2; exit 1; }

platform="$(silica version 2>/dev/null | awk '/^platform:/ {print $2}')"

# Whether the example runs on this platform: yes, unless its platforms file leaves it out.
runs_here() {
  [ -f "$1/platforms" ] || return 0
  sed 's/#.*//; s/[[:space:]]//g' "$1/platforms" | grep -qxF -- "$platform"
}

summary_rows=""
wanted=("${examples[@]}")
examples=()
for example in "${wanted[@]}"; do
  if runs_here "$example"; then
    examples+=("$example")
  else
    echo "SKIP  $example does not run on $platform"
    summary_rows="$summary_rows| \`$example\` | ⏭️ not for this platform | |"$'\n'
  fi
done
[ ${#examples[@]} -gt 0 ] || { echo "Nothing to run on $platform."; exit 0; }

# run_limited <seconds> <log> <command...>
# Runs the command in its own process group with its output appended to <log>. When the command
# ends or runs out of time, kills the group. Sets RUN_STATUS, and RUN_TIMED_OUT to 1 or 0.
run_limited() {
  local limit="$1" log="$2"; shift 2
  local marker="$log.timed-out"  # one per example: builds run side by side
  rm -f "$marker"

  set -m  # gives each background job its own process group
  "$@" >> "$log" 2>&1 < /dev/null &
  local pid=$!
  (
    sleep "$limit"
    : > "$marker"
    kill -TERM -- "-$pid" 2>/dev/null
    sleep 5
    kill -KILL -- "-$pid" 2>/dev/null
  ) > /dev/null 2>&1 &
  local watchdog=$!
  set +m

  wait "$pid" 2>/dev/null  # without 2>/dev/null, bash reports a killed job as "Terminated"
  RUN_STATUS=$?
  kill -KILL -- "-$watchdog" 2>/dev/null
  kill -KILL -- "-$pid" 2>/dev/null
  wait "$watchdog" 2>/dev/null

  RUN_TIMED_OUT=0
  [ -f "$marker" ] && RUN_TIMED_OUT=1
  return 0
}

log_of() { printf '%s/%s.log' "$logs" "$(printf '%s' "$1" | tr '/' '_')"; }

# build_example <example>
# Steps 0 and 1. Writes <log>.build: the seconds taken, then what failed (empty when nothing did).
build_example() {
  local example="$1" log start detail=""
  log="$(log_of "$example")"
  start=$SECONDS

  printf '\n===== %s =====\n' "$example" > "$log"
  RUN_STATUS=0 RUN_TIMED_OUT=0
  if [ -f "$example/ci-setup.sh" ]; then
    printf '$ bash %s/ci-setup.sh\n' "$example" >> "$log"
    run_limited "$RUN_TIMEOUT" "$log" env SILICA_EXAMPLE="$example" bash "$example/ci-setup.sh"
  fi
  if [ "$RUN_TIMED_OUT" = 1 ]; then
    detail="ci-setup.sh timed out after ${RUN_TIMEOUT}s"
  elif [ "$RUN_STATUS" != 0 ]; then
    detail="ci-setup.sh failed (exit $RUN_STATUS)"
  else
    printf '$ silica build %s\n' "$example" >> "$log"
    run_limited "$BUILD_TIMEOUT" "$log" silica build "$example"
    if [ "$RUN_TIMED_OUT" = 1 ]; then
      detail="build timed out after ${BUILD_TIMEOUT}s"
    elif [ "$RUN_STATUS" != 0 ]; then
      detail="build failed (exit $RUN_STATUS)"
    fi
  fi
  printf '%s\n%s\n' "$((SECONDS - start))" "$detail" > "$log.build"
  echo "built $example: ${detail:-ok} ($((SECONDS - start))s)"
}

# JOBS workers each take the next example nobody has taken (mkdir is the claim) until none is left.
echo "Building ${#examples[@]} examples, $JOBS at a time"
workers=()
for ((w = 0; w < JOBS && w < ${#examples[@]}; w++)); do
  (
    for i in "${!examples[@]}"; do
      mkdir "$logs/.claim.$i" 2>/dev/null || continue
      build_example "${examples[$i]}"
    done
  ) &
  workers+=($!)
done
wait "${workers[@]}"
echo

failures=()

for example in "${examples[@]}"; do
  log="$(log_of "$example")"
  result="" detail="" build_seconds=0
  { read -r build_seconds; read -r detail; } < "$log.build" || true
  start=$SECONDS

  if [ -n "$detail" ]; then
    result=fail
  elif [ -f "$example/ci.sh" ]; then
    printf '\n$ bash %s/ci.sh\n' "$example" >> "$log"
    run_limited "$RUN_TIMEOUT" "$log" env SILICA_EXAMPLE="$example" bash "$example/ci.sh"
    if [ "$RUN_TIMED_OUT" = 1 ]; then
      result=fail detail="ci.sh timed out after ${RUN_TIMEOUT}s"
    elif [ "$RUN_STATUS" != 0 ]; then
      result=fail detail="ci.sh failed (exit $RUN_STATUS)"
    else
      result=pass detail="ci.sh passed"
    fi
  else
    printf '\n$ silica run %s\n' "$example" >> "$log"
    run_limited "$RUN_TIMEOUT" "$log" silica run "$example"
    if [ "$RUN_TIMED_OUT" = 1 ]; then
      result=fail detail="run timed out after ${RUN_TIMEOUT}s (add a ci.sh if it is not meant to exit)"
    elif [ "$RUN_STATUS" = 0 ] || [ "$RUN_STATUS" = 2 ]; then
      result=pass detail="ran, exit $RUN_STATUS"
    else
      result=fail detail="run failed (exit $RUN_STATUS)"
    fi
  fi
  elapsed="build ${build_seconds}s, check $((SECONDS - start))s"

  if [ "$on_github" = 1 ]; then
    echo "::group::$example: $result, $detail ($elapsed)"
    cat "$log"
    echo "::endgroup::"
    [ "$result" = pass ] || echo "::error title=Example $example failed::$detail"
  else
    printf '%-4s  %-32s %s (%s)\n' "$(echo "$result" | tr '[:lower:]' '[:upper:]')" "$example" "$detail" "$elapsed"
    [ "$result" = pass ] || { cat "$log"; echo; }
  fi

  if [ "$result" = pass ]; then icon="✅"; else icon="❌"; failures+=("$example"); fi
  summary_rows="$summary_rows| \`$example\` | $icon $detail | $elapsed |"$'\n'
done

if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "### Examples on $(silica version 2>/dev/null | awk '/^platform:/ {print $2}')"
    echo
    echo "Compiler: \`$(silica version 2>/dev/null | awk '/^compiler:/ {print $2}' | xargs basename 2>/dev/null)\`"
    echo
    echo "| Example | Result | Time |"
    echo "| ------- | ------ | ---- |"
    printf '%s' "$summary_rows"
  } >> "$GITHUB_STEP_SUMMARY"
fi

echo
passed=$(( ${#examples[@]} - ${#failures[@]} ))
if [ ${#failures[@]} -gt 0 ]; then
  echo "${passed} of ${#examples[@]} examples passed. Failed: ${failures[*]}"
  exit 1
fi
echo "All ${#examples[@]} examples passed."
