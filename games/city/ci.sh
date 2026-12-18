#!/usr/bin/env bash
# CI check for games/city. .github/scripts/run-examples.sh runs it from the repository root
# after the build. A game waits for a player, so this runs its self-test instead: the game opens
# its window, compares the GPU's plan of the city with Silica's, works out two blows, is handed the keys a player
# would press to drive, steer, brake, walk and fly, and saves a snapshot of the window. Then
# this script checks the lines it printed and the snapshot.
set -euo pipefail

dir="$(mktemp -d "${TMPDIR:-/tmp}/city.XXXXXX")"
trap 'rm -rf "$dir"' EXIT
snapshot="$dir/self-test.png"

status=0
out="$(silica run games/city -- --self-test "$snapshot")" || status=$?
printf '%s\n' "$out"

# A Mac with no one logged in (no window server) cannot show a window. Say so, and pass.
if grep -qF "self-test: skipped, there is no window server" <<< "$out"; then
  [ "$status" = 2 ] || { echo "skipped, but exit status $status; expected 2" >&2; exit 1; }
  echo "SKIPPED: no window server on this machine"
  exit 0
fi

[ "$status" = 2 ] || { echo "the self-test exited with $status; expected 2" >&2; exit 1; }

# Each line, in this order. How long things take depends on the GPU, so the numbers are patterns.
expected='^self-test: the window is up, and the GPU draws the city: [0-9]+ x [0-9]+ pixels a frame$
^self-test: the GPU and Silica work out the same city: 4096 cells alike, [0-9]+ of them buildings$
^self-test: a car at 72 km/h into the back of a standing one: it goes on at 27 km/h, and the other slides off at 45$
^self-test: the pole of a signal stops a car 1\.4 m from its middle$
^self-test: W: the car pulls away$
^self-test: after [0-9]+\.[0-9] s it does 72 km/h, [0-9]+ m down the street; [A-Z][a-z]+ Ave & [0-9]+(st|nd|rd|th) St$
^self-test: [0-9]+ frames drawn while it drove: [0-9]+\.[0-9] frames a second$
^self-test: D for 0\.3 s steered it [0-9]+ degrees to the right; Space brakes$
^self-test: the car stands still; T: the light turns to midday$
^self-test: 1 and W: on foot, [0-9]+\.[0-9] m in 1\.5 s; 3, Space and W: the helicopter takes off$
^self-test: it is 60 m up, over [A-Z][a-z]+ Ave & [0-9]+(st|nd|rd|th) St, [A-Za-z ]+$
^self-test: [0-9]+ frames ray-cast and drawn$
^self-test: a frame takes [0-9.]+ ms from the GPU run to the canvas: [0-9.]+ ms on the GPU, [0-9.]+ ms until its picture is back$
^self-test: a tick \(player, traffic, camera, sending\) takes [0-9.]+ ms$
^self-test: snapshot of the window in '"$snapshot"'$
^self-test: passed$'
actual="$(grep '^self-test: ' <<< "$out" || true)"
[ "$(wc -l <<< "$actual")" = "$(wc -l <<< "$expected")" ] || { echo "expected $(wc -l <<< "$expected") self-test lines" >&2; exit 1; }
paste -d '\n' <(printf '%s\n' "$expected") <(printf '%s\n' "$actual") | while IFS= read -r pattern && IFS= read -r line; do
  grep -qE -- "$pattern" <<< "$line" || { echo "expected a line like: $pattern" >&2; echo "got: $line" >&2; exit 1; }
done

# Frames must have kept coming while the car drove. The rate is not a speed test: a CI runner's
# virtual GPU is several times slower than a real one. At least 5 a second only says the frames
# did not stop.
rate="$(sed -n 's/.* while it drove: \([0-9]*\)\..*/\1/p' <<< "$out")"
[ "$rate" -ge 5 ] || { echo "only $rate frames a second while the car drove; expected 5 or more" >&2; exit 1; }

# The snapshot is a PNG of the window.
[ "$(head -c 8 "$snapshot" | od -An -tx1 | tr -d ' \n')" = 89504e470d0a1a0a ] \
  || { echo "no PNG snapshot at $snapshot" >&2; exit 1; }
