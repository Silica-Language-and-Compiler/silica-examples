#!/usr/bin/env bash
# CI check for gpu/ray-tracer. .github/scripts/run-examples.sh runs it from the repository root
# after the build. Runs the example, and checks that tile_2 crashed and was started again, that
# every ray was traced, and that the picture is whole and about as bright as it should be.
set -euo pipefail

picture=gpu/ray-tracer/__ignore__picture.ppm
rm -f "$picture"
out="$(silica run gpu/ray-tracer)"
printf '%s\n' "$out"

has() { grep -qF -- "$1" <<< "$out" || { echo "expected: $1" >&2; exit 1; }; }
has "spheres:   282"
has "restart:   tile_2 crashed; the supervisor started it again, and its job is sent again"
has "rays:      256 of 256"
has "saved:     $picture"

# 15 bytes of header, and 3 for each of 960 x 540 pixels.
size="$(wc -c < "$picture" | tr -d ' ')"
[ "$size" = 1555215 ] || { echo "the picture is $size bytes; expected 1555215" >&2; exit 1; }
[ "$(head -c 15 "$picture")" = "$(printf 'P6\n960 540\n255\n')" ] || { echo "the picture has no PPM header" >&2; exit 1; }

# 0.5647 on an M4. Other GPUs may round differently.
light="$(sed -n 's/^light: *\([0-9.]*\) .*/\1/p' <<< "$out")"
awk -v l="$light" 'BEGIN { exit !(l > 0.55 && l < 0.58) }' || { echo "light is $light; expected 0.55 to 0.58" >&2; exit 1; }

# Run from its own folder it saves the picture there, and draws the same one, to the byte.
cp "$picture" "$picture.first"
(cd gpu/ray-tracer && silica run . > /dev/null)
cmp "$picture" "$picture.first" || { echo "the second picture is not the same" >&2; exit 1; }
rm -f "$picture.first"
