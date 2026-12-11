#!/usr/bin/env bash
# CI check for unix/uniq. .github/scripts/run-examples.sh runs it from the repository root after
# `silica build unix/uniq`. It checks the output, the messages and the exit statuses.
set -uo pipefail

bin="$PWD/unix/uniq/.silica-build/uniq/uniq"
work="$(mktemp -d "${TMPDIR:-/tmp}/silica-uniq.XXXXXX")"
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
# bytes <label> <expected, for printf> <input, for printf> <args...>: to the byte.
bytes() {
  local label="$1" want="$2" input="$3"; shift 3
  printf "$want" > .want; printf "$input" | "$bin" "$@" > .out
  same "$label" "$(od -c < .want)" "$(od -c < .out)"
}
help="|Try 'uniq --help' for more information."

# in: one a, two b, one c, three d, two e.
printf 'a\nb\nb\nc\nd\nd\nd\ne\ne\n' > in
cp in f
: > empty
mkdir dir

# What to print
check "plain"              "$(lines '0|a' '|b' '|c' '|d' '|e')"
check "a file"             "$(lines '0|a' '|b' '|c' '|d' '|e')"              f
check "- -"                "$(lines '0|a' '|b' '|c' '|d' '|e')"              - -
check "empty file"         "0"                                               empty
check "/dev/stdin"         "$(lines '0|a' '|c')"                             -u /dev/stdin
check "-c"                 "$(lines '0|      1 a' '|      2 b' '|      1 c' '|      3 d' '|      2 e')"  -c
check "-d"                 "$(lines '0|b' '|d' '|e')"                        -d
check "-u"                 "$(lines '0|a' '|c')"                             -u
check "-D"                 "$(lines '0|b' '|b' '|d' '|d' '|d' '|e' '|e')"    -D
check "-cd"                "$(lines '0|      2 b' '|      3 d' '|      2 e')"  -cd
check "-cu"                "$(lines '0|      1 a' '|      1 c')"             -cu
check "-du"                "0"                                               -du
check "-Du"                "$(lines '0|b' '|d' '|d' '|e')"                   -Du
check "-D, none"           "$(lines '0|b' '|b' '|d' '|d' '|d' '|e' '|e')"    --all-repeated=none
check "-D, separate"       "$(lines '0|b' '|b' '|' '|d' '|d' '|d' '|' '|e' '|e')"     --all-repeated=separate
check "-D, prepend"        "$(lines '0|' '|b' '|b' '|' '|d' '|d' '|d' '|' '|e' '|e')"  --all-repeated=prepend
groups=('|a' '|' '|b' '|b' '|' '|c' '|' '|d' '|d' '|d' '|' '|e' '|e')
check "--group"            "0$(lines "${groups[@]}")"                        --group
check "--group=separate"   "0$(lines "${groups[@]}")"                        --group=separate
check "--group=prepend"    "0$(lines '|' "${groups[@]}")"                    --group=prepend
check "--group=append"     "0$(lines "${groups[@]}" '|')"                    --group=append
check "--group=both"       "0$(lines '|' "${groups[@]}" '|')"                --group=both
for o in --group --group=both --all-repeated=prepend -c -d -D; do check "empty, $o" "0" $o empty; done

# Lines to the byte
bytes "no newline at the end"      'a\nb\n'               'a\na\nb'
bytes "no newline, repeated"       'a\n'                  'a\na'
bytes "no newline, -c"             '      2 a\n'          'a\na' -c
bytes "no newline, -d"             'a\n'                  'a\na' -d
bytes "one line"                   'a\n'                  'a'
bytes "empty lines"                '\nx\n\n'              '\n\nx\n\n'
bytes "empty lines, -c"            '      2 \n      1 x\n      1 \n'  '\n\nx\n\n' -c
bytes "only an empty line, --group=both" '\n\n\n'         '\n' --group=both
bytes "a prefix is not a repeat"   'ab\na\nabc\n'         'ab\na\nabc\n'
bytes "a space matters"            'a\na \n'              'a\na \n'
bytes "NUL and other bytes"        'a\0b\na\0c\n\377\n'   'a\0b\na\0b\na\0c\n\377\n\377\n'
bytes "not sorted"                 'a\nb\na\n'            'a\nb\na\n'
bytes "-z"                         'a\nb\0c\0'            'a\nb\0a\nb\0c' -z
bytes "-zc"                        '      2 a\0      1 b\0'  'a\0a\0b\0' -zc
bytes "-z --group"                 'a\0a\0\0b\0'          'a\0a\0b\0' -z --group
bytes "-z, a newline ends a field" 'a\nx\0'               'a\nx\0b\nx\0' -z -f 1

# What to compare
bytes "-i"                 'a\nb\n'              'a\nA\nb\n' -i
bytes "-i, not letters"    '[\n{\n@\n`\n'        '[\n{\n@\n`\n' -i
bytes "-i -D"              'aX\nAx\n'            'aX\nAx\nb\n' -iD
bytes "-f"                 '1 a\n3 b\n'          '1 a\n2 a\n3 b\n' -f 1
bytes "-f, blanks count"   '1 a\n2  a\n'         '1 a\n2  a\n' -f 1
bytes "-f, tabs, leading"  ' \t1\ta\n'           ' \t1\ta\n2\ta\n' -f1
bytes "-f, too many"       'a b\n'               'a b\nc\n\n' -f 9
bytes "-s"                 'xa\nxb\n'            'xa\nya\nxb\n' -s 1
bytes "-s, too many"       'xa\n'                'xa\nyb\nz\n' -s 99999999999999999999999
bytes "-w"                 'ab1\nac1\n'          'ab1\nab2\nac1\n' -w 2
bytes "-w, short lines"    'a\nab\n'             'a\nab\nabc\n' -w 2
bytes "-w 0"               'a\n'                 'a\nb\nc\n' -w 0
bytes "-f -s -w"           '1 xab\n1 xb\n'       '1 xab\n2 yac\n1 xb\n' -f 1 -s 2 -w1
bytes "-1"                 '1 a\n'               '1 a\n2 a\n' -1
bytes "-12 is twelve"      '1 a\n'               '1 a\n2 b\n' -12
bytes "-f 5 -1 is one"     '1 a\n3 b\n'          '1 a\n2 a\n3 b\n' -f5 -1
bytes "+1"                 'xa\n'                'xa\nya\n' +1

# Chunks, size, pipes
bytes "line by line"       '      3 a\n      1 b\n' 'a\na\na\nb\n' -c
(printf 'a\na'; sleep 1; printf 'a\naa\nb\n') | "$bin" -c > .out
same "a line in two reads" "$(lines '      1 a' '      2 aa' '      1 b')" "$(cat .out)"
awk 'BEGIN { for (i = 0; i < 300000; i++) print "line number " int(i / 3) }' > big
awk 'BEGIN { for (i = 0; i < 100000; i++) print "line number " i }' > once
sum() { cksum < "$1"; }
"$bin" big > copy;              same "large"             "$(sum once)" "$(sum copy)"
cat big | "$bin" -d > copy;     same "large, piped, -d"  "$(sum once)" "$(sum copy)"
"$bin" -D big > copy;           same "large, -D"         "$(sum big)" "$(sum copy)"
"$bin" -u big > copy;           same "large, -u"         "" "$(cat copy)"
awk '{ printf "      3 %s\n", $0 }' once > want
"$bin" -c big > copy;           same "large, -c"         "$(sum want)" "$(sum copy)"
same "one line a million times" "1000000 y" "$(yes | head -1000000 | "$bin" -c)"
head -c 3000000 /dev/zero | tr '\0' x > long; echo >> long
cat long long > two; echo end >> two; (cat long; echo end) > want
"$bin" two > copy;              same "long lines"        "$(sum want)" "$(sum copy)"
same "does not wait for the end" early "$( (echo early; sleep 2; echo late > late) | "$bin" | (read -r w; [ -e late ] && w=waited; echo "$w"; cat > /dev/null))"
same "reader goes away"    "1" "$(awk 'BEGIN { for (i = 1; i < 2000000; i++) print i }' | "$bin" | head -1)"
same "exit on stdin is data" "$(lines exit after)" "$(printf 'exit\nafter\n' | "$bin")"
same "leaves the caller's input alone" "$(lines a c a c)" "$(printf '1\n2\n' | while read -r _; do "$bin" -u f; done)"

# Errors
check "no file"            "1|uniq: nope: No such file or directory"         nope
check "a folder"           "1|uniq: error reading 'dir': Is a directory"     dir
status=0; "$bin" f >&- 2> .err || status=$?
same "closed output"       "1uniq: write error: Bad file descriptor" "$status$(cat .err)"
if [ -e /dev/full ]; then
  for o in -u -d --group; do
    status=0; "$bin" $o f > /dev/full 2> .err || status=$?
    same "full device, $o" "1uniq: write error: No space left on device" "$status$(cat .err)"
  done
fi
check "an output file"     "1|uniq: out: writing to an output file is not supported; use '>' instead"  f out
same  "and it is not made" "no" "$([ -e out ] && echo yes || echo no)"

# The command line
check "operand first"      "$(lines '0|a' '|c')"                     f -u
check "long"               "$(lines '0|      2 b' '|      3 d' '|      2 e')"  --count --repeated
check "shortened"          "$(lines '0|b' '|b' '|' '|d' '|d' '|d' '|' '|e' '|e')"  --all=sep
check "--skip-chars 1"     "0|a"                                     --skip-chars 1
check "--check-chars=0"    "0|a"                                     --check-chars=0
check "--"                 "1|uniq: -c: No such file or directory"   -- -c
check "-- +1"              "1|uniq: +1: No such file or directory"   -- +1
check "extra operand"      "$(lines "1|uniq: extra operand 'z'" "$help")"  x y z
check "bad option"         "$(lines "1|uniq: invalid option -- 'x'" "$help")"  -cx
check "bad long option"    "$(lines "1|uniq: unrecognized option '--no=1'" "$help")"  --no=1
check "ambiguous, --skip"  "$(lines "1|uniq: option '--skip' is ambiguous; possibilities: '--skip-fields' '--skip-chars'" "$help")"  --skip
check "--count=1"          "$(lines "1|uniq: option '--count' doesn't allow an argument" "$help")"  --count=1
check "-f alone"           "$(lines "1|uniq: option requires an argument -- 'f'" "$help")"  -f
check "--skip-fields alone" "$(lines "1|uniq: option '--skip-fields' requires an argument" "$help")"  --skip-fields
check "-f x"               "1|uniq: x: invalid number of fields to skip"   -f x
check "-s -1"              "1|uniq: -1: invalid number of bytes to skip"   -s -1
check "-w 2x"              "1|uniq: 2x: invalid number of bytes to compare"  -w 2x
check "-w ''"              "1|uniq: : invalid number of bytes to compare"  -w ''
check "-cD"                "$(lines '1|uniq: printing all duplicated lines and repeat counts is meaningless' "$help")"  -cD
for o in -c -d -D -u; do
  check "--group $o"       "$(lines '1|uniq: --group is mutually exclusive with -c/-d/-D/-u' "$help")"  --group $o
done
check "--group=x"          "$(lines "1|uniq: invalid argument 'x' for '--group'" '|Valid arguments are:' "|  - 'prepend'" "|  - 'append'" "|  - 'separate'" "|  - 'both'" "$help")"  --group=x
check "--all-repeated="    "$(lines "1|uniq: ambiguous argument '' for '--all-repeated'" '|Valid arguments are:' "|  - 'none'" "|  - 'prepend'" "|  - 'separate'" "$help")"  --all-repeated=
same  "--help"             "Usage: uniq [OPTION]... [INPUT]"         "$("$bin" --help | head -1)"
same  "--version"          "uniq (silica-examples) 1.0"              "$("$bin" --version)"

exit "$failed"
