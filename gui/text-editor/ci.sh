#!/usr/bin/env bash
# CI check for gui/text-editor. .github/scripts/run-examples.sh runs it from the repository root
# after the build. A text editor waits for a person, so this runs its self-test instead: the
# editor puts text in its window, saves it with File > Save As... and the Save panel, clicks File >
# New, opens the file again with File > Open... and the Open panel, checks the window with
# gui@get, then answers the "save changes?" alert (Cancel, Don't Save) after New and after closing
# the window, and exits with 2 from the last Don't Save. The panels and the alert really open;
# gui@choose and gui@answer dismiss them. Then this script checks the file on disk, byte for byte,
# and the snapshot of the window.
set -euo pipefail

dir="$(mktemp -d "${TMPDIR:-/tmp}/text-editor.XXXXXX")"
trap 'rm -rf "$dir"' EXIT
file="$dir/self-test.txt"

status=0
out="$(silica run gui/text-editor -- --self-test "$file")" || status=$?
printf '%s\n' "$out"

# A Mac with no one logged in (no window server) cannot show a window. Say so, and pass.
if grep -qF "self-test: skipped, there is no window server" <<< "$out"; then
  [ "$status" = 2 ] || { echo "skipped, but exit status $status; expected 2" >&2; exit 1; }
  echo "SKIPPED: no window server on this machine"
  exit 0
fi

[ "$status" = 2 ] || { echo "the self-test exited with $status; expected 2" >&2; exit 1; }

# In this order, each line once.
expected="self-test: put text in the text area: 3 lines, 69 characters
self-test: the Save panel is up; gui@choose chooses $file
self-test: saved $file (72 bytes) through the editor's own save
self-test: File > New (clicked with gui@click) emptied the text area
self-test: the Open panel is up; gui@choose chooses $file
self-test: opened it again; gui@get says the text area holds the same text, byte for byte
self-test: the window's title is self-test.txt
self-test: the status line reads: Opened self-test.txt · 3 lines, 69 characters
self-test: the alert asks to save the changes; gui@answer presses Cancel
self-test: an edit, File > New, Cancel: the edit is still in the text area
self-test: the alert asks to save the changes; gui@answer presses Don't Save
self-test: File > New, Don't Save: the text area is empty
self-test: the alert asks to save the changes; gui@answer presses Cancel
self-test: an edit, the window closed, Cancel: the window is back, with the edit in it
self-test: snapshot of the window in $file.png
self-test: the alert asks to save the changes; gui@answer presses Don't Save
self-test: the window closed, Don't Save: the editor ends
self-test: passed"
actual="$(grep '^self-test: ' <<< "$out" || true)"
[ "$actual" = "$expected" ] || {
  echo "the self-test's lines differ from what was expected:" >&2
  diff <(printf '%s\n' "$expected") <(printf '%s\n' "$actual") >&2 || true
  exit 1
}

# What the editor saved, exactly: no newline added at the end, UTF-8 kept as it is.
printf 'Hello from Silica.\nThis line has accents: caf\xc3\xa9, na\xc3\xafve, \xc3\xbcber.\nThe end.' > "$dir/expected.txt"
cmp "$file" "$dir/expected.txt" || { echo "the saved file is not the text the editor was given" >&2; exit 1; }

# The snapshot is a PNG of the window.
[ "$(head -c 8 "$file.png" | od -An -tx1 | tr -d ' \n')" = 89504e470d0a1a0a ] \
  || { echo "no PNG snapshot at $file.png" >&2; exit 1; }
