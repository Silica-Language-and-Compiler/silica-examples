#!/usr/bin/env bash
# CI check for unix/cat. .github/scripts/run-examples.sh runs it from the repository root after
# `silica build unix/cat`. It prints files in a scratch folder and checks the output, the
# messages and the exit statuses.
set -uo pipefail

bin="$PWD/unix/cat/.silica-build/cat/cat"
work="$(mktemp -d "${TMPDIR:-/tmp}/silica-cat.XXXXXX")"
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
t=$'\t'
help="|Try 'cat --help' for more information."

printf 'one\ntwo\n' > a
printf 'three' > b            # no newline at the end
printf 'x\n\n\n\ny\n' > gaps
printf '\tt\r\n\001\177\200\377\351\012' > odd
printf 'stdin\n' > in
mkdir dir

# Plain
check "a file"            "$(lines '0|one' '|two')"               a
check "several"           "$(lines '0|threeone' '|two')"          b a
check "standard input"    "0|stdin"
check "-"                 "$(lines '0|one' '|two' '|stdin' '|three')"  a - b
check "/dev/stdin"        "0|stdin"                               /dev/stdin
check "/dev/stdin, -n"    "0|     1${t}stdin"                     -n /dev/stdin
check "- twice"           "0|stdin"                               - -
check "empty file"        "0"                                     /dev/null
check "-u"                "$(lines '0|one' '|two')"               -u a
check "no file"           "$(lines '1|one' '|two' '|cat: nope: No such file or directory')"  nope a
check "a folder"          "$(lines '1|one' '|two' '|cat: dir: Is a directory')"  dir a
check "a folder, -n"      "$(lines "1|     1${t}one" "|     2${t}two" '|cat: dir: Is a directory')"  -n dir a

# Formatting
check "-n"                "$(lines "0|     1${t}x" "|     2$t" "|     3$t" "|     4$t" "|     5${t}y")"  -n gaps
check "-b"                "$(lines "0|     1${t}x" '|' '|' '|' "|     2${t}y")"  -b gaps
check "-b overrides -n"   "$(lines "0|     1${t}x" '|' '|' '|' "|     2${t}y")"  -bn gaps
check "-s"                "$(lines '0|x' '|' '|y')"               -s gaps
check "-ns"               "$(lines "0|     1${t}x" "|     2$t" "|     3${t}y")"  -ns gaps
check "-E"                "$(lines '0|x$' '|$' '|$' '|$' '|y$')"  -E gaps
check "-E, CR LF"         "$(lines "0|${t}t^M\$" $'|\001\177\200\377\351$')"  -E odd
check "-T"                "$(lines $'0|^It\r' $'|\001\177\200\377\351')"  -T odd
check "-v"                "$(lines "0|${t}t^M" '|^A^?M-^@M-^?M-i')"  -v odd
check "-e"                "$(lines "0|${t}t^M\$" '|^A^?M-^@M-^?M-i$')"  -e odd
check "-t"                "$(lines '0|^It^M' '|^A^?M-^@M-^?M-i')"  -t odd
check "-A"                "$(lines '0|^It^M$' '|^A^?M-^@M-^?M-i$')"  -A odd
check "-n across files"   "$(lines "0|     1${t}threeone" "|     2${t}two" "|     3${t}one" "|     4${t}two")"  -n b a a
printf 'x\n\n\n' > end; printf '\n\ny\n' > begin
check "-s across files"   "$(lines '0|x' '|' '|y')"               -s end begin
printf 'x\r' > cr; printf '\ny' > lf
check "-E across files"   "$(lines '0|x^M$' '|y')"                -E cr lf
same  "-E, CR at the end" "$(printf 'x\r' | cksum)" "$("$bin" -E cr | cksum)"
same  "wide numbers"      "1000000${t}z" "$(yes z | head -1000000 | "$bin" -n | tail -1)"

# Binary and large
head -c 300000 /dev/urandom > bin; printf 'a\0b\0' >> bin
"$bin" bin > copy;             same "binary"               "$(sum bin)" "$(sum copy)"
"$bin" < bin > copy;           same "binary, stdin"        "$(sum bin)" "$(sum copy)"
yes 'the quick brown fox' | head -200000 > big
awk '{ printf "%6d\t%s\n", NR, $0 }' big > want
"$bin" -n big > copy;          same "large, -n"            "$(sum want)" "$(sum copy)"
"$bin" big | "$bin" -n > copy; same "large, through pipes" "$(sum want)" "$(sum copy)"
same "NUL bytes kept" "$(printf 'a\0$\n' | cksum)" "$(printf 'a\0\n' | "$bin" -E | cksum)"
all="$(i=0; while [ $i -lt 256 ]; do printf '\\%03o' $i; i=$((i + 1)); done)"
printf "$all" > all
same "every byte, -v" 'M-}M-~M-^?' "$("$bin" -v all | tail -c 10)"

# Pipes
same "does not wait for a full buffer" early "$( (echo early; sleep 2; echo late > late) | "$bin" -n | (read -r _ w; [ -e late ] && w=waited; echo "$w"; cat > /dev/null))"
same "reader goes away"    "y"  "$(yes | "$bin" | head -1)"
same "reader goes away, -s" "y" "$(yes | "$bin" -s | head -1)"
status=0; "$bin" a >&- 2> .err || status=$?
same "closed output"       "1cat: write error: Bad file descriptor" "$status$(cat .err)"
status=0; "$bin" - <&- 2> .err || status=$?
same "closed input"        "1cat: -: Bad file descriptor" "$status$(cat .err)"
if [ -e /dev/full ]; then
  for o in -u -n; do
    status=0; "$bin" $o a > /dev/full 2> .err || status=$?
    same "full device, $o" "1cat: write error: No space left on device" "$status$(cat .err)"
  done
fi
same "exit on stdin is data" "$(lines exit after)" "$(printf 'exit\nafter\n' | "$bin")"
same "leaves the caller's input alone" "$(lines one two one two)" "$(printf '1\n2\n' | while read -r _; do "$bin" a; done)"

# The output file as an input
cp a self; status=0; "$bin" self >> self 2> .err || status=$?
same "input is output"     "1cat: self: input file is output file" "$status$(cat .err)"
same "input is output, unchanged" "$(sum a)" "$(sum self)"
status=0; "$bin" a self b > self 2> .err || status=$?
same "input is output, goes on" "$(lines '1cat: self: input file is output file' one two three)" "$status$(cat .err self)"

# The command line
check "options last"       "$(lines "0|     1${t}one" "|     2${t}two")"  a -n
check "long"               "$(lines '0|x$' '|$' '|y$')"            --show-ends --squeeze-blank gaps
check "--show-all"         "$(lines '0|^It^M$' '|^A^?M-^@M-^?M-i$')"  --show-all odd
check "--number"           "0|     1${t}stdin"                     --number
check "shortened"          "$(lines "0|     1${t}x" '|' "|     2${t}y")"  --number-n --sq gaps
check "--"                 "1|cat: -n: No such file or directory"  -- -n
check "bad option"         "$(lines "1|cat: invalid option -- 'x'" "$help")"  -nx a
check "bad long option"    "$(lines "1|cat: unrecognized option '--no=1'" "$help")"  --no=1 a
check "ambiguous, --n"     "$(lines "1|cat: option '--n' is ambiguous; possibilities: '--number-nonblank' '--number'" "$help")"  --n a
check "--number=1"         "$(lines "1|cat: option '--number' doesn't allow an argument" "$help")"  --number=1 a
same  "--help"             "Usage: cat [OPTION]... [FILE]..."      "$("$bin" --help | head -1)"
same  "--version"          "cat (silica-examples) 1.0"             "$("$bin" --version)"

exit "$failed"
