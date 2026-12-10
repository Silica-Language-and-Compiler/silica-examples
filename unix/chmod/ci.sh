#!/usr/bin/env bash
# CI check for unix/chmod. .github/scripts/run-examples.sh runs it from the repository root
# after ci-setup.sh and `silica build unix/chmod`. It changes modes in a scratch folder and checks them, the
# messages and the exit statuses.
set -uo pipefail

bin="$PWD/unix/chmod/.silica-build/chmod/chmod"
work="$(mktemp -d "${TMPDIR:-/tmp}/silica-chmod.XXXXXX")" || exit 1
trap '/bin/chmod -R u+rwx "$work"; rm -rf "$work"' EXIT
mkdir "$work/w"
cd "$work/w" || exit 1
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
  "$bin" "$@" > "$work/out" 2> "$work/err" < /dev/null || status=$?
  same "$label" "$want" "$status$(sed 's/^/|/' "$work/out" "$work/err")"
}
mode() { # the octal mode of a file, or of what a link leads to
  case "$(uname)" in
    Darwin) /usr/bin/stat -L -f '%Mp%03Lp' "$1" ;;
    *) printf '%04d\n' "$(stat -L -c '%a' "$1")" ;;
  esac
}
# file_is / dir_is <mode before> <mode argument> <expected mode> [umask]
n=0
becomes() {
  n=$((n + 1))
  local f="m$n"
  if [ "$1" = file ]; then : > "$f"; else mkdir "$f"; fi
  /bin/chmod "$2" "$f"
  (umask "${5:-022}"; "$bin" -- "$3" "$f" < /dev/null)
  same "$1 $2, $3 (umask ${5:-022})" "$4" "$(mode "$f")"
  rm -rf "$f"
}
file_is() { becomes file "$@"; }
dir_is() { becomes folder "$@"; }
help="Try 'chmod --help' for more information."
fresh() { [ ! -e t ] || /bin/chmod -R u+rwx t; rm -rf t; mkdir -p t/d/e; : > t/a; : > t/d/b; /bin/chmod 644 t/a t/d/b; /bin/chmod 755 t t/d t/d/e; }

# Modes, starting from a file's own
file_is 0644 755 0755;        file_is 0644 0 0000;           file_is 0755 0644 0644
file_is 0644 4755 4755;       file_is 4755 755 0755;         file_is 0644 7 0007
file_is 0644 +x 0755;         file_is 0644 +x 0744 077;      file_is 0644 a+x 0755 077
file_is 0777 -w 0577;         file_is 0777 a-w 0555;         file_is 0644 u+x,g+w,o= 0760
file_is 0640 o=g 0644;        file_is 0640 g=u 0660;         file_is 0704 ug=o 0444
file_is 0644 u=rwx,go=u-w 0755; file_is 0644 a+X 0644;       file_is 0744 a+X 0755
file_is 0644 u+x,a+X 0755;    file_is 0755 a-x+X 0644;       file_is 0755 u+s 4755
file_is 0755 +s 6755;         file_is 6755 a-s 0755;         file_is 0777 = 0000
file_is 0777 =r 0444;         file_is 0777 =rw 0640 027;     file_is 0644 =755 0755
file_is 0600 +11 0611;        file_is 0644 u+ 0644;          file_is 0644 ugo=rx 0555
file_is 0644 u=rw,g+w,o-r 0660; file_is 0644 a=,u+rw 0600
dir_is 0700 +X 0711;          dir_is 0644 a+X 0755;          dir_is 0755 +t 1755
dir_is 1777 o-t 0777;         dir_is 1777 755 0755;          dir_is 0755 2755 2755
dir_is 2755 755 2755;         dir_is 2755 0755 2755;         dir_is 2755 00755 0755
dir_is 2755 g-s 0755;         dir_is 2755 u=rwx,go=rx 2755;  dir_is 2755 =755 0755

# Modes written as options
fresh
/bin/chmod 666 t/a
check "-w, surprised"     "1|chmod: t/a: new permissions are r--rw-rw-, not r--r--r--"  -w t/a
/bin/chmod 666 t/a
check "-- -w, as asked"   "0"                                                -- -w t/a
same  "-- -w, mode"       0466 "$(mode t/a)"
(umask 0; "$bin" -rwx t/a); same "-rwx" 0000 "$(mode t/a)"
check "-x+r"              "0"                                                -x+r t/a
same  "-x+r, mode"        0444 "$(mode t/a)"
(umask 0; "$bin" -r,+w -v t/a > "$work/out"); same "-r,+w" "mode of 't/a' changed from 0444 (r--r--r--) to 0222 (-w--w--w-)" "$(cat "$work/out")"
/bin/chmod 666 t/a
(umask 0; "$bin" -r -x t/a); same "-r -x" 0222 "$(mode t/a)"
check "-640"              "0"                                                -640 t/a
same  "-640, mode"        0022 "$(mode t/a)"

# -v, -c, -f
fresh
check "-v, changed"       "0|mode of 't/a' changed from 0644 (rw-r--r--) to 0600 (rw-------)"  -v 600 t/a
check "-v, retained"      "0|mode of 't/a' retained as 0600 (rw-------)"     -v 600 t/a
check "-c, retained"      "0"                                                -c 600 t/a
check "-c, changed"       "0|mode of 't/a' changed from 0600 (rw-------) to 0755 (rwxr-xr-x)"  -c 755 t/a
check "special letters"   "0|mode of 't/d' changed from 0755 (rwxr-xr-x) to 1600 (rw------T)"  -v 1600 t/d
check "set-ID letters"    "0|mode of 't/a' changed from 0755 (rwxr-xr-x) to 6610 (rwS--s---)"  -v 6610 t/a
check "missing"           "1|chmod: cannot access 'no': No such file or directory"             600 no
check "missing, -v"       "$(lines "1|'no' could not be accessed" "|chmod: cannot access 'no': No such file or directory")" -v 600 no
check "missing, -f"       "1"                                                -f 600 no
check "goes on"           "$(lines "1|mode of 't/a' changed from 6610 (rwS--s---) to 0600 (rw-------)" "|chmod: cannot access 'no': No such file or directory")" -c 600 no t/a
check "below a file"      "1|chmod: cannot access 't/a/x': Not a directory"  600 t/a/x
check "empty name"        "1|chmod: cannot access '': No such file or directory" 600 ""
check "UTF-8 and spaces"  "1|chmod: cannot access 'é 🙂': No such file or directory" 600 'é 🙂'
if [ "$(id -u)" != 0 ]; then
  # A file of root's, with a mode that changes nothing. Not "/", which is read-only on some Macs.
  hosts=/etc/hosts
  hosts_mode="$(mode "$hosts") ($(ls -ld "$hosts" | cut -c2-10))"
  check "not the owner"     "$(lines "1|failed to change mode of '$hosts' from $hosts_mode to $hosts_mode" "|chmod: changing permissions of '$hosts': Operation not permitted")" -v u+ "$hosts"
  check "not the owner, -f" "1"                                              -f u+ "$hosts"
fi

# --reference
fresh
check "--reference"       "0|mode of 't/a' changed from 0644 (rw-r--r--) to 0755 (rwxr-xr-x)"  -v --reference=t/d t/a
check "--reference, next" "0|mode of 't/d' retained as 0755 (rwxr-xr-x)"     -v --ref t/a t/d
check "no reference"      "1|chmod: failed to get attributes of 'no': No such file or directory" --reference=no t/a
check "both"              "$(lines "1|chmod: cannot combine mode and --reference options" "|$help")" --reference=t/d -w t/a

# -R: a folder first, then what is in it
fresh
check "-R"                "$(lines "0|mode of 't' changed from 0755 (rwxr-xr-x) to 0700 (rwx------)" "|mode of 't/a' changed from 0644 (rw-r--r--) to 0600 (rw-------)" "|mode of 't/d' changed from 0755 (rwxr-xr-x) to 0700 (rwx------)" "|mode of 't/d/b' changed from 0644 (rw-r--r--) to 0600 (rw-------)" "|mode of 't/d/e' changed from 0755 (rwxr-xr-x) to 0700 (rwx------)")" -Rv go= t
check "-R, slash"         "$(lines "0|mode of 't/a' changed from 0600 (rw-------) to 0700 (rwx------)" "|mode of 't/d/b' changed from 0600 (rw-------) to 0700 (rwx------)")" -Rc u+x t/
check "-R, a file"        "0"                                                -R 644 t/a
check "no -R"             "0"                                                755 t
same  "no -R, inside"     0700 "$(mode t/d)"
if [ "$(id -u)" != 0 ]; then
  fresh
  check "-R, unreadable"    "$(lines "1|mode of 't/d' changed from 0755 (rwxr-xr-x) to 0000 (---------)" "|'t/d' could not be accessed" "|chmod: cannot read directory 't/d': Permission denied")" -Rv 0 t/d
  /bin/chmod 755 t/d
  check "-R, unsearchable"  "$(lines "1|chmod: cannot access 't/d/b': Permission denied" "|chmod: cannot access 't/d/e': Permission denied")" -R u=rw t/d
  /bin/chmod 755 t/d
  check "-R -f"             "1"                                              -Rf 0 t/d
  /bin/chmod 755 t/d
fi

# Links
fresh
mkdir out; : > out/f; : > out/g; /bin/chmod 644 out/f out/g
ln -s a t/link; ln -s ../out t/dir; ln -s nowhere t/dangling; ln -s .. t/d/up; ln -s t top
check "operand"           "0|mode of 't/link' changed from 0644 (rw-r--r--) to 0600 (rw-------)" -v 600 t/link
same  "operand, mode"     0600 "$(mode t/a)"
check "operand -P"        "0|mode of 't/link' changed from 0600 (rw-------) to 0640 (rw-r-----)" -vP 640 t/link
check "dangling"          "1|chmod: cannot operate on dangling symlink 't/dangling'" 600 t/dangling
check "-f dangling"       "1"                                                -f 600 t/dangling
check "-R"                "$(lines "0|mode of 't/a' changed from 0640 (rw-r-----) to 0600 (rw-------)" "|mode of 't/d/b' changed from 0644 (rw-r--r--) to 0600 (rw-------)")" -Rc go-r,u-x+X t/a t/d/b
check "-R skips links"    "$(lines "0|mode of 't/d' retained as 0755 (rwxr-xr-x)" "|mode of 't/d/b' retained as 0600 (rw-------)" "|mode of 't/d/e' retained as 0755 (rwxr-xr-x)" "|neither symbolic link 't/d/up' nor referent has been changed")" -Rv u+ t/d
check "-R, link operand"  "$(lines "0|mode of 'top/a' changed from 0600 (rw-------) to 0604 (rw----r--)" "|mode of 'top/d/b' changed from 0600 (rw-------) to 0604 (rw----r--)")" -Rc o+r top
check "-R -P"             "0|neither symbolic link 'top' nor referent has been changed" -RvP 600 top
same  "outside the tree"  0644 "$(mode out/f)"
/bin/chmod 755 out
rm t/dangling
changed() { echo "|mode of '$1' changed from $2 to $3"; }
to_dir="0757 (rwxr-xrwx)" from_dir="0755 (rwxr-xr-x)"
check "-R -L"             "0$(lines "$(changed t "$from_dir" "$to_dir")" "$(changed t/a '0604 (rw----r--)' '0606 (rw----rw-)')" "$(changed t/d "$from_dir" "$to_dir")" "$(changed t/d/b '0604 (rw----r--)' '0606 (rw----rw-)')" "$(changed t/d/e "$from_dir" "$to_dir")" "$(changed t/dir "$from_dir" "$to_dir")" "$(changed t/dir/f '0644 (rw-r--r--)' '0646 (rw-r--rw-)')" "$(changed t/dir/g '0644 (rw-r--r--)' '0646 (rw-r--rw-)')")" -RcL o+w t
"$bin" -RL o-w t
check "--dereference"     "0"                                                --dereference -R u+ t/d
check "--dereference -P"  "1|chmod: -R --dereference requires either -H or -L" --dereference -RP 600 t
: > h; ln -s h hl; /bin/chmod 644 h
check "-h"                "0"                                                -h 600 hl
same  "-h, referent"      0644 "$(mode h)"

# --preserve-root. "u+" would change nothing even if this went wrong.
if [ "$(id -u)" != 0 ]; then
  check "--preserve-root"   "$(lines "1|chmod: it is dangerous to operate recursively on '/'" "|chmod: use --no-preserve-root to override this failsafe")" --preserve-root -R u+ /
  check "--preserve-root //" "$(lines "1|chmod: it is dangerous to operate recursively on '//' (same as '/')" "|chmod: use --no-preserve-root to override this failsafe")" --preserve-root -R u+ //
fi
check "--preserve-root, elsewhere" "0"                                       --preserve-root -R u+ t

# The command line
for bad in 8 77777 rwx u=z u+rwx, '' u+7 +r,; do
  check "'$bad'"          "$(lines "1|chmod: invalid mode: '$bad'" "|$help")" "$bad" t/a
done
check "missing operand"   "$(lines "1|chmod: missing operand" "|$help")"
check "only a mode"       "$(lines "1|chmod: missing operand after '755'" "|$help")"           755
check "only -w"           "$(lines "1|chmod: missing operand" "|$help")"                       -w
check "only --reference"  "$(lines "1|chmod: missing operand" "|$help")"                       --reference=t/a
check "bad option"        "$(lines "1|chmod: invalid option -- 'k'" "|$help")"                 -Rk 600 t
check "bad long option"   "$(lines "1|chmod: unrecognized option '--nope=1'" "|$help")"        --nope=1 600 t
check "ambiguous"         "$(lines "1|chmod: option '--re' is ambiguous; possibilities: '--recursive' '--reference'" "|$help")" --re 600 t
check "--reference alone" "$(lines "1|chmod: option '--reference' requires an argument" "|$help")" t --reference
check "--verbose=x"       "$(lines "1|chmod: option '--verbose' doesn't allow an argument" "|$help")" --verbose=x 600 t
check "long, shortened"   "0|mode of 't/a' changed from 0604 (rw----r--) to 0644 (rw-r--r--)" --rec --cha --sil --no-p 644 t/a
check "options last"      "0|mode of 't/a' retained as 0644 (rw-r--r--)"     644 t/a -v
check "-- file"           "1|chmod: cannot access '-x': No such file or directory"             -- 644 -x
same  "--help"            "Usage: chmod [OPTION]... MODE[,MODE]... FILE..."  "$("$bin" --help | head -1)"
same  "--version"         "chmod (silica-examples) 1.0"                      "$("$bin" --version)"

# Standard input belongs to the caller's loop.
: > l1; : > l2
printf 'l1\nexit\nl2\n' | while read -r f; do "$bin" 600 "$f" 2> /dev/null; done
same "leaves standard input alone" "0600 0600" "$(mode l1) $(mode l2)"

exit "$failed"
