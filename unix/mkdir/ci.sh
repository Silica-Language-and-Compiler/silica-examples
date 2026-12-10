#!/usr/bin/env bash
# CI check for unix/mkdir. .github/scripts/run-examples.sh runs it from the repository root
# after ci-setup.sh and `silica build unix/mkdir`. It makes folders in a scratch folder and checks the modes,
# the messages and the exit statuses.
set -uo pipefail

bin="$PWD/unix/mkdir/.silica-build/mkdir/mkdir"
work="$(mktemp -d "${TMPDIR:-/tmp}/silica-mkdir.XXXXXX")"
trap 'chmod -R u+rwx "$work"; rm -rf "$work"' EXIT
cd "$work" || exit 1
umask 022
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
# check <label> <expected status and output> <args...>: the output is stdout, then stderr.
check() {
  local label="$1" want="$2" status=0; shift 2
  "$bin" "$@" > "$work/.out" 2> "$work/.err" < /dev/null || status=$?
  same "$label" "$want" "$status$(sed 's/^/|/' "$work/.out" "$work/.err")"
}
mode() { # the octal mode of a folder
  case "$(uname)" in
    Darwin) /usr/bin/stat -f '%Mp%03Lp' "$1" ;;
    *) printf '%04d\n' "$(stat -c '%a' "$1")" ;;
  esac
}
# mode_is <-m argument> <expected mode> [umask]
n=0
mode_is() {
  n=$((n + 1))
  (umask "${3:-022}"; "$bin" -m "$1" "m$n" < /dev/null)
  same "-m $1 (umask ${3:-022})" "$2" "$(mode "m$n")"
}
help="Try 'mkdir --help' for more information."
made="|mkdir: created directory"

# Plain folders
check "one"                    "0"                                    a
same  "mode of one"            0755                                   "$(mode a)"
check "several"                "0"                                    b c
check "already there"          "1|mkdir: cannot create directory 'a': File exists"  a
check "no parent"              "1|mkdir: cannot create directory 'x/y': No such file or directory" x/y
check "empty name"             "1|mkdir: cannot create directory '': No such file or directory" ""
check "goes on after an error" "$(lines "1$made 'd'" "|mkdir: cannot create directory 'a': File exists")" -v a d
check "trailing slash"         "0$made 'e/'"                          -v e/
check "spaces"                 "0$made 'two words'"                   -v 'two words'
check "UTF-8"                  "0$made 'é🙂'"                         -v 'é🙂'
(umask 077; "$bin" private); same "umask" 0700 "$(mode private)"

# -p
check "-p"                     "0"                                    -p p/q/r
check "-p again"               "0"                                    -pv p/q/r
check "-pv"                    "$(lines "0$made 'p/s'" "$made 'p/s/t'")"   -pv p/s/t
check "-p odd slashes"         "$(lines "0$made './o'" "$made './o/../o//o/'")" -pv ./o/../o//o/
check "-p absolute"            "0$made '$work/abs'"                   -pv "$work/abs"
check "-p /"                   "0"                                    -p /
check "-p empty name"          "1|mkdir: cannot create directory '': No such file or directory" -p ""
: > file
ln -s a link; ln -s nowhere dangling
check "-p file"                "1|mkdir: cannot create directory 'file': File exists"     -p file
check "-p below a file"        "1|mkdir: cannot create directory 'file': Not a directory" -p file/x/y
check "-p goes on"             "$(lines "1$made 'k'" "|mkdir: cannot create directory 'file': Not a directory")" -pv file/x/y k
check "-p link"                "0$made 'link/in'"                     -pv link/in
check "link in the way"        "1|mkdir: cannot create directory 'dangling': File exists" dangling
(umask 0777; "$bin" -p u1/u2); same "-p with umask 777, parent" 0300 "$(mode u1)"
chmod 700 u1; same "-p with umask 777, folder" 0000 "$(mode u1/u2)"
if [ "$(id -u)" != 0 ]; then
  mkdir ro; chmod 555 ro
  check "no permission"        "1|mkdir: cannot create directory 'ro/x': Permission denied" ro/x
  check "-p no permission"     "1|mkdir: cannot create directory 'ro/x': Permission denied" -p ro/x/y
fi

# -m
mode_is 700 0700;        mode_is 0 0000;           mode_is 0777 0777 077
mode_is 1777 1777;       mode_is 2755 2755
mode_is a=rwx 0777 077;  mode_is u=rwx,go= 0700;   mode_is =rx 0555
mode_is go-w 0755 0;     mode_is -w 0577;          mode_is +t 1777
mode_is +rwx 0777 077;   mode_is = 0000;           mode_is u=rw,g=u,o-rwx 0660
mode_is a=,u+rwx-w 0500; mode_is a-x,o+X 0667;     mode_is g+s,g-w 2757
mode_is =750 0750;       mode_is u-w,g=o,o=u 0575; mode_is =rwx 0750 027
check "-m with -p"             "0"                                    -p -m 700 mp/mq
same  "-m with -p, parent"     0755 "$(mode mp)"
same  "-m with -p, folder"     0700 "$(mode mp/mq)"
check "-p -m existing"         "0"                                    -p -m 711 mp/mq
same  "-p -m existing, mode"   0700 "$(mode mp/mq)"
for bad in 8 77777 rwx u=z u+rwx, '' u+7 +r,; do
  check "-m '$bad'"            "1|mkdir: invalid mode '$bad'"         -m "$bad" bad
done
same "nothing made" no "$([ -e bad ] && echo yes || echo no)"

# The command line
check "grouped"                "$(lines "0$made 'g'" "$made 'g/h'")"  -pvm700 g/h
check "long"                   "$(lines "0$made 'l'" "$made 'l/m'")"  --parents --verbose --mode=700 l/m
check "shortened"              "$(lines "0$made 'l/n'")"              --par --verb --mo 700 l/n
check "options last"           "0$made 'last'"                        last -v
check "--"                     "0$made '-x'"                          -v -- -x
check "-"                      "0$made '-'"                           -v -
check "-Z"                     "0"                                    -Z --context z
check "--context="             "0|mkdir: warning: ignoring --context; it requires an SELinux/SMACK-enabled kernel" --context=c z2
check "missing operand"        "$(lines "1|mkdir: missing operand" "|$help")"
check "missing operand, -p"    "$(lines "1|mkdir: missing operand" "|$help")"                         -p
check "bad option"             "$(lines "1|mkdir: invalid option -- 'x'" "|$help")"                   -px no
check "bad long option"        "$(lines "1|mkdir: unrecognized option '--no=1'" "|$help")"            --no=1 no
check "ambiguous"              "$(lines "1|mkdir: option '--ver' is ambiguous; possibilities: '--verbose' '--version'" "|$help")" --ver no
check "-m alone"               "$(lines "1|mkdir: option requires an argument -- 'm'" "|$help")"      no -m
check "--mode alone"           "$(lines "1|mkdir: option '--mode' requires an argument" "|$help")"    no --mode
check "--parents=x"            "$(lines "1|mkdir: option '--parents' doesn't allow an argument" "|$help")" --parents=x no
same  "--help"                 "Usage: mkdir [OPTION]... DIRECTORY..."  "$("$bin" --help | head -1)"
same  "--version"              "mkdir (silica-examples) 1.0"            "$("$bin" --version)"
same  "nothing made"           no "$([ -e no ] && echo yes || echo no)"

# Standard input belongs to the caller's loop.
mkdir loop
printf 'loop/1\nexit\nloop/3\n' | while read -r d; do "$bin" "$d"; done
same "leaves standard input alone" "loop/1 loop/3 exit" "$(echo loop/* $([ -d exit ] && echo exit))"

exit "$failed"
