#!/usr/bin/env bash
# CI check for unix/tr. .github/scripts/run-examples.sh runs it from the repository root after
# `silica build unix/tr`. It checks the output, the messages and the exit statuses.
set -uo pipefail

bin="$PWD/unix/tr/.silica-build/tr/tr"
work="$(mktemp -d "${TMPDIR:-/tmp}/silica-tr.XXXXXX")"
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
# t <input (a printf format)> <expected output (the same)> <args...>: and nothing on stderr.
t() {
  local in="$1" want="$2" status=0; shift 2
  printf "$in" | "$bin" "$@" > .out 2> .err || status=$?
  printf "$want" > .want
  same "tr $*" "0 $(od -An -c .want)" "$status $(od -An -c .out)$(cat .err)"
}
# bad <expected stderr> <args...>: and exit status 1.
bad() {
  local want="$1" status=0; shift
  "$bin" "$@" > .out 2> .err < /dev/null || status=$?
  same "tr $*" "1$want" "$status$(cat .out .err)"
}
help="Try 'tr --help' for more information."

# Translating
t 'hello\n' 'HELLO\n'                       a-z A-Z
t 'hello' 'HELLO'                           '[:lower:]' '[:upper:]'
t 'Hello' 'hello'                           '[:upper:]' '[:lower:]'
t 'aB' 'aB'                                 '[:lower:]' '[:lower:]'
t 'aB3' 'bb9'                               '[:upper:]a0-9' '[:lower:]b[9*]'
t 'abcd' 'xyyy'                             abcd xy
t 'abcd' 'xycd'                             -t abcd xy
t 'abcd' 'abcd'                             -t abcd ''
t 'aab' '22b'                               aa 12
t 'abc' 'abc'                               '' ''
t 'abc' 'abc'                               '' x
t 'a b\n' 'a_b_'                            -c a-z _
t 'a-b' 'x-b'                               -- a x
t 'a-b' 'a_b'                               - _
t 'a-c' 'x_c'                               a- x_
t 'b-' 'by'                                 a- xy
t 'a-c' 'xyz'                               'a\-c' xyz
t '[a]' '(a)'                               '[]' '()'
t '[b]' '[x]'                               '[a-c]' '[xxx]'
t 'abcde' 'xyyyz'                           abcde 'x[y*]z'
t 'abcde' 'xyyzz'                           abcde 'x[y*2]z'
t '0123456789' 'xxxxxxxxyy'                 0-9 '[x*010]y'
t 'ab' 'xy'                                 ab 'x[q*]y'
t 'ab' 'xq'                                 ab 'xq[y*]'
t 'a:*]' 'ax*]'                             '[:*2]' '[xx'
t 'e' 'x'                                   '[=e=]' x
t 'a\tb' 'a b'                              '\t' ' '
t 'a\\b' 'a/b'                              '\\' /
t 'aA' 'A\001'                              'aA' '\101\1'
t 'a b' 'a\000b'                            ' ' '\000'
t 'a\000b' 'a b'                            '\0' ' '
t '\377\200' 'xy'                           '\377\200' xy
t '\377\200a' 'XXX'                         '\1-\377' X
t 'a1' 'b1'                                 -A a b

# Deleting
t 'hello' 'heo'                             -d l
t 'a1b2\n' '12'                             -d -c 0-9
t 'a1b2\n' '12'                             -Cd 0-9
t 'a\r\nb\r\n' 'a\nb\n'                     -d '\r'
t 'a\000b' 'ab'                             -d '\000'
t 'aaa' ''                                  -d a
t 'a-b]c' 'abc'                             -d ']-'
t 'abc' 'abc'                               -d ''

# Squeezing
t 'aabbccaa' 'abcca'                        -s ab
t 'a  b   c' 'a b c'                        -s ' '
t 'aabb  ' 'aabb '                          -cs a-z
t 'aabbcc' 'xyz'                            -s abc xyz
t 'aabbcc' 'xcc'                            -s ab x
t 'one, two;  three' 'one\ntwo\nthree'      -cs a-z '\n'
t 'aabbccdd' 'bcc'                          -ds ad b
t 'ab1b' 'ab'                               -ds 0-9 b
t 'abc12' '12'                              -dsc 0-9 x
t 'a\000\000b' 'a\000b'                     -s '\0'

# Every class
all="$(i=1; while [ $i -lt 128 ]; do printf '\\%03o' $i; i=$((i + 1)); done)"
printf "$all" > all
class() { same "[:$1:]" "$2" "$("$bin" -dc "[:$1:]" < all | od -An -v -t u1 | wc -w | awk '{print $1}')"; }
class alnum 62; class alpha 52; class blank 2; class cntrl 32; class digit 10; class graph 94
class lower 26; class print 95; class punct 32; class space 6; class upper 26; class xdigit 22
same "[:punct:] bytes" '!"#$%&'"'"'()*+,-./:;<=>?@[\]^_`{|}~' "$("$bin" -dc '[:punct:]' < all)"

# Wrong sets
bad "tr: range-endpoints of 'z-a' are in reverse collating sequence order" z-a x
bad "tr: range-endpoints of '\\002-\\001' are in reverse collating sequence order" '\2-\1' x
bad "tr: missing character class name '[::]'" -d '[::]'
bad "tr: missing equivalence class character '[==]'" -d '[==]'
bad "tr: invalid character class 'nope'" -d '[:nope:]'
bad "tr: ab: equivalence class operand must be a single character" -d '[=ab=]'
bad "tr: invalid repeat count 'z' in [c*n] construct" a '[x*z]'
bad "tr: invalid repeat count '08' in [c*n] construct" a '[x*08]'
bad "tr: the [c*] repeat construct may not appear in string1" '[a*]' x
bad "tr: only one [c*] repeat construct may appear in string2" a-z '[x*][y*]'
bad "tr: the [c*] construct may appear in string2 only when translating" -ds a '[x*]'
bad "tr: [=c=] expressions may not appear in string2 when translating" a '[=x=]'
bad "$(lines 'tr: when translating, the only character classes that may appear in' "string2 are 'upper' and 'lower'")" a '[:digit:]'
bad "tr: misaligned [:upper:] and/or [:lower:] construct" a-z '[:upper:]'
bad "tr: misaligned [:upper:] and/or [:lower:] construct" 'a[:lower:]' '[:upper:]'
bad "$(lines 'tr: when translating with string1 longer than string2,' 'the latter string must not end with a character class')" '[:upper:]0-9' '[:lower:]'
bad "tr: when not truncating set1, string2 must be non-empty" a ''
bad "$(lines 'tr: when translating with complemented character classes,' 'string2 must map all characters in the domain to one')" -c '[:digit:]' ab
same "warning, octal" "$(lines 'tr: warning: the ambiguous octal escape \400 is being' "	interpreted as the 2-byte sequence \\040, 0" 'a1')" "$(printf 'a0' | "$bin" '\400' ' 1' 2>&1)"
same "warning, backslash" "$(lines 'tr: warning: an unescaped backslash at end of string is not portable' 'a/b')" "$(printf 'a\\b' | "$bin" '\' / 2>&1)"

# The command line
two="Two strings must be given when translating."
bad "$(lines 'tr: missing operand' "$help")"
bad "$(lines 'tr: missing operand' "$help")" -d
bad "$(lines "tr: missing operand after 'a'" "$two" "$help")" a
bad "$(lines "tr: missing operand after 'a'" "Two strings must be given when both deleting and squeezing repeats." "$help")" -ds a
bad "$(lines "tr: extra operand 'b'" "Only one string may be given when deleting without squeezing repeats." "$help")" -d a b
bad "$(lines "tr: extra operand '-d'" "$help")" a b -d
bad "$(lines "tr: extra operand '\\\\n'" "Only one string may be given when deleting without squeezing repeats." "$help")" -d a '\n'
bad "$(lines "tr: invalid option -- 'x'" "$help")" -dx a
bad "$(lines "tr: unrecognized option '--nope'" "$help")" --nope a
bad "$(lines "tr: option '--delete' doesn't allow an argument" "$help")" --del=1 a
t 'hello' 'heo'      --delete l
t 'hello' 'helo'     --squeeze-repeats l
t 'hello' 'll'       --comp --del l
t 'abc' 'xbc'        --truncate-set1 abc x
same "--help"    "Usage: tr [OPTION]... STRING1 [STRING2]" "$("$bin" --help | head -1)"
same "--version" "tr (silica-examples) 1.0" "$("$bin" --version)"

# Large and binary: there and back, and runs that cross chunks
head -c 300000 /dev/urandom > bin
"$bin" '\000-\177\200-\377' '\200-\377\000-\177' < bin > there
same "binary, changed" 1 "$(cmp -s bin there; echo $?)"
"$bin" '\000-\177\200-\377' '\200-\377\000-\177' < there > back
same "binary, and back" "$(cksum < bin)" "$(cksum < back)"
head -c 200000 /dev/zero > zeros
same "a long run" "1" "$("$bin" -s '\0' < zeros | wc -c | awk '{print $1}')"
same "a long run, translated" "x" "$("$bin" -s '\0' x < zeros)"
same "all deleted" "0" "$("$bin" -d '\0' < zeros | wc -c | awk '{print $1}')"
same "a run across reads" "ab" "$( (printf aa; sleep 1; printf aab) | "$bin" -s a)"
yes 'the quick brown fox' | head -200000 > big
yes 'THE QUICK BROWN FOX' | head -200000 > want
same "large" "$(cksum < want)" "$("$bin" a-z A-Z < big | cksum)"
same "large, through pipes" "$(cksum < big)" "$(cat big | "$bin" a-z A-Z | "$bin" A-Z a-z | cksum)"

# Pipes and errors
t '' '' a b
same "does not wait for a full buffer" EARLY "$( (echo early; sleep 2; echo late > late) | "$bin" a-z A-Z | (read -r w; [ -e late ] && w=waited; echo "$w"; cat > /dev/null))"
same "reader goes away" "n" "$(yes | "$bin" y n | head -1)"
same "exit on stdin is data" "$(lines EXIT AFTER)" "$(printf 'exit\nafter\n' | "$bin" a-z A-Z)"
status=0; "$bin" a b < . > .out 2> .err || status=$?
same "a folder"      "1tr: read error: Is a directory" "$status$(cat .err)"
status=0; "$bin" a b <&- 2> .err || status=$?
same "closed input"  "1tr: read error: Bad file descriptor" "$status$(cat .err)"
status=0; echo a | "$bin" a b >&- 2> .err || status=$?
same "closed output" "1tr: write error: Bad file descriptor" "$status$(cat .err)"
if [ -e /dev/full ]; then
  status=0; echo a | "$bin" a b > /dev/full 2> .err || status=$?
  same "full device" "1tr: write error: No space left on device" "$status$(cat .err)"
fi

exit "$failed"
