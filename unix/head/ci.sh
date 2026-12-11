#!/usr/bin/env bash
# CI check for unix/head. .github/scripts/run-examples.sh runs it from the repository root after
# `silica build unix/head`. It prints files in a scratch folder and checks the output, the
# messages and the exit statuses.
set -uo pipefail

bin="$PWD/unix/head/.silica-build/head/head"
work="$(mktemp -d "${TMPDIR:-/tmp}/silica-head.XXXXXX")"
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
# bytes <label> <expected, for printf> <args...>: the same, for exact bytes of output
bytes() {
  local label="$1" want="$2"; shift 2
  same "$label" "$(printf "$want" | od -c)" "$("$bin" "$@" < in | od -c)"
}
hint="|Try 'head --help' for more information."

i=1; while [ $i -le 12 ]; do echo $i; i=$((i + 1)); done > n
printf 'a\nb\nc' > open       # no newline at the end
printf 'x\0y\0z\0' > nul
printf 'in1\nin2\nin3\n' > in
: > empty
mkdir dir

# Lines
bytes "ten lines"          '1\n2\n3\n4\n5\n6\n7\n8\n9\n10\n'  n
bytes "-n"                 '1\n2\n'            -n 2 n
bytes "-n2"                '1\n2\n'            -n2 n
bytes "-n +2"              '1\n2\n'            -n +2 n
bytes "-n 0"               ''                  -n 0 n
bytes "-n, more than all"  'a\nb\nc'           -n 99 open
bytes "-n, huge"           'a\nb\nc'           -n 99999999999999999999999 open
bytes "-n 3, open end"     'a\nb\nc'           -n 3 open
bytes "-n 2, open end"     'a\nb\n'            -n 2 open
bytes "-n 1k"              'a\nb\nc'           -n 1k open
bytes "empty file"         ''                  empty
bytes "standard input"     'in1\nin2\nin3\n'
bytes "-"                  'in1\n'             -n 1 -
bytes "/dev/stdin"         'in1\n'             -n 1 /dev/stdin
bytes "-n -10"             '1\n2\n'            -n -10 n
bytes "-n -12"             ''                  -n -12 n
bytes "-n -99"             ''                  -n -99 n
bytes "-n -0"              'a\nb\nc'           -n -0 open
bytes "-n -1, open end"    'a\nb\n'            -n -1 open
bytes "-n -2, open end"    'a\n'               -n -2 open
bytes "-n -3, open end"    ''                  -n -3 open
bytes "-n -1, empty"       ''                  -n -1 empty
bytes "-n -2, stdin"       'in1\n'             -n -2
bytes "-z"                 'x\0'               -z -n 1 nul
bytes "-z, -n -1"          'x\0y\0'            -zn-1 nul

# Bytes
bytes "-c"                 '1\n2'              -c 3 n
bytes "-c 0"               ''                  -c 0 n
bytes "-c, more than all"  'a\nb\nc'           -c 1KiB open
bytes "-c -1"              'a\nb\n'            -c -1 open
bytes "-c -5"              ''                  -c -5 open
bytes "-c -99"             ''                  -c -99 open
bytes "-c -0"              'a\nb\nc'           -c -0 open
bytes "-c -6, stdin"       'in1\nin'           -c -6
bytes "-c -6, a file"      'in1\nin'           -c -6 in
same  "-c -6, pipe"        "in1 in"            "$(cat in | "$bin" -c -6 | tr '\n' ' ')"
printf 'ab\ncd\n' > six
bytes "the last of -n, -c" 'ab\n'              -c 1 -n 1 six

# Suffixes
yes 0123456 | head -c 2100000 > big
for pair in 1b:512 2k:2048 1K:1024 1kB:1000 1KB:1000 1KiB:1024 k:1024 1m:1048576 1MB:1000000 2MB:2000000 1G:2100000 1Q:2100000; do
  same "-c ${pair%:*}" "${pair#*:}" "$("$bin" -c "${pair%:*}" big | wc -c | tr -d ' ')"
done

# The old form
bytes "-2"                 '1\n2\n'            -2 n
bytes "-3c"                '1\n2'              -3c n
same  "-1b"                512                 "$("$bin" -1b big | wc -c | tr -d ' ')"
same  "-1k"                1024                "$("$bin" -1k big | wc -c | tr -d ' ')"
bytes "-1z"                'x\0'               -1z nul
check "-1qv"               "$(lines '0|==> n <==' '|1')"                    -1qv n
check "-2x"                "$(lines '1|head: invalid trailing option -- x' "$hint")"  -2x n
check "n -2"               "$(lines '1|head: invalid trailing option -- 2' "$hint")"  n -2

# Headers
check "two files"          "$(lines '0|==> n <==' '|1' '|' '|==> open <==' '|a')"  -n 1 n open
check "-q"                 "$(lines '0|1' '|a')"                            -q -n 1 n open
check "--silent"           "$(lines '0|1' '|a')"                            --silent -n 1 n open
check "-v"                 "$(lines '0|==> n <==' '|1')"                    -v -n 1 n
check "-v, stdin"          "$(lines '0|==> standard input <==' '|in1')"     -vn1
check "-n 0, headers"      "$(lines '0|==> n <==' '|' '|==> open <==')"     -n 0 n open
check "a missing file"     "$(lines '1|==> n <==' '|1' '|' '|==> open <==' '|a' "|head: cannot open 'nope' for reading: No such file or directory")"  -n 1 n nope open
check "missing first"      "$(lines '1|==> n <==' '|1' "|head: cannot open 'nope' for reading: No such file or directory")"  -n 1 nope n
check "a folder"           "1|head: error reading 'dir': Is a directory"    dir
check "a folder, -n -1"    "1|head: error reading 'dir': Is a directory"    -n -1 dir
check "a folder, -c -0"    "1|head: error reading 'dir': Is a directory"    -c -0 dir

# Large: numbers of chunks, with the ends in the middle of them
awk 'BEGIN { for (i = 1; i <= 300000; i++) print i }' > many
for n in 1 9 10 11 5000 70000 299999; do
  want="$(awk -v k="$((300000 - n))" 'NR <= k' many | cksum)"
  same "-n -$n, large"      "$want" "$("$bin" -n "-$n" many | cksum)"
  same "-n -$n, large pipe" "$want" "$(cat many | "$bin" -n "-$n" | cksum)"
  same "-n $((300000 - n)), large" "$want" "$("$bin" -n "$((300000 - n))" many | cksum)"
done
for n in 1 65535 65536 65537 1000000; do
  want="$(dd if=big bs=$((2100000 - n)) count=1 2> /dev/null | cksum)"
  same "-c -$n, large"      "$want" "$("$bin" -c "-$n" big | cksum)"
  same "-c -$n, large pipe" "$want" "$(cat big | "$bin" -c "-$n" | cksum)"
  same "-c $((2100000 - n)), large" "$want" "$("$bin" -c "$((2100000 - n))" big | cksum)"
done

# Long lines: the last N lines begin in a chunk long gone by
{ echo short; awk 'BEGIN { for (i = 0; i < 300000; i++) printf "x" }'; echo; } > wide
bytes "-n -1, a wide line" 'short\n'           -n -1 wide
same  "-n -1, wide, pipe"  short               "$(cat wide | "$bin" -n -1)"
same  "-n -0, wide"        "$(cksum < wide)"   "$("$bin" -n -0 wide | cksum)"

# Pipes
same "endless input"       "$(lines y y)"      "$(yes | "$bin" -n 2)"
same "endless input, -c"   "y"                 "$(yes | "$bin" -c 2)"
same "stops at once"       early               "$( (echo early; sleep 3; echo late > late) | (x="$("$bin" -n 1 2>&1)"; [ -e late ] && x=waited; echo "$x"))"
same "reader goes away"    "y"                 "$(yes | "$bin" -n 100000000 | (read -r a; echo "$a"))"
same "-c leaves the rest"  "n2"                "$( ("$bin" -c 5 > /dev/null; read -r x; echo "$x") < in)"
same "leaves the caller's input alone" "$(lines 1 1)" "$(printf 'p\nq\n' | while read -r _; do "$bin" -n 1 n; done)"
status=0; "$bin" n >&- 2> .err || status=$?
same "closed output"       "1head: error writing 'standard output': Bad file descriptor" "$status$(cat .err)"
status=0; "$bin" <&- 2> .err || status=$?
same "closed input"        "1head: error reading 'standard input': Bad file descriptor" "$status$(cat .err)"
if [ -e /dev/full ]; then
  for o in -n1 -n-1 -c-0; do
    status=0; "$bin" $o n > /dev/full 2> .err || status=$?
    same "full device, $o" "1head: error writing 'standard output': No space left on device" "$status$(cat .err)"
  done
fi

# The command line
check "options last"       "0|1"                                          n -n 1
check "--lines=1"          "0|1"                                          --lines=1 n
check "--lines 1"          "0|1"                                          --lines 1 n
check "shortened"          "0|1"                                          --li=1 n
check "--bytes=-25"        "0|1"                                          --bytes=-25 n
check "--verbose"          "$(lines '0|==> n <==' '|1')"                  --verbose -n1 n
check "--"                 "1|head: cannot open '-n' for reading: No such file or directory"  -- -n
check "-n x"               "1|head: invalid number of lines: 'x'"         -n x n
check "-n -x"              "1|head: invalid number of lines: 'x'"         -n -x n
check "-n ''"              "1|head: invalid number of lines: ''"          -n '' n
check "-c 1x"              "1|head: invalid number of bytes: '1x'"        -c 1x n
check "-c 1KiBx"           "1|head: invalid number of bytes: '1KiBx'"     -c 1KiBx n
check "-c 1Ki"             "1|head: invalid number of bytes: '1Ki'"       -c 1Ki n
check "--bytes="           "1|head: invalid number of bytes: ''"          --bytes= n
check "-n alone"           "$(lines "1|head: option requires an argument -- 'n'" "$hint")"  -n
check "--lines alone"      "$(lines "1|head: option '--lines' requires an argument" "$hint")"  --lines
check "bad option"         "$(lines "1|head: invalid option -- 'x'" "$hint")"  -qx n
check "bad long option"    "$(lines "1|head: unrecognized option '--no=1'" "$hint")"  --no=1 n
check "ambiguous, --ve"    "$(lines "1|head: option '--ve' is ambiguous; possibilities: '--verbose' '--version'" "$hint")"  --ve n
check "--quiet=1"          "$(lines "1|head: option '--quiet' doesn't allow an argument" "$hint")"  --quiet=1 n
same  "--help"             "Usage: head [OPTION]... [FILE]..."            "$("$bin" --help | sed -n 1p)"
same  "--version"          "head (silica-examples) 1.0"                   "$("$bin" --version)"

exit "$failed"
