#!/usr/bin/env bash
# CI check for unix/cd. .github/scripts/run-examples.sh runs it from the repository root after
# `silica build unix/cd`. Each `like` runs the same commands in bash with its own cd, in bash
# with the Silica one, and (when there is a zsh) in zsh with the Silica one, and wants the same
# folders, output, errors and statuses from all three.
set -uo pipefail

bin="$PWD/unix/cd/.silica-build/cd/cd"
sh="$PWD/unix/cd/cd.sh"
# The physical path: macOS's /tmp is a link.
work="$(cd -P "${TMPDIR:-/tmp}" && mktemp -d "$PWD/silica-cd.XXXXXX")" || exit 1
trap 'chmod -R u+rwx "$work"; rm -rf "$work"' EXIT
failed=0

w="$work/w"
mkdir -p "$w/a/b/c" "$w/x/b" "$w/x/only" "$w/real/in" "$w/two words" "$w/é🙂" "$w/-dash" \
         "$w/shut/in" "$w/home/cdp/hit" "$w/a"$'\n/nl\n' "$w/star*[q]" "$w/px"
ln -s real/in "$w/link"; ln -s nowhere "$w/dangling"; ln -s loop "$w/loop"
: > "$w/file"; : > "$w/x/afile"
chmod 000 "$w/shut"

same() { # same <label> <expected> <actual>
  if [ "$2" == "$3" ]; then
    echo "ok    $1"
  else
    echo "FAIL  $1"; echo "--- expected"; printf '%s\n' "$2"; echo "--- got"; printf '%s\n' "$3"
    failed=1
  fi
}

# at: the status, $PWD, $OLDPWD and where the shell really is, after each command.
at='at() { printf "[%s] PWD=%s OLDPWD=%s HERE=%s\n" "$?" "$PWD" "${OLDPWD-unset}" "$(pwd -P 2>/dev/null)"; }'
setup="cd '$w'; unset CDPATH OLDPWD; HOME='$w/home'"
have_zsh=0
command -v zsh > /dev/null 2>&1 && have_zsh=1
# run <shell> <commands>: errors come last, without the shell's own "bash: line 1: ".
run() {
  local out err="$work/err" status=0
  out="$(cd "$w" && env -u CDPATH "$@" 2> "$err" < /dev/null)" || status=$?
  printf '%s\n(%s)\n' "$out" "$status"
  sed -E 's/^[^ ]*bash: (line [0-9]+: )?//' "$err"
}
bash_silica() { run bash -c "$setup; . '$sh'; $at; $1"; }
zsh_silica() { run zsh -f -c "$setup; . '$sh'; $at; $1"; }
like() { # like <label> <commands>
  local want
  want="$(run bash -c "$setup; $at; $2")"
  same "$1" "$want" "$(bash_silica "$2")"
  [ "$have_zsh" = 0 ] || same "$1 (zsh)" "$want" "$(zsh_silica "$2")"
}
gives() { # gives <label> <expected> <commands>: where the bash here may be too old, or odd
  same "$1" "$2" "$(bash_silica "$3")"
  [ "$have_zsh" = 0 ] || same "$1 (zsh)" "$2" "$(zsh_silica "$3")"
}

# Plain
like "down and up"            'cd a/b; at; cd ..; at; cd ./b/./c//; at; cd ../../..; at; cd .; at'
like "absolute"               "cd '$w/a'; at; cd /; at; cd ..; at; cd /usr/./bin/..; at; cd ///usr//lib/; at"
# zsh makes one slash of two
slashes='cd //; at; cd //usr; at; cd ..; at; cd ///; at'
same "two slashes" "$(run bash -c "$setup; $at; $slashes")" "$(bash_silica "$slashes")"
like "from /"                 'cd /; cd usr; at'
like "home"                   'cd; at; unset HOME; cd; at'
like "home that is empty"     'HOME=; cd; at'
like "empty name"             'cd a; cd ""; at'
like "names"                  'cd "two words"; at; cd ../é🙂; at; cd ..; cd -- -dash; at; cd "../star*[q]"; at'
like "missing"                'cd nope; at; cd nope/..; at; cd a/nope/../b; at; cd /nope/x; at'
like "not a folder"           'cd file; at; cd file/..; at; cd file/../a; at; cd ./file; at'
like "links that lead nowhere" 'cd dangling; at; cd loop; at'
[ "$(id -u)" = 0 ] || like "no permission" 'cd shut/in; at; cd shut; at'

# Newlines: $( ) would lose the last ones
nl=$'a\n/nl\n'
like "newlines"               "cd '$nl'; at; cd ..; at; cd -; at"

# -
like "-"                      'cd a; cd b; cd -; at; cd -; at; cd -- -; at'
like "- without OLDPWD"       'cd -; at'
like "- to nowhere"           'OLDPWD=/nope; cd -; at'
like "- to a relative one"    'OLDPWD=a/b; cd - > /dev/null; at'
like "- not exported"         'export -n OLDPWD 2>/dev/null || typeset +x OLDPWD; OLDPWD=$PWD/a; cd -; at'

# -L, -P, -e
like "link"                   'cd link; at; cd ..; at'
like "-L"                     'cd -L link; at; cd -L ..; at'
like "-P"                     'cd -P link; at; cd ..; at'
like "-P .."                  'cd link; cd -P ..; at'
like "-P ."                   'cd link; cd -P .; at'
like "link/.."                'cd link/..; at; cd -P link/..; at'
like "the last wins"          'cd -LP link; at; cd ../..; cd -P -L link; at'
like "-P, home"               "HOME='$w/link'; cd -P; at"
like "-P missing"             'cd -P nope; at; cd -P file; at; cd -P ""; at'
like "link, back and forth"   'cd link; cd ..; cd - > /dev/null; at; cd -P .; at'
gives "-Pe"   "[0] PWD=$w/real/in OLDPWD=$w HERE=$w/real/in
[0] PWD=$w/real OLDPWD=$w/real/in HERE=$w/real
(0)"                          'cd -Pe link; at; cd -e ..; at'

# CDPATH
like "CDPATH"                 "CDPATH='$w/x'; cd only; at; cd ..; cd b; at"
like "CDPATH, not found"      "CDPATH='$w/x:/nope'; cd a; at; cd nope; at"
like "CDPATH, a file there"   "CDPATH='$w/x'; cd afile; at"
like "CDPATH, not for ./"     "CDPATH='$w/x'; cd ./only; at; cd ../only; at; cd .; at; cd ..; at"
like "CDPATH, empty part"     "cd a; CDPATH=':$w/x'; cd b; at"
like "CDPATH, last part"      "cd a; CDPATH='/nope:'; cd b; at"
like "CDPATH, relative"       'CDPATH=x; cd only; at'
like "CDPATH, ."              'CDPATH=.; cd a; at'
like "CDPATH, ~"              'CDPATH="~/cdp"; cd hit; at'
like "CDPATH, in order"       "CDPATH='/nope:$w/a:$w/x'; cd b; at"
like "CDPATH, empty"          'CDPATH=; cd a; at'
gives "CDPATH, -P"  "$w/real/in
[0] PWD=$w/real/in OLDPWD=$w/a HERE=$w/real/in
(0)"                          "cd a; CDPATH='$w'; cd -P link; at"

# The command line
usage="cd: usage: cd [-L|[-P [-e]]] [dir]"
gives "bad option"  "222
(0)
cd: -x: invalid option
$usage
cd: -x: invalid option
$usage
cd: --: invalid option
$usage"     'cd -x a; printf $?; cd -Lx; printf $?; cd --foo; printf $?'
like "--"                     'cd -- a; at; cd --; at'
gives "too many"    "[1] PWD=$w OLDPWD=unset HERE=$w
(0)
cd: too many arguments"       'cd a b; at'
gives "--shell is not for people" "[2] PWD=$w OLDPWD=unset HERE=$w
(0)
cd: --: invalid option
$usage"                       'cd --shell a; at'

# In a shell
like "in a subshell"          '(cd a; at); at'
like "set -e"                 'set -e; cd a; at; if cd nope; then :; else at; fi; cd nope; echo no'
like "set -u"                 'set -u; cd a; at; cd -; at'
like "wrong PWD"              'PWD=/nope; cd a; echo "$PWD"'
like "standard input"         "printf 'a\nexit\nb\n' | while read -r d; do cd \"\$d\"; at; done"
like "no standard output"     'cd a >&-; at'
like "&&"                     'cd nope || cd a && at'
same "set -P" "$w/real/in" "$(run bash -c "set -P; . '$sh'; cd link; echo \"\$PWD\"" | head -1)"
like "a folder that was removed" "mkdir '$w/gone'; cd '$w/gone'; rmdir '$w/gone'; cd ..; at"
like "a parent that was removed" "mkdir -p '$w/g/h'; cd '$w/g/h'; rm -r '$w/g'; cd ../..; at"

# The program by itself, and cd.sh without it
same "program"       "$w/a"   "$(cd "$w" && "$bin" a)"
same "program, link" "$w/link" "$(cd "$w" && "$bin" link)"
same "program, env"  "$w/x/b" "$(cd "$w" && CDPATH="$w/x" "$bin" b)"
same "cd.sh without the program" "1 builtin" \
  "$(SILICA_CD=/nope bash -c ". '$sh' 2>/dev/null; echo \$? \$(type -t cd)")"
same "cd.sh by a relative path" "function" \
  "$(cd "$(dirname "$sh")/.." && bash -c ". cd/cd.sh; cd /; cd usr && type -t cd")"
[ "$have_zsh" = 0 ] || same "cd.sh by a relative path (zsh)" "/usr" \
  "$(cd "$(dirname "$sh")/.." && zsh -f -c ". cd/cd.sh; cd /; cd usr && echo \$PWD")"

exit "$failed"
