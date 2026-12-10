#!/usr/bin/env bash
# CI check for unix/pwd. .github/scripts/run-examples.sh runs it from the repository root after
# ci-setup.sh and `silica build unix/pwd`. It runs pwd in a scratch folder, reached through symbolic links, with
# good and bad values of $PWD.
set -uo pipefail

bin="$PWD/unix/pwd/.silica-build/pwd/pwd"
work="$(cd "$(mktemp -d "${TMPDIR:-/tmp}/silica-pwd.XXXXXX")" && pwd -P)"
trap 'cd /; rm -rf "$work"' EXIT
unset POSIXLY_CORRECT
failed=0

same() { # same <label> <expected> <actual>
  if [ "$2" == "$3" ]; then
    echo "ok    $1"
  else
    echo "FAIL  $1"; echo "--- expected"; printf '%s\n' "$2"; echo "--- got"; printf '%s\n' "$3"
    failed=1
  fi
}
lines() { printf '%s\n' "$@"; }
# check <label> <expected status and output> <command...>: the output is stdout, then stderr.
check() {
  local label="$1" want="$2" status=0; shift 2
  "$@" > "$work/.out" 2> "$work/.err" < /dev/null || status=$?
  same "$label" "$want" "$status$(sed 's/^/|/' "$work/.out" "$work/.err")"
}
help="Try 'pwd --help' for more information."

real="$work/real"; link="$work/link"
mkdir -p "$real/sub" "$real/.hidden" "$real/..x" "$work/other"
ln -s real "$link"
cd "$link" || exit 1   # the shell sets PWD=$link

# Which name
check "default"               "0|$real"      "$bin"
check "default, POSIX"        "0|$link"      env POSIXLY_CORRECT=1 "$bin"
check "default, POSIX, empty" "0|$link"      env POSIXLY_CORRECT= "$bin"
check "-P in POSIX"           "0|$real"      env POSIXLY_CORRECT=1 "$bin" -P
check "-L"                    "0|$link"      "$bin" -L
check "-P"                    "0|$real"      "$bin" -P
check "--logical"             "0|$link"      "$bin" --logical
check "--physical"            "0|$real"      "$bin" --physical
check "-LP"                   "0|$real"      "$bin" -LP
check "-PL"                   "0|$link"      "$bin" -PL
check "-P -L"                 "0|$link"      "$bin" -P -L
check "shortened"             "0|$link"      "$bin" --phys --log
check "system's -L"           "0|$(/bin/pwd -L)" "$bin" -L
check "system's -P"           "0|$(/bin/pwd -P)" "$bin" -P

# $PWD that -L must not believe
bad_pwd() { check "-L, PWD $1" "0|$real" env PWD="$2" "$bin" -L; }
check "-L, no PWD" "0|$real" env -u PWD "$bin" -L
bad_pwd "empty"            ""
bad_pwd "relative"         "link"
bad_pwd "dot"              "."
bad_pwd "another folder"   "$work/other"
bad_pwd "nowhere"          "$work/nowhere"
bad_pwd "below a file"     "$work/.out/x"
bad_pwd "with /./"         "$work/./link"
bad_pwd "with /../"        "$work/other/../link"
bad_pwd "ending in /."     "$link/."
bad_pwd "ending in /.."    "$real/sub/.."
# and that it must, however odd
good_pwd() { check "-L, PWD $1" "0|$2" env PWD="$2" "$bin" -L; }
good_pwd "trailing slash"  "$link/"
good_pwd "doubled slash"   "$work//link"
cd "$real/.hidden" && good_pwd "with a hidden folder" "$link/.hidden"
cd "$real/..x"     && good_pwd "with ..x"             "$link/..x"

# Odd names, and the root
for name in 'two words' 'é🙂' $'tab\there' "it's"; do
  mkdir "$work/$name"; cd "$work/$name" || exit 1
  same "in '$name'" "$work/$name" "$("$bin" -P)"
  same "in '$name', -L" "$work/$name" "$("$bin" -L)"
done
cd /; check "/" "0|/" "$bin"; check "/ -L" "0|/" "$bin" -L
deep="$work/$(printf 'd%.0s' {1..200})/$(printf 'e%.0s' {1..200})/$(printf 'f%.0s' {1..200})"
[ ${#deep} -lt 1000 ] && { mkdir -p "$deep"; cd "$deep" && check "long" "0|$deep" "$bin"; }

# A folder that is gone
mkdir "$work/gone"; cd "$work/gone" || exit 1; rmdir "$work/gone"
gone="1|pwd: cannot find the current directory: No such file or directory"
check "removed" "$gone" "$bin"
check "removed, -L" "$gone" "$bin" -L
cd "$link" || exit 1

# The command line
check "--"                 "0|$real"                            "$bin" --
warning="|pwd: ignoring non-option arguments"
check "operand"            "$(lines "0|$link" "$warning")"      "$bin" foo -L
check "operand -"          "$(lines "0|$real" "$warning")"      "$bin" -
check "operand after --"   "$(lines "0|$real" "$warning")"      "$bin" -- -L
check "bad option"         "$(lines "1|pwd: invalid option -- 'x'" "|$help")"             "$bin" -Lx
check "bad long option"    "$(lines "1|pwd: unrecognized option '--no=1'" "|$help")"      "$bin" --no=1
check "argument"           "$(lines "1|pwd: option '--logical' doesn't allow an argument" "|$help")" "$bin" --log=x
check "ambiguous"          "$(lines "1|pwd: option '--=x' is ambiguous; possibilities: '--logical' '--physical' '--help' '--version'" "|$help")" "$bin" --=x
same  "--help"             "Usage: pwd [OPTION]..."    "$("$bin" --help | sed -n 1p)"
same  "--version"          "pwd (silica-examples) 1.0" "$("$bin" --version)"

# Standard input belongs to the caller's loop.
same "leaves standard input alone" "$(lines a "$real" exit "$real" b "$real")" \
  "$(printf 'a\nexit\nb\n' | while read -r d; do echo "$d"; "$bin"; done)"

exit "$failed"
