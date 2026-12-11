#!/usr/bin/env bash
# CI check for unix/sort. .github/scripts/run-examples.sh runs it from the repository root after
# `silica build unix/sort`. It sorts files in a scratch folder and checks the output, the
# messages and the exit statuses.
set -uo pipefail

bin="$PWD/unix/sort/.silica-build/sort/sort"
work="$(mktemp -d "${TMPDIR:-/tmp}/silica-sort.XXXXXX")"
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
# t <label> <input, with printf escapes> <expected> <args...>: expected is the exit status, a
# space, then the lines of standard output and standard error joined by '|'.
t() {
  local label="$1" input="$2" want="$3" status=0; shift 3
  printf -- "$input" | "$bin" "$@" > .out 2> .err || status=$?
  same "$label" "$want" "$status $(cat .out .err | tr '\n' '|')"
}
try="|Try 'sort --help' for more information.|"
sum() { cksum < "$1"; }

# Plain
t "plain"                  'b\na\nC\n'             '0 C|a|b|'
t "no newline at the end"  'b\na'                  '0 a|b|'
t "empty"                  ''                      '0 '
t "blank lines"            'b\n\na\n\n'            '0 ||a|b|'
t "shorter first"          'ab\na\nabc\n'          '0 a|ab|abc|'
t "more than 7 bytes"      'abcdefgz\nabcdefga\nabcdefg\n' '0 abcdefg|abcdefga|abcdefgz|'
t "bytes over 127 last"    '\377\nz\n\300\n'       "0 z|$(printf '\300')|$(printf '\377')|"
t "-r"                     'a\nc\nb\n'             '0 c|b|a|'               -r
t "-u"                     'b\na\nb\na\n'          '0 a|b|'                 -u
same "-z"                  "$(printf 'a\0b\nx\0' | cksum)" "$(printf 'b\nx\0a' | "$bin" -z | cksum)"
same "NUL bytes kept"      "$(printf 'a\0a\na\0b\n' | cksum)" "$(printf 'a\0b\na\0a\n' | "$bin" | cksum)"

# Numbers
t "-n"                     '10\n9\n-3\n-20\n0\n'   '0 -20|-3|0|9|10|'       -n
t "-n, fractions"          '1.5\n1.05\n.5\n-.5\n'  '0 -.5|.5|1.05|1.5|'     -n
t "-n, 0.0001"             '0.0002\n0\n0.0001\n'   '0 0|0.0001|0.0002|'     -n
t "-n, many digits"        '100000000000000000000000002\n100000000000000000000000001\n99\n' '0 99|100000000000000000000000001|100000000000000000000000002|' -n
t "-n, many negative"      '-100000000000000000000000001\n-100000000000000000000000002\n' '0 -100000000000000000000000002|-100000000000000000000000001|' -n
t "-n, not numbers"        'x\n1\n-1\n+5\n'        '0 -1|+5|x|1|'           -n
t "-n, equal, last resort" '1.0\n01\n1\n'          '0 01|1|1.0|'            -n
t "-ns, as they came"      '1.0\n01\n1\n'          '0 1.0|01|1|'            -ns
t "-nu, the first"         '1.0\n01\n1\n'          '0 1.0|'                 -nu
t "-nr"                    '2\n10\n1\n'            '0 10|2|1|'              -nr
t "-g"                     '1e3\n5\n-inf\nnan\nx\ninf\n1e-2\n+7\n-2E1\n' '0 x|nan|-inf|-2E1|1e-2|5|+7|1e3|inf|' -g
t "-g, long"               '1e400\n2e399\n-1e400\n' '0 -1e400|2e399|1e400|' -g
t "-h"                     '1G\n2K\n3\n-1M\n1M\n900K\n0\n1023\n' '0 -1M|0|3|1023|2K|900K|1M|1G|' -h
t "-M"                     'mar\nJAN\nx\n  Feb\ndecember\n' '0 x|JAN|  Feb|mar|december|' -M
t "-V"                     'f10\nf2\nf1\nf1~\n'    '0 f1~|f1|f2|f10|'       -V
t "-V, suffixes"           'abc-1.01a.tgz\nabc-1.012b.tgz\nabc-1.007.tgz\n' '0 abc-1.01a.tgz|abc-1.007.tgz|abc-1.012b.tgz|' -V

# Which bytes count
t "-f"                     'b\nA\na\nB\n'          '0 A|a|B|b|'             -f
t "-fu"                    'b\nA\na\nB\n'          '0 A|b|'                 -fu
t "-d"                     'a-c\nab\n(aa\n'        '0 (aa|ab|a-c|'          -d
t "-i"                     'a\001z\nab\n'          "0 ab|a$(printf '\001')z|" -i
t "-b"                     '  b\n a\nc\n'          '0  a|  b|c|'            -b

# Keys
t "-k2"                    'x b\ny a\nz c\n'       '0 y a|x b|z c|'         -k2
t "-k2n"                   'a 10\nb 9\n'           '0 b 9|a 10|'            -k2n
t "-k 2,2 -k 1,1r"         'a 1\nb 1\nc 0\n'       '0 c 0|b 1|a 1|'         -k 2,2 -k 1,1r
t "-t"                     'a:3\nb:1\nc:2\n'       '0 b:1|c:2|a:3|'         -t: -k2
t "-t, empty fields"       'a::2\nb:x:1\n'         '0 b:x:1|a::2|'          -t : -k3,3n
t "-t '\\0'"               'b\na\n'                '0 a|b|'                 -t '\0' -k1
t "characters"             'xxb\nyya\n'            '0 yya|xxb|'             -k1.3
t "characters, to"         'a2z\nb1a\n'            '0 b1a|a2z|'             -s -k1.2,1.2
t "blanks in a field"      'a  2\nb 10\n'          '0 a  2|b 10|'           -k2
t "-k with b"              'a  2\nb 1\n'           '0 b 1|a  2|'            -k2b,2
t "own options only"       'a 2\nb 10\n'           '0 a 2|b 10|'            -r -k2n
t "-r for the keys"        'a 2\nb 10\n'           '0 b 10|a 2|'            -r -k2,2 -n
t "stop before start"      'a b\na a\n'            '0 a a|a b|'             -k2,1
t "a field too many"       'b\na\n'                '0 a|b|'                 -k9
t "-u with -k"             'a 1\nb 1\nc 2\n'       '0 a 1|c 2|'             -u -k2,2
t "-s with -k"             'b 1\na 1\n'            '0 b 1|a 1|'             -s -k2,2

# Checking
t "-c, sorted"             'a\nb\nb\n'             '0 '                     -c
t "-c"                     'b\na\n'                '1 sort: -:2: disorder: a|' -c
t "-cu"                    'a\na\n'                '1 sort: -:2: disorder: a|' -cu
t "-C"                     'b\na\n'                '1 '                     -C
t "--check=quiet"          'b\na\n'                '1 '                     --check=quiet
t "-c -n"                  '9\n10\n'               '0 '                     -cn

# Files
printf 'c\na' > f1; printf 'b\n' > f2; printf 'a\nc\ne\n' > m1; printf 'b\nd\n' > m2; printf 'c\nf\n' > m3; mkdir dir
t "files"                  ''                      '0 a|b|c|'               f1 f2
t "-"                      'aa\n'                  '0 a|aa|c|'              - f1
t "-m"                     ''                      '0 a|b|c|c|d|e|f|'       -m m1 m2 m3
t "-mu"                    ''                      '0 a|b|c|d|e|f|'         -mu m1 m2 m3
t "-m does not sort"       ''                      '0 b|c|a|'               -m f1 f2
t "-m, an empty file"      ''                      '0 a|b|c|d|e|'           -m m1 /dev/null m2
printf 'b\na\n' > f3
t "-c FILE"                ''                      '1 sort: f3:2: disorder: a|' -c f3
t "no file"                ''                      '2 sort: cannot read: nope: No such file or directory|' f1 nope
t "a folder"               ''                      '2 sort: read failed: dir: Is a directory|' dir

# Large
awk 'BEGIN { for (i = 0; i < 100000; i++) printf "%06d %d\n", (i * 7919) % 100003, i }' > big
"$bin" big > copy
same "100000 lines, kept"   "100000" "$(wc -l < copy | tr -d ' ')"
same "100000 lines, sorted" "0"      "$(awk '$0 < last { n++ } { last = $0 } END { print n + 0 }' copy)"
same "100000 lines, pipes"  "$(sum copy)" "$(cat big | "$bin" | cat | cksum)"
same "reader goes away"     "000000 0" "$("$bin" big | head -1)"
yes same | head -200000 > dup
same "equal lines, -u"      "same"   "$("$bin" -u dup)"
awk 'BEGIN { for (i = 0; i < 200000; i++) printf "x"; print "b"; for (i = 0; i < 200000; i++) printf "x"; print "a" }' > long
same "long lines"           "ab"     "$("$bin" long | tr -d 'x\n')"
same "the caller's input"   "a b 1 a b 2 " "$(printf '1\n2\n' | while read -r n; do "$bin" f3; echo "$n"; done | tr '\n' ' ')"

# Output errors
status=0; "$bin" f1 >&- 2> .err || status=$?
same "closed output"        "2sort: write failed: 'standard output': Bad file descriptor" "$status$(cat .err)"
if [ -e /dev/full ]; then
  status=0; "$bin" f1 > /dev/full 2> .err || status=$?
  same "full device"        "2sort: write failed: 'standard output': No space left on device" "$status$(cat .err)"
fi

# The command line
t "options last"           ''                      '0 c|a|'                 f1 -r
t "long"                   '9 x\n10 y\n'           '0 10 y|9 x|'            --numeric-sort --reverse
t "--key=, --field-sep="   'a:2\nb:1\n'            '0 b:1|a:2|'             --key=2 --field-sep=:
t "--sort="                '9\n10\n'               '0 9|10|'                --sort=num
t "--"                     ''                      '2 sort: cannot read: -n: No such file or directory|' -- -n
t "-S, -T, --parallel"     'b\na\n'                '0 a|b|'                 -S 1M -T /tmp --parallel=4
t "bad option"             ''                      "2 sort: invalid option -- 'x'$try" -x
t "no value"               ''                      "2 sort: option requires an argument -- 'k'$try" -k
t "bad long option"        ''                      "2 sort: unrecognized option '--nope'$try" --nope
t "ambiguous"              ''                      "2 sort: option '--ignore' is ambiguous; possibilities: '--ignore-leading-blanks' '--ignore-case' '--ignore-nonprinting'$try" --ignore
t "-k 0"                   ''                      "2 sort: field number is zero: invalid field specification '0'|" -k 0
t "-k 1.0"                 ''                      "2 sort: character offset is zero: invalid field specification '1.0'|" -k 1.0
t "-k x"                   ''                      "2 sort: invalid number at field start: invalid count at start of 'x'|" -k x
t "-k 1x"                  ''                      "2 sort: stray character in field spec: invalid field specification '1x'|" -k 1x
t "-t xx"                  ''                      "2 sort: multi-character tab 'xx'|" -t xx
t "-t ''"                  ''                      "2 sort: empty tab|"     -t ''
t "-gn"                    ''                      "2 sort: options '-gn' are incompatible|" -n -g
t "-cC"                    ''                      "2 sort: options '-cC' are incompatible|" -c -C
t "-c, two files"          ''                      "2 sort: extra operand 'f2' not allowed with -c|" -c f1 f2
t "-o"                     ''                      "2 sort: -o is not supported; redirect the output instead|" -o x
t "-R"                     ''                      "2 sort: -R is not supported|" -R
same "--help"              "Usage: sort [OPTION]... [FILE]..." "$("$bin" --help | head -1)"
same "--version"           "sort (silica-examples) 1.0" "$("$bin" --version)"

exit "$failed"
