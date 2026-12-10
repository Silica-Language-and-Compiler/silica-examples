#!/usr/bin/env bash
# CI check for unix/ls. .github/scripts/run-examples.sh runs it from the repository root after
# ci-setup.sh and `silica build unix/ls`. It builds a small folder with known names, sizes and
# times, lists it with different flags and compares what ls prints with what it should print.
set -euo pipefail

ex="$PWD/unix/ls"
work="$(mktemp -d "${TMPDIR:-/tmp}/silica-ls.XXXXXX")"
trap 'rm -rf "$work"' EXIT
export TZ=UTC
export LC_ALL=C

# fx/
#   .hidden          0 bytes
#   a.txt            5 bytes, 2023-01-15 09:30
#   b.bin         1536 bytes, 2023-02-01 00:00
#   c.sh            10 bytes, executable, 2023-03-01 00:00
#   sub/             a folder, 2023-04-01 00:00, holding inner.txt
#   link -> a.txt    2023-05-01 00:00 (the link itself)
fx="$work/fx"
mkdir -p "$fx/sub"
printf 'hello' > "$fx/a.txt"
head -c 1536 /dev/zero > "$fx/b.bin"
printf '#!/bin/sh\n' > "$fx/c.sh"
: > "$fx/.hidden"
: > "$fx/sub/inner.txt"
chmod 644 "$fx/a.txt" "$fx/b.bin" "$fx/.hidden"
chmod 755 "$fx/c.sh"
ln -s a.txt "$fx/link"
touch -t 202301150930 "$fx/a.txt"
touch -t 202302010000 "$fx/b.bin"
touch -t 202303010000 "$fx/c.sh"
touch -t 202304010000 "$fx/sub"
touch -h -t 202305010000 "$fx/link"
# Owner and group names differ between machines (and may hold spaces): give every file the
# user's own group, so the -l checks can cut "<user> <group> " out of each line.
user="$(id -un)"
group="$(id -gn)"
chgrp -R "$group" "$work"
chgrp -h "$group" "$fx/link"

failed=0
# ls <args...>: the program's standard output (the CLI's own lines go to standard error).
ls_out() { silica run "$ex" -- "$@" 2>/dev/null; }
same() { # same <label> <expected> <actual>
  if [ "$2" == "$3" ]; then
    echo "ok    $1"
  else
    echo "FAIL  $1"; echo "--- expected"; printf '%s\n' "$2"; echo "--- got"; printf '%s\n' "$3"
    failed=1
  fi
}
lines() { printf '%s\n' "$@"; }
# Each line with " <user> <group> " replaced by " ", and a link's mode (which differs between
# systems) shortened to "l".
no_owner() {
  local line owner=" $user $group " space=" "
  while IFS= read -r line; do
    line="${line/"$owner"/$space}"
    case "$line" in l*) line="l${line:10}" ;; esac
    printf '%s\n' "$line"
  done
}

cd "$work"
same "ls"            "$(lines a.txt b.bin c.sh link sub)"                       "$(ls_out fx)"
same "ls -A"         "$(lines .hidden a.txt b.bin c.sh link sub)"               "$(ls_out -A fx)"
same "ls -a"         "$(lines . .. .hidden a.txt b.bin c.sh link sub)"          "$(ls_out -a fx)"
same "ls -1F"        "$(lines a.txt b.bin 'c.sh*' 'link@' 'sub/')"              "$(ls_out -1F fx)"
same "ls -t"         "$(lines link sub c.sh b.bin a.txt)"                       "$(ls_out -t fx)"
same "ls -tr"        "$(lines a.txt b.bin c.sh sub link)"                       "$(ls_out -tr fx)"
same "ls -S"         "$(lines fx/b.bin fx/c.sh fx/a.txt)"                       "$(ls_out -S fx/a.txt fx/b.bin fx/c.sh)"
same "ls -d"         "$(lines fx fx/sub)"                                       "$(ls_out -d fx/sub fx)"
same "ls -C"         "$(lines 'a.txt  c.sh  sub' 'b.bin  link')"                "$(COLUMNS=20 ls_out -C fx)"
same "ls -R"         "$(lines 'fx:' a.txt b.bin c.sh link sub '' 'fx/sub:' inner.txt)" "$(ls_out -R fx)"
same "operands"      "$(lines fx/a.txt '' 'fx/sub:' inner.txt)"                 "$(ls_out fx/sub fx/a.txt)"

# ls -l: owner and group differ between machines, so they are checked apart from the rest.
long="$(ls_out -lh fx/a.txt fx/b.bin fx/c.sh fx/link)"
same "ls -lh"        "$(lines \
  '-rw-r--r-- 1    5 Jan 15  2023 fx/a.txt' \
  '-rw-r--r-- 1 1.5K Feb  1  2023 fx/b.bin' \
  '-rwxr-xr-x 1   10 Mar  1  2023 fx/c.sh' \
  'l 1    5 May  1  2023 fx/link -> a.txt')" \
  "$(no_owner <<< "$long")"

# The date column is local time: the offset of the time zone at the file's own time.
mkdir "$work/now"
: > "$work/now/fresh"
for zone in UTC Asia/Kolkata America/Denver; do
  want="$(TZ=$zone date -r "$work/now/fresh" '+%b %e %H:%M')"
  got="$(TZ=$zone ls_out -l now/fresh | no_owner | awk '{ print $4, $5, $6 }')"
  same "ls -l in $zone" "$(echo $want)" "$got"
done

# Errors: an operand that does not exist is reported and the rest are listed, exit status 2.
status=0
err="$(silica run "$ex" -- fx/nope fx/a.txt 2>&1 >/dev/null)" || status=$?
same "missing operand status" 2 "$status"
same "missing operand message" "ls: cannot access 'fx/nope': No such file or directory" "$(grep '^ls:' <<< "$err")"
status=0
err="$(silica run "$ex" -- -x fx 2>&1 >/dev/null)" || status=$?
same "bad option status" 2 "$status"
same "bad option message" "ls: invalid option -- 'x'" "$(grep '^ls: inv' <<< "$err")"
status=0
silica run "$ex" -- fx >/dev/null 2>&1 || status=$?
same "success status" 0 "$status"

# Standard input belongs to the caller: ls reads none of it, so a loop keeps its list and a line
# "exit" does not end ls. The program is run directly, so that only it could take the input.
bin="$ex/.silica-build/ls/ls"
same "a loop keeps its list" "$(lines fx/a.txt fx/b.bin fx/c.sh)" \
  "$(printf 'fx/a.txt\nfx/b.bin\nfx/c.sh\n' | while read -r f; do "$bin" "$f"; done)"
same "a line exit on stdin" "$(lines a.txt b.bin c.sh link sub)" "$(printf 'exit\n' | "$bin" fx)"
same "stdin closed" "$(lines a.txt b.bin c.sh link sub)" "$("$bin" fx <&-)"

exit "$failed"
