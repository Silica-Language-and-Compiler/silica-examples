#!/usr/bin/env bash
# CI check for games/skiing. .github/scripts/run-examples.sh runs it from the repository root
# after the build. A game waits for a player, so this runs its self-test instead: the game opens
# its window, loads its textures, compares the GPU's mountain with Silica's, works out three runs
# apart from the game, is handed the keys a player would press to push off, carve, brake and
# jump, and saves a snapshot of the window. Then this script checks the lines it printed and the
# snapshot.
set -euo pipefail

dir="$(mktemp -d "${TMPDIR:-/tmp}/skiing.XXXXXX")"
trap 'rm -rf "$dir"' EXIT
snapshot="$dir/self-test.png"

status=0
out="$(silica run games/skiing -- --self-test "$snapshot")" || status=$?
printf '%s\n' "$out"

# A Mac with no one logged in (no window server) cannot show a window. Say so, and pass.
if grep -qF "self-test: skipped, there is no window server" <<< "$out"; then
  [ "$status" = 2 ] || { echo "skipped, but exit status $status; expected 2" >&2; exit 1; }
  echo "SKIPPED: no window server on this machine"
  exit 0
fi

[ "$status" = 2 ] || { echo "the self-test exited with $status; expected 2" >&2; exit 1; }

# Each line, in this order. How long things take depends on the GPU, so the numbers are patterns.
expected='^self-test: the window is up, and the GPU draws the slope, with its textures: [0-9]+ x [0-9]+ pixels a frame$
^self-test: the GPU and Silica work out the same mountain: 4096 cells alike, with [0-9]+ pines and [0-9]+ rocks, heights to the centimetre$
^self-test: tucked from the top, after 5 s a skier does [0-9]+ km/h, [0-9]+ m down$
^self-test: off the kicker at 72 km/h: [0-9]+\.[0-9] s in the air, down [0-9]+ m past the lip, on their feet$
^self-test: straight at a pine at 36 km/h: a fall, [0-9]+\.[0-9] m on$
^self-test: W: the skier pushes off and tucks$
^self-test: after [0-9]+\.[0-9] s it does 54 km/h, [0-9]+ m down the slope$
^self-test: [0-9]+ frames drawn while it ran: [0-9]+\.[0-9] frames a second$
^self-test: A carves it [0-9]+ degrees to the left; S brakes$
^self-test: it stops [0-9]+\.[0-9] m on; D turns it back down the slope, W, and then Space$
^self-test: Space: a jump of [0-9]+\.[0-9] s, and down on its feet; T: the light turns to midday; W again$
^self-test: [0-9]+ frames ray-marched and drawn$
^self-test: a frame takes [0-9.]+ ms from the GPU run to the canvas: [0-9.]+ ms on the GPU, [0-9.]+ ms until its picture is back$
^self-test: a tick \(skier, camera, sending\) takes [0-9.]+ ms$
^self-test: snapshot of the window in '"$snapshot"'$
^self-test: passed$'
actual="$(grep '^self-test: ' <<< "$out" || true)"
[ "$(wc -l <<< "$actual")" = "$(wc -l <<< "$expected")" ] || { echo "expected $(wc -l <<< "$expected") self-test lines" >&2; exit 1; }
paste -d '\n' <(printf '%s\n' "$expected") <(printf '%s\n' "$actual") | while IFS= read -r pattern && IFS= read -r line; do
  grep -qE -- "$pattern" <<< "$line" || { echo "expected a line like: $pattern" >&2; echo "got: $line" >&2; exit 1; }
done

# Frames must have kept coming while the skier ran. The rate is not a speed test: a CI runner's
# virtual GPU is several times slower than a real one. At least 5 a second only says the frames
# did not stop.
rate="$(sed -n 's/.* while it ran: \([0-9]*\)\..*/\1/p' <<< "$out")"
[ "$rate" -ge 5 ] || { echo "only $rate frames a second while the skier ran; expected 5 or more" >&2; exit 1; }

# The snapshot is a PNG of the window.
[ "$(head -c 8 "$snapshot" | od -An -tx1 | tr -d ' \n')" = 89504e470d0a1a0a ] \
  || { echo "no PNG snapshot at $snapshot" >&2; exit 1; }
