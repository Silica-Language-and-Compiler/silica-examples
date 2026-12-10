#!/usr/bin/env bash
# CI check for unix/echo. .github/scripts/run-examples.sh runs it from the repository root after
# `silica build unix/echo`. Output is compared byte for byte, through od.
set -uo pipefail

bin="$PWD/unix/echo/.silica-build/echo/echo"
failed=0
report() { # report <label> <expected> <actual>
  if [ "$2" == "$3" ]; then
    echo "ok    $1"
  else
    echo "FAIL  $1"; echo "--- expected"; printf '%s\n' "$2"; echo "--- got"; printf '%s\n' "$3"
    failed=1
  fi
}
hex() { od -An -v -tx1; }
# check <label> <expected, as a printf format> <args...>
check() {
  local label="$1" want="$2"; shift 2
  # shellcheck disable=SC2059
  report "$label" "$(printf -- "$want" | hex)" "$("$bin" "$@" | hex)"
}
# like_bash <args...>: the same bytes as bash's own echo, for what it and GNU echo agree on
like_bash() {
  local label; label="$(printf "%q " "$@")"
  report "as bash: echo ${label:0:60}" "$(builtin echo "$@" | hex)" "$("$bin" "$@" | hex)"
}

# Text and options
like_bash
like_bash ''
like_bash '' ''
like_bash hello
like_bash hello world
like_bash 'two  spaces' '' x
like_bash 'é🙂'
like_bash $'\xff\xfe'
like_bash 'a\nb'
like_bash -
like_bash --
like_bash -- x
like_bash -n
like_bash -n x y
like_bash -n ''
like_bash -x
like_bash -nx
like_bash -nex y
like_bash x -n
like_bash -n x -e 'a\tb'
like_bash -n -n x
like_bash -e 'a\tb'
like_bash -E 'a\tb'
like_bash -ne 'a\tb'
like_bash -en 'a\tb'
like_bash -eE 'a\tb'
like_bash -Ee 'a\tb'
like_bash -e -E 'a\tb'
like_bash -E -n -e 'a\tb'
like_bash -e -n -nE 'a\tb'
like_bash -help
like_bash "$(seq 1 20000)"
# shellcheck disable=SC2046
like_bash $(seq 1 20000)

# Escapes
check 'backslash'           '\\\n'                    -e '\\'
check 'letters'             '\007\010\033\014\012\015\011\013\n' -e '\a\b\e\f\n\r\t\v'
check '\c'                  'ab'                      -e 'ab\cde' f
check '\c first'            ''                        -e '\c' x
check '\c in a later one'   'a b'                     -e a 'b\c' c
check '\c without -e'       'a\\cb\n'                 'a\cb'
check '\\c is not \c'       '\\c\n'                   -e '\\c'
check '\0NNN'               'A!\n'                    -e '\0101\041'
check '\0NNN stops at 3'    'A1\n'                    -e '\01011'
check '\0NNN short'         '\001\012x\n'             -e '\01\012x'
check '\0NNN then 8'        '\0018\n'                 -e '\018'
check '\0 is NUL'           'a\000b\000\n'            -e 'a\0b\0000'
check '\0777 is 8 bits'     '\377\n'                  -e '\0777'
check '\NNN'                'A\011\n'                 -e '\101\11'
check '\8 is text'          '\\8\n'                   -e '\8'
check '\xHH'                'A\377\n'                 -e '\x41\xFf'
check '\xHH stops at 2'     'A1\n'                    -e '\x411'
check '\xH'                 '\012g\001\n'             -e '\xag\x1'
check '\x without digits'   '\\x \\xg\n'              -e '\x' '\xg'
check '\x00 is NUL'         'a\000b\n'                -e 'a\x00b'
check 'unknown'             '\\q\\u0041\\"\n'         -e '\q\u0041\"'
check 'backslash at the end' 'a\\ b\\\n'              -e 'a\' 'b\'
check 'UTF-8 from bytes'    '\303\251\n'              -e '\xc3\xa9'
check 'UTF-8 and escapes'   '\303\251\t\n'            -e 'é\t'

# Long options, only when alone
check '--version'           'echo (silica-examples) 1.0\n' --version
report '--help'             'Usage: echo [SHORT-OPTION]... [STRING]...' "$("$bin" --help | head -1)"
check '--help and more'     '--help x\n'              --help x
check '-n --help'           '--help'                  -n --help
check '--version twice'     '--version --version\n'   --version --version
check '--hel'               '--hel\n'                 --hel

"$bin" x > /dev/null; report 'exit status' 0 "$?"
exit "$failed"
