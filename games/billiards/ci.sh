#!/usr/bin/env bash
# CI check for games/billiards. .github/scripts/run-examples.sh runs it from the repository root
# after the build. A game waits for players, so this runs its self-test instead: the game opens
# its window, racks, is handed the drags a player would make to aim and to break, plays the
# break until the balls rest, flies to the top view and back, and saves a snapshot of the window.
# Then this script checks the lines it printed and the snapshot.
set -euo pipefail

dir="$(mktemp -d "${TMPDIR:-/tmp}/billiards.XXXXXX")"
trap 'rm -rf "$dir"' EXIT
snapshot="$dir/self-test.png"

status=0
out="$(silica run games/billiards -- --self-test "$snapshot")" || status=$?
printf '%s\n' "$out"

# A Mac with no one logged in (no window server) cannot show a window. Say so, and pass.
if grep -qF "self-test: skipped, there is no window server" <<< "$out"; then
  [ "$status" = 2 ] || { echo "skipped, but exit status $status; expected 2" >&2; exit 1; }
  echo "SKIPPED: no window server on this machine"
  exit 0
fi

[ "$status" = 2 ] || { echo "the self-test exited with $status; expected 2" >&2; exit 1; }

# Each line, in this order. Where the balls go depends on the physics and on the GPU's timing
# only through how many frames are drawn, so the numbers are patterns.
expected='^self-test: the window is up, and the GPU draws the table: [0-9]+ x [0-9]+ pixels a frame$
^self-test: R racked a new game: 16 balls on the table, Player 1 to break$
^self-test: a drag of 10 points sideways with Shift turned the aim by 0\.0080 radians$
^self-test: a drag of 220 points downward pulled the cue back: power 100%$
^self-test: letting go broke the rack: the cue ball rolls at 9\.0 m/s$
^self-test: the balls came to rest after [0-9]+\.[0-9] s; pocketed: (none|[0-9, ]+); the cue ball hit first: [0-9]+$
^self-test: the rules say: .*$
^self-test: T: the top view of the whole table$
^self-test: T again: back behind the cue ball$
^self-test: [0-9]+ frames ray-traced and drawn; [0-9]+ while the balls rolled: [0-9]+\.[0-9] frames a second$
^self-test: a frame takes [0-9.]+ ms from the GPU run to the canvas: [0-9.]+ ms on the GPU, [0-9.]+ ms until its picture is back$
^self-test: a tick \(physics, camera, sending\) takes [0-9.]+ ms$
^self-test: snapshot of the window in '"$snapshot"'$
^self-test: passed$'
actual="$(grep '^self-test: ' <<< "$out" || true)"
[ "$(wc -l <<< "$actual")" = "$(wc -l <<< "$expected")" ] || { echo "expected $(wc -l <<< "$expected") self-test lines" >&2; exit 1; }
paste -d '\n' <(printf '%s\n' "$expected") <(printf '%s\n' "$actual") | while IFS= read -r pattern && IFS= read -r line; do
  grep -qE -- "$pattern" <<< "$line" || { echo "expected a line like: $pattern" >&2; echo "got: $line" >&2; exit 1; }
done

# The cue ball must have hit something on the break, and frames must have kept coming while
# the balls rolled. The rate is not a speed test: a CI runner's virtual GPU draws a frame in
# 13 ms where an M4 takes 4, and has given 14 a second where an M4 gives 60. At least 5 a
# second only says the frames did not stop.
grep -qE 'the cue ball hit first: [1-9][0-9]*$' <<< "$out" || { echo "the cue ball hit nothing on the break" >&2; exit 1; }
rate="$(sed -n 's/.* while the balls rolled: \([0-9]*\)\..*/\1/p' <<< "$out")"
[ "$rate" -ge 5 ] || { echo "only $rate frames a second while the balls rolled; expected 5 or more" >&2; exit 1; }

# The snapshot is a PNG of the window.
[ "$(head -c 8 "$snapshot" | od -An -tx1 | tr -d ' \n')" = 89504e470d0a1a0a ] \
  || { echo "no PNG snapshot at $snapshot" >&2; exit 1; }
