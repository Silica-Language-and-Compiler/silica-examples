#!/usr/bin/env bash
# CI check for unix/wc. .github/scripts/run-examples.sh runs it from the repository root after
# `silica build unix/wc`. It counts files in a scratch folder and checks the output, the
# messages and the exit statuses.
set -uo pipefail

bin="$PWD/unix/wc/.silica-build/wc/wc"
work="$(mktemp -d "${TMPDIR:-/tmp}/silica-wc.XXXXXX")"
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
help="|Try 'wc --help' for more information."
whens="$(lines '|Valid arguments are:' "|  - 'auto'" "|  - 'always'" "|  - 'only'" "|  - 'never'" "$help")"

printf 'one two\nthree' > a                                 # no newline at the end
printf 'x\n' > b
printf 'h\303\251llo \344\270\226\347\225\214\n' > utf8     # an accented letter, two wide ones
printf 'x\377\303 \355\240\200\n\342\202' > broken          # not UTF-8, and cut short
printf '1\t2\r\n12345678901\f\001e\314\201\n' > wide        # tab, CR, form feed, ^A, accent
printf 'a\302\240b\342\200\207c\342\200\257d\342\201\240e\343\200\200f\302\205g' > spaces
printf 'stdin\n' > in
: > empty
mkdir dir

# Counts
check "a file"           "0| 1  3 13 a"           a
check "standard input"   "0|1 1 6"
check "-"                "0|1 1 6 -"              -
check "/dev/stdin"       "0|1 1 6 /dev/stdin"     /dev/stdin
check "- twice"          "$(lines '0| 1  1  6 -' '| 0  0  0 -' '| 1  1  6 total')"  - -
check "-l"               "0|1 a"                  -l a
check "-w"               "0|3 a"                  -w a
check "-c"               "0|13 a"                 -c a
check "-m"               "0|9 utf8"               -m utf8
check "-c, UTF-8"        "0|14 utf8"              -c utf8
check "-L"               "0|10 utf8"              -L utf8
check "order"            "0| 1  2  9 14 10 utf8"  -Lcmwl utf8
check "long options"     "0| 1  2  9 14 10 utf8"  --lines --words --chars --bytes --max-line-length utf8
check "shortened"        "0|10 utf8"              --max utf8
check "options last"     "0|1 a"                  a -l
check "empty file"       "0|0 0 0 empty"          empty
check "not a file"       "0|      0       0       0 /dev/null"  /dev/null
check "not a file, -l"   "0|0 /dev/null"          -l /dev/null
check "broken UTF-8"     "0| 1  3  3 10  2 broken"  -lwmcL broken
check "-L, controls"     "0|11 wide"              -L wide
check "Unicode spaces"   "0| 6 13 spaces"         -wm spaces
same  "read in part, -c"   "10"                   "$( (dd bs=1 count=3 > /dev/null 2>&1; "$bin" -c) < a)"
yes | head -n 4096 > round
check "a round size, -c" "0|8192 round"           -c round

# Columns and totals
check "several"          "$(lines '0| 1  3 13 a' '| 1  1  2 b' '| 2  4 15 total')"  a b
check "several, -l"      "$(lines '0| 1 a' '| 1 b' '| 2 total')"                    -l a b
check "several, -L"      "$(lines '0| 7 a' '|10 utf8' '|10 total')"                 -L a utf8
same  "pipe"             "      1       3      13"  "$("$bin" < <(cat a))"
check "--total=always"   "$(lines '0|1 a' '|1 total')"       --total=always -l a
check "--total=never"    "$(lines '0| 1 a' '| 1 b')"         --total never -l a b
check "--total=only"     "0|2 4 15"                          --total=only a b
check "--total=al"       "$(lines '0|1 a' '|1 total')"       --tot=al -l a

# Files that are not there, or cannot be read
check "no file"          "$(lines '1| 1  3 13 a' '| 1  3 13 total' '|wc: nope: No such file or directory')"  nope a
check "a folder"         "$(lines '1|      0       0       0 dir' '|wc: dir: Is a directory')"  dir
check "an empty name"    "1|wc: invalid zero-length file name"  ""

# --files0-from
printf 'a\0b\0' > names; printf 'a\0\0b' > gap
check "--files0-from"          "$(lines '0| 1  3 13 a' '| 1  1  2 b' '| 2  4 15 total')"  --files0-from=names
check "--files0-from, no NUL at the end, empty name"  "$(lines '1| 1 a' '| 1 b' '| 2 total' '|wc: gap:2: invalid zero-length file name')"  -l --files0-from gap
same  "--files0-from=-, pipe"  "$(lines '1 a' '1 b' '2 total')"  "$(printf 'a\0b\0' | "$bin" -l --files0-from=-)"
check "--files0-from, no names" "0"                            --files0-from=empty
check "--files0-from, no file"  "1|wc: cannot open 'nope' for reading: No such file or directory"  --files0-from=nope
check "--files0-from, folder"   "1|wc: dir: read error: Is a directory"  --files0-from=dir
same  "--files0-from=-, -"      "wc: when reading file names from standard input, no file name of '-' allowed"  "$(printf -- '-\0' | "$bin" --files0-from=- 2>&1)"
check "--files0-from and file"  "$(lines "1|wc: extra operand 'a'" '|file operands cannot be combined with --files0-from' "$help")"  --files0-from=names a

# Chunks: 64 KiB cut up UTF-8 sequences and words, and so do slow writers
awk 'BEGIN { for (i = 0; i < 20001; i++) printf "h\303\251llo \344\270\226\347\225\214 " }' > long
check "a long line"      "0|     0  40002 180009 280014 220011 long"  -lwmcL long
same  "a long line, pipe" "      0   40002  180009  280014  220011"  "$(cat long | "$bin" -lwmcL)"
same  "a byte at a time"  "      1       2       9      14      10"  "$( (printf 'h\303'; sleep 1; printf '\251llo \344'; sleep 1; printf '\270'; sleep 1; printf '\226\347\225\214\n') | "$bin" -lwmcL)"
same  "a cut word"        "      0       1       4"  "$( (printf 'ab'; sleep 1; printf 'cd') | "$bin")"
same  "large"             "1000000 4000000 20000000" "$(yes 'the quick brown fox' | head -n 1000000 | "$bin" | sed 's/^ *//')"
same  "exit on stdin is data" "2"  "$(printf 'exit\nafter\n' | "$bin" -l)"
same  "leaves the caller's input alone" "$(lines '1 a' '1 a')" "$(printf '1\n2\n' | while read -r _; do "$bin" -l a; done)"

# Output and input that fail
status=0; "$bin" a >&- 2> .err || status=$?
same "closed output" "1wc: write error: Bad file descriptor" "$status$(cat .err)"
status=0; "$bin" - <&- 2> .err || status=$?
same "closed input"  "1wc: -: Bad file descriptor" "$status$(cat .err)"
if [ -e /dev/full ]; then
  status=0; "$bin" a > /dev/full 2> .err || status=$?
  same "full device" "1wc: write error: No space left on device" "$status$(cat .err)"
fi

# The command line
check "--"                 "1|wc: -l: No such file or directory"  -- -l
check "bad option"         "$(lines "1|wc: invalid option -- 'x'" "$help")"  -lx a
check "bad long option"    "$(lines "1|wc: unrecognized option '--no=1'" "$help")"  --no=1 a
check "--lines=1"          "$(lines "1|wc: option '--lines' doesn't allow an argument" "$help")"  --lines=1 a
check "no argument"        "$(lines "1|wc: option '--total' requires an argument" "$help")"  --total
check "bad --total"        "$(lines "1|wc: invalid argument 'x' for '--total'" "$whens")"  --total=x a
check "ambiguous --total"  "$(lines "1|wc: ambiguous argument 'a' for '--total'" "$whens")"  --total=a a
same  "--help"             "Usage: wc [OPTION]... [FILE]..."      "$("$bin" --help | head -1)"
same  "--version"          "wc (silica-examples) 1.0"             "$("$bin" --version)"

exit "$failed"
