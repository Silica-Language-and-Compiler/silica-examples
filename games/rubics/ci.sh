#!/usr/bin/env bash
# CI check for games/rubics. .github/scripts/run-examples.sh runs it from the repository root
# after the build. A game waits for a player, so this runs its self-test instead: the game opens
# its window, solves 60 scrambled cubes with no window at all, is handed the clicks and keys a
# player would make to paint, to scramble and to start a lesson, plays the lesson to its end and
# saves a snapshot of the window on the way. Then this script checks the lines it printed and
# the snapshot.
set -euo pipefail

dir="$(mktemp -d "${TMPDIR:-/tmp}/rubics.XXXXXX")"
trap 'rm -rf "$dir"' EXIT
snapshot="$dir/self-test.png"

status=0
out="$(silica run games/rubics -- --self-test "$snapshot")" || status=$?
printf '%s\n' "$out"

# A Mac with no one logged in (no window server) cannot show a window. Say so, and pass.
if grep -qF "self-test: skipped, there is no window server" <<< "$out"; then
  [ "$status" = 2 ] || { echo "skipped, but exit status $status; expected 2" >&2; exit 1; }
  echo "SKIPPED: no window server on this machine"
  exit 0
fi

[ "$status" = 2 ] || { echo "the self-test exited with $status; expected 2" >&2; exit 1; }

# Each line, in this order. The cubes and the method are the same on every Mac, so only the
# number of pictures drawn is a pattern.
expected='^self-test: the window is up, and the cube is drawn$
^self-test: 60 scrambled cubes solved by the method: 151 moves on average, 190 at most$
^self-test: on a blank cube, a click on the unfolded cube painted sticker 0 red, and a click on the cube itself sticker 20$
^self-test: Solve said: 46 stickers are still grey\. Pick a colour and paint them, then press Solve\.$
^self-test: with one edge painted the wrong way round, Solve said that an edge is flipped$
^self-test: 16 turns from the keyboard: R U'"'"' F D'"'"' L B'"'"' R U F'"'"' D L'"'"' B y R'"'"' U F$
^self-test: Return started the lesson: 43 steps, 170 moves$
^self-test: Space played it as far as stage 3; snapshot of the window in '"$snapshot"'$
^self-test: the lesson played to its end, and the cube is solved$
^self-test: ← three times took three moves back$
^self-test: a click during the lesson painted nothing, and Escape left the lesson$
^self-test: [0-9]+ pictures drawn$
^self-test: passed$'
actual="$(grep '^self-test: ' <<< "$out" || true)"
[ "$(wc -l <<< "$actual")" = "$(wc -l <<< "$expected")" ] || { echo "expected $(wc -l <<< "$expected") self-test lines" >&2; exit 1; }
paste -d '\n' <(printf '%s\n' "$expected") <(printf '%s\n' "$actual") | while IFS= read -r pattern && IFS= read -r line; do
  grep -qE -- "$pattern" <<< "$line" || { echo "expected a line like: $pattern" >&2; echo "got: $line" >&2; exit 1; }
done

# Pictures must have kept coming while the lesson played: its 170 turns cannot be shown in fewer.
pictures="$(sed -n 's/^self-test: \([0-9]*\) pictures drawn$/\1/p' <<< "$out")"
[ "$pictures" -ge 170 ] || { echo "only $pictures pictures drawn; expected 170 or more" >&2; exit 1; }

# The snapshot is a PNG of the window.
[ "$(head -c 8 "$snapshot" | od -An -tx1 | tr -d ' \n')" = 89504e470d0a1a0a ] \
  || { echo "no PNG snapshot at $snapshot" >&2; exit 1; }
