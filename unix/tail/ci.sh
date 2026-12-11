#!/usr/bin/env bash
# CI check for unix/tail. .github/scripts/run-examples.sh runs it from the repository root after
# `silica build unix/tail`. It prints the ends of files in a scratch folder and checks the output,
# the messages and the exit statuses.
set -uo pipefail

bin="$PWD/unix/tail/.silica-build/tail/tail"
work="$(mktemp -d "${TMPDIR:-/tmp}/silica-tail.XXXXXX")"
trap 'rm -rf "$work"' EXIT
cd "$work" || exit 1
export LC_ALL=C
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
# check <label> <expected status and output> <args...>: the output is stdout, then stderr,
# with a '|' before each line. Standard input is the file "in".
check() {
  local label="$1" want="$2" status=0; shift 2
  "$bin" "$@" > .out 2> .err < in || status=$?
  same "$label" "$want" "$status$(sed 's/^/|/' .out .err)"
}
sum() { cksum < "$1"; }
help="|Try 'tail --help' for more information."

i=1; while [ $i -le 12 ]; do echo "l$i"; i=$((i + 1)); done > twelve
printf 'a\nb\nc\n' > abc
printf 'a\nb\nc' > open           # no newline at the end
printf 'one\0two\0three\0' > nul
printf '\n\n\n' > blank
: > empty
cp abc in
mkdir dir

# The last lines
check "ten lines"          "0$(sed -n '3,12s/^/|/p' twelve)"     twelve
check "-n 2"               "$(lines '0|b' '|c')"                 -n 2 abc
check "-n2"                "$(lines '0|b' '|c')"                 -n2 abc
check "-n -2"              "$(lines '0|b' '|c')"                 -n -2 abc
check "-n 3, all"          "$(lines '0|a' '|b' '|c')"            -n 3 abc
check "more than there are" "$(lines '0|a' '|b' '|c')"           -n 99 abc
check "far more"           "$(lines '0|a' '|b' '|c')"            -n 99999999999999999999 abc
check "-n 0"               "0"                                   -n 0 abc
check "-n 0 looks at nothing" "0"                                -n 0 nope
check "empty"              "0"                                   empty
check "no newline"         "0|c"                                 -n 1 open
check "no newline, 2"      "$(lines '0|b' '|c')"                 -n 2 open
same  "none is added"      "c"                                   "$("$bin" -n 1 open; printf x | tr -d x)"
same  "none is added, bytes" "$(printf 'b\nc' | cksum)"          "$("$bin" -n 2 open | cksum)"
check "blank lines"        "$(lines '0|' '|')"                   -n 2 blank
check "standard input"     "0|c"                                 -n 1
check "-"                  "0|c"                                 -n 1 -
check "-z"                 "0|three"                             -z -n 1 nul
same  "-z, bytes"          "$(printf 'two\0three\0' | cksum)"    "$("$bin" -zn2 nul | cksum)"

# The last bytes
check "-c 3"               "$(lines '0|' '|c')"                  -c 3 abc
check "-c 2"               "0|c"                                 -c2 abc
check "-c, all"            "$(lines '0|a' '|b' '|c')"            -c 6 abc
check "-c, more"           "$(lines '0|a' '|b' '|c')"            -c 1k abc
check "-c 0"               "0"                                   -c 0 abc

# From a place on
check "-n +2"              "$(lines '0|b' '|c')"                 -n +2 abc
check "-n +1"              "$(lines '0|a' '|b' '|c')"            -n +1 abc
check "-n +0"              "$(lines '0|a' '|b' '|c')"            -n +0 abc
check "-n +4, past the end" "0"                                  -n +4 abc
check "-n +3, no newline"  "0|c"                                 -n +3 open
check "-c +3"              "$(lines '0|b' '|c')"                 -c +3 abc
check "-c +7, past the end" "0"                                  -c +7 abc
check "+ stays"            "$(lines '0|b' '|c')"                 -n +9 -n 2 abc
check "-z -n +3"           "0|three"                             -z -n +3 nul

# Suffixes
head -c 5000 /dev/zero > zeros
size() { same "$1" "$2" "$("$bin" -c "$1" zeros | wc -c | tr -d ' ')"; }
size b 512; size 2b 1024; size 1k 1024; size 1K 1024; size kB 1000; size 2KB 2000; size 3KiB 3072
size 1M 5000; size 1Q 5000; size +1k 3977
check "bad suffix"         "1|tail: invalid number of bytes: '1x'"    -c 1x abc
check "1bB"                "1|tail: invalid number of bytes: '1bB'"   -c 1bB abc
check "not a number"       "1|tail: invalid number of lines: 'many'"  -n many abc
check "empty number"       "1|tail: invalid number of lines: ''"      -n '' abc
check "-n -x"              "1|tail: invalid number of lines: 'x'"     -n -x abc
check "-n +x"              "1|tail: invalid number of lines: '+x'"    -n +x abc

# The old form
check "-2"                 "$(lines '0|b' '|c')"                 -2 abc
check "-1l"                "0|c"                                 -1l abc
check "-2c"                "0|c"                                 -2c abc
check "-1b"                "$(lines '0|a' '|b' '|c')"            -1b abc
check "+2"                 "$(lines '0|b' '|c')"                 +2 abc
check "+3c"                "$(lines '0|b' '|c')"                 +3c abc
check "-1, standard input" "0|c"                                 -1
check "-1 -"               "0|c"                                 -1 -
check "-1 --"              "0|c"                                 -1 -- abc
check "-1, two files"      "1|tail: option used in invalid context -- 1"  -1 abc open
check "-1, not first"      "1|tail: option used in invalid context -- 1"  abc -1

# Headers
check "two files"          "$(lines '0|==> abc <==' '|c' '|' '|==> open <==' '|c')"          -n 1 abc open
check "-q"                 "$(lines '0|c' '|c')"                 -q -n1 abc open
check "--silent"           "$(lines '0|c' '|c')"                 --silent -n1 abc open
check "-v"                 "$(lines '0|==> abc <==' '|c')"       -v -n1 abc
check "-qv"                "$(lines '0|==> abc <==' '|c')"       -qv -n1 abc
check "-v, standard input" "$(lines '0|==> standard input <==' '|c')"  -vn1
check "an empty file between" "$(lines '0|==> abc <==' '|c' '|' '|==> empty <==' '|' '|==> standard input <==' '|c')"  -n1 abc empty -
check "+2, two files"      "$(lines '0|==> abc <==' '|c' '|' '|==> open <==' '|c')"          -n +3 abc open
check "- twice"            "$(lines '0|==> standard input <==' '|c' '|' '|==> standard input <==')"  -n1 - -

# What cannot be read
check "no file"            "1|tail: cannot open 'nope' for reading: No such file or directory"  nope
check "no file, then one"  "$(lines '1|==> abc <==' '|c' "|tail: cannot open 'nope' for reading: No such file or directory")"  -n1 nope abc
check "a folder"           "1|tail: error reading 'dir': Is a directory"  dir
check "a folder, -n +1"    "1|tail: error reading 'dir': Is a directory"  -n +1 dir
check "a folder and a file" "$(lines '1|==> dir <==' '|' '|==> abc <==' '|c' "|tail: error reading 'dir': Is a directory")"  -n1 dir abc

# Large and binary
yes 'the quick brown fox' | head -300000 | awk '{ print NR, $0 }' > big
sed -n '100001,$p' big > want
"$bin" -n 200000 big > got;         same "large"                   "$(sum want)" "$(sum got)"
cat big | "$bin" -n 200000 > got;   same "large, through a pipe"   "$(sum want)" "$(sum got)"
"$bin" -n +100001 big > got;        same "large, -n +NUM"          "$(sum want)" "$(sum got)"
cat big | "$bin" -n +100001 > got;  same "large, -n +NUM, pipe"    "$(sum want)" "$(sum got)"
"$bin" -c "$(wc -c < want | tr -d ' ')" big > got;  same "large, -c"  "$(sum want)" "$(sum got)"
same "large, the last line" "300000 the quick brown fox" "$("$bin" -n 1 big)"
"$bin" -q -n 300000 big abc > got;  head -c "$(wc -c < big | tr -d ' ')" got > got1
same "two large ones" "$(sum big)" "$(sum got1)"
"$bin" -q -n 200000 big big > got;  cat want want > want2
same "the same one twice" "$(sum want2)" "$(sum got)"
head -c 200000 /dev/urandom > bin
"$bin" -c 200000 bin > got;         same "binary"                  "$(sum bin)" "$(sum got)"
"$bin" -c +1 < bin > got;           same "binary, stdin"           "$(sum bin)" "$(sum got)"
head -c 200000 /dev/zero > long
"$bin" -n 1 long > got;             same "one long line"           "$(sum long)" "$(sum got)"
{ i=0; while [ $i -lt 2000 ]; do echo "piece $i"; i=$((i + 1)); done; } | "$bin" -n 1500 > got
same "in small pieces" "$(i=500; while [ $i -lt 2000 ]; do echo "piece $i"; i=$((i + 1)); done | cksum)" "$(sum got)"

# Pipes
same "reader goes away"    "1 the quick brown fox"  "$("$bin" -n +1 big | head -1)"
same "-n +NUM does not wait" early "$( (printf 'x\nearly\n'; sleep 2; echo late > late) | "$bin" -n +2 | (read -r w; [ -e late ] && w=waited; echo "$w"; cat > /dev/null))"
status=0; "$bin" abc >&- 2> .err || status=$?
same "closed output"       "1tail: error writing 'standard output': Bad file descriptor" "$status$(cat .err)"
status=0; "$bin" <&- 2> .err || status=$?
same "closed input"        "1tail: cannot open 'standard input' for reading: Bad file descriptor" "$status$(cat .err)"
if [ -e /dev/full ]; then
  for o in -n1 -n+1 -v; do
    status=0; "$bin" $o abc > /dev/full 2> .err || status=$?
    same "full device, $o" "1tail: error writing 'standard output': No space left on device" "$status$(cat .err)"
  done
fi
same "exit on stdin is data" "$(lines exit after)" "$(printf 'exit\nafter\n' | "$bin")"
same "leaves the caller's input alone" "$(lines c c)" "$(printf '1\n2\n' | while read -r _; do "$bin" -n1 abc; done)"

# The command line
check "options last"       "0|c"                                 abc -n 1
check "--lines=1"          "0|c"                                 --lines=1 abc
check "--lines 1"          "0|c"                                 --lines 1 abc
check "--bytes=+5"         "0|c"                                 --bytes=+5 abc
check "shortened"          "0|==> abc <=="                       --verb --by 0k --by=+9 abc
check "grouped"            "$(lines '0|==> abc <==' '|c')"       -vn1 abc
check "--"                 "1|tail: cannot open '-n' for reading: No such file or directory"  -- -n
check "bad option"         "$(lines "1|tail: invalid option -- 'x'" "$help")"  -qx abc
check "no argument"        "$(lines "1|tail: option requires an argument -- 'n'" "$help")"  -n
check "no argument, long"  "$(lines "1|tail: option '--lines' requires an argument" "$help")"  --lines
check "bad long option"    "$(lines "1|tail: unrecognized option '--no=1'" "$help")"  --no=1 abc
check "ambiguous"          "$(lines "1|tail: option '--ve' is ambiguous; possibilities: '--verbose' '--version'" "$help")"  --ve
check "--quiet=1"          "$(lines "1|tail: option '--quiet' doesn't allow an argument" "$help")"  --quiet=1
for o in -f -F -s --follow --retry --pid; do
  a="$o"; case "$o" in --pid) a=--pid=1 ;; esac
  check "$o is refused"    "$(lines "1|tail: option '$o' is not supported: this tail does not follow files" "$help")"  "$a" abc open
done
check "-5f is refused"     "$(lines "1|tail: option '-5f' is not supported: this tail does not follow files" "$help")"  -5f abc
same  "--help"             "Usage: tail [OPTION]... [FILE]..."    "$("$bin" --help | head -1)"
same  "--version"          "tail (silica-examples) 1.0"           "$("$bin" --version)"

exit "$failed"
