#!/usr/bin/env bash
# CI check for unix/cut. .github/scripts/run-examples.sh runs it from the repository root after
# `silica build unix/cut`. It cuts files in a scratch folder and checks the output, the messages
# and the exit statuses.
set -uo pipefail

bin="$PWD/unix/cut/.silica-build/cut/cut"
work="$(mktemp -d "${TMPDIR:-/tmp}/silica-cut.XXXXXX")"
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
# refuse <label> <message> <args...>: a mistake on the command line.
refuse() {
  local label="$1" message="$2"; shift 2
  check "$label" "$(lines "1|cut: $message" "|Try 'cut --help' for more information.")" "$@"
}
# bytes <label> <input> <output> <args...>: input and output are printf formats.
bytes() {
  local label="$1" input="$2" output="$3"; shift 3
  same "$label" "$(printf "$output" | od -c)" "$(printf "$input" | "$bin" "$@" | od -c)"
}
t=$'\t'

printf 'a:b:c:d\nplain\n:x\ny:\n' > in
printf "1${t}2${t}3\n" > tabs
printf 'p:q\nr:s' > open          # no newline at the end
printf 'abcdefghij\nxy\n\n' > text
: > empty
mkdir dir

# Fields
check "-f"                "$(lines '0|b' '|plain' '|x' '|')"             -d: -f2
check "first field"       "$(lines '0|a' '|plain' '|' '|y')"             -d: -f1
check "tab by default"    "0|1${t}3"                                     -f1,3 tabs
check "range"             "$(lines '0|b:c' '|plain' '|x' '|')"           -d: -f2-3
check "to the end"        "$(lines '0|c:d' '|plain' '|' '|')"            -d: -f3-
check "from the start"    "$(lines '0|a:b' '|plain' '|:x' '|y:')"        -d: -f-2
check "any order, overlapping" "$(lines '0|a:b:c' '|plain' '|:x' '|y:')" -d: -f 2-3,1,1-2
check "blanks in a list"  "$(lines '0|a:c' '|plain' '|' '|y')"           -d: -f '1 3'
check "-s"                "$(lines '0|a' '|' '|y')"                      -d: -f1 -s
check "-s, not the first" "$(lines '0|d' '|' '|')"                       -sd: -f4
check "--complement"      "$(lines '0|a:d' '|plain' '|' '|y')"           -d: -f2,3 --complement
check "--complement, all" "$(lines '0|' '|plain' '|' '|')"               -d: -f1- --complement
check "--output-delimiter" "$(lines '0|a--c--d' '|plain' '|' '|y')"      -d: -f1,3- --output-delimiter=--
bytes "--output-delimiter=, empty" 'a:b\n' 'a\0b\n'                      -d: -f1,2 --output-delimiter=
bytes "-d ''"             'a\0b\0c\n'  'b\n'                             -d '' -f2
bytes "no newline at the end" 'a:b\nc:d' 'b\nd\n'                        -d: -f2
bytes "no newline, no delimiter" 'abc'  'abc\n'                          -d: -f2
bytes "no newline, -s"    'abc'        ''                                -d: -f2 -s
bytes "empty input"       ''           ''                                -d: -f2
bytes "-z"                'a:b\nc\0d:e\0' 'b\nc\0e\0'                    -z -d: -f2
bytes "-d newline"        'a\nb\nc\n'  'a\nc\n'                          -d $'\n' -f1,3
bytes "-d newline, last"  'a\nb\n'     'b\n'                             -d $'\n' -f2-3
bytes "-d newline, -s"    'a\n'        ''                                -d $'\n' -f2 -s
bytes "-d newline, delimiter" 'a\nb\n\n' 'a,b,\n'                        -d $'\n' -f1- --output-delimiter=,

# Bytes
check "-b"                "$(lines '0|bcd' '|y' '|')"                    -b2-4 text
check "-c"                "$(lines '0|acj' '|x' '|')"                    -c1,3,10 text
check "-n is ignored"     "$(lines '0|ij' '|' '|')"                      -nb 9- text
check "-b, --complement"  "$(lines '0|aefghij' '|x' '|')"                -b2-4 --complement text
check "-b, --output-delimiter" "$(lines '0|ab-cd-g' '|xy' '|')"          -b1-2,3-4,7 --output-delimiter=- text
check "-b, overlapping"   "$(lines '0|abcd-g' '|xy' '|')"                -b1-3,2-4,7 --output-delimiter=- text
bytes "-c cuts characters" '\303\251x\n' '\303\n'                        -c1
bytes "-b, no newline"    'abc\nd'     'b\n\n'                           -b2
bytes "-b, -z"            'ab\nc\0de\0' 'b\0e\0'                         -z -b2
bytes "NUL bytes kept"    'a\0b\n'     '\0b\n'                           -b2-

# Files
check "several files"     "$(lines '0|q' '|s' '|b' '|plain' '|x' '|' "|1${t}2${t}3")"  -d: -f2 open - tabs
check "/dev/stdin"        "$(lines '0|a' '|p' '|:' '|y')"                -b1 /dev/stdin
check "empty file"        "0"                                            -b1 empty
check "no file"           "$(lines '1|q' '|s' '|cut: nope: No such file or directory')"  -d: -f2 nope open
check "a folder"          "$(lines '1|q' '|s' '|cut: dir: Is a directory')"              -d: -f2 dir open

# Large, and lines longer than a chunk
awk 'BEGIN { for (i = 0; i < 100000; i++) printf "%d:%d:%d\n", i, i * 2, i * 3 }' > big
awk 'BEGIN { for (i = 0; i < 100000; i++) printf "%d:%d\n", i, i * 3 }' > want
same "large"              "$(cksum < want)" "$("$bin" -d: -f1,3 big | cksum)"
same "large, through pipes" "$(cksum < want)" "$(cat big | "$bin" -d: -f1,3 | cksum)"
x="$(head -c 200000 /dev/zero | tr '\0' x)"
printf '%s:%s:end\n' "$x" "$x" > long
same "long line, last"    "end"      "$("$bin" -d: -f3 long)"
same "long line, first"   "200001"   "$("$bin" -d: -f1 -s long | wc -c | tr -d ' ')"
same "long line, -b"      "xx:xx"    "$("$bin" -b 199999-200003 long)"
printf '%s' "$x" > undelimited
same "long line, undelimited" "200001" "$("$bin" -d: -f2 undelimited | wc -c | tr -d ' ')"
same "long line, -s"      "0"        "$("$bin" -d: -f2 -s undelimited | wc -c | tr -d ' ')"

# Pipes
same "does not wait for a full buffer" early "$( (echo early; sleep 2; echo late > late) | "$bin" -b1- | (read -r w; [ -e late ] && w=waited; echo "$w"; cat > /dev/null))"
same "reader goes away"   "b"  "$(yes a:b | "$bin" -d: -f2 | head -1)"
same "exit on stdin is data" "$(lines exi aft)" "$(printf 'exit\nafter\n' | "$bin" -c-3)"
same "leaves the caller's input alone" "$(lines q s q s)" "$(printf '1\n2\n' | while read -r _; do "$bin" -d: -f2 open; done)"
status=0; "$bin" -b1 open >&- 2> .err || status=$?
same "closed output"      "1cut: write error: Bad file descriptor" "$status$(cat .err)"
if [ -e /dev/full ]; then
  status=0; "$bin" -b1 open > /dev/full 2> .err || status=$?
  same "full device"      "1cut: write error: No space left on device" "$status$(cat .err)"
fi

# The command line
check "long options"      "$(lines '0|a/c' '|' '|y')"                  --fields=1,3 --delimiter : --only-delimited --output-delimiter /
check "shortened"         "$(lines '0|bc' '|y' '|')"                     --by=2-3 text
check "--characters"      "$(lines '0|a' '|x' '|')"                      --characters 1 text
check "options last"      "$(lines '0|q' '|s')"                          open -f2 -d:
check "--"                "1|cut: -b: No such file or directory"         -b1 -- -b
refuse "no list"          "you must specify a list of bytes, characters, or fields"  -d:
refuse "two lists"        "only one list may be specified"               -b1 -f2
refuse "long delimiter"   "the delimiter must be a single character"     -d:: -f1
refuse "-d with -b"       "an input delimiter may be specified only when operating on fields"  -d: -b1
refuse "-s with -b"       "suppressing non-delimited lines makes sense
|${t}only when operating on fields"                                      -s -b1
refuse "field 0"          "fields are numbered from 1"                   -f0
refuse "byte 0"           "byte/character positions are numbered from 1" -b0-2
refuse "empty list"       "fields are numbered from 1"                   -f ''
refuse "lone dash"        "invalid range with no endpoint: -"            -f -
refuse "decreasing"       "invalid decreasing range"                     -f3-2
refuse "two dashes"       "invalid field range"                          -f1-2-3
refuse "two dashes, -b"   "invalid byte or character range"              -b1--
refuse "not a number"     "invalid field value 'x,2'"                    -f1x,2
refuse "not a number, -b" "invalid byte/character position 'x'"          -bx
refuse "too large"        "field number '99999999999999999999' is too large"  -f1,99999999999999999999,2
refuse "bad option"       "invalid option -- 'x'"                        -x
refuse "bad long option"  "unrecognized option '--nope'"                 --nope
refuse "no value"         "option requires an argument -- 'f'"           -f
refuse "no value, long"   "option '--fields' requires an argument"       --fields
refuse "value not taken"  "option '--complement' doesn't allow an argument"  --comp=1
refuse "ambiguous"        "option '--c' is ambiguous; possibilities: '--characters' '--complement'"  --c
same "--help"             "Usage: cut OPTION... [FILE]..."               "$("$bin" --help | head -1)"
same "--version"          "cut (silica-examples) 1.0"                    "$("$bin" --version)"

exit "$failed"
