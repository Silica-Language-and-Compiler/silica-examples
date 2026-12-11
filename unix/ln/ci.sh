#!/usr/bin/env bash
# CI check for unix/ln. .github/scripts/run-examples.sh runs it from the repository root after
# `silica build unix/ln`. It makes links in a scratch folder and checks where they lead, the
# messages and the exit statuses.
set -uo pipefail

bin="${LN:-$PWD/unix/ln/.silica-build/ln/ln}"
base="$(mktemp -d "${TMPDIR:-/tmp}/silica-ln.XXXXXX")" || exit 1
trap 'cd /; chmod -R u+rwx "$base"; rm -rf "$base"' EXIT
mkdir "$base/work"
cd "$base/work" || exit 1
umask 022
unset VERSION_CONTROL SIMPLE_BACKUP_SUFFIX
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
input=""
# check <label> <expected status and output> <args...>: the output is stdout, then stderr, with
# a '|' before each line.
check() {
  local label="$1" want="$2" status=0; shift 2
  printf '%s' "$input" | "$bin" "$@" > "$base/out" 2> "$base/err" || status=$?
  same "$label" "$want" "$status$(sed 's/^/|/' "$base/out" "$base/err")"
}
fresh() { chmod -R u+rwx "$base/work"; find "$base/work" -mindepth 1 -delete; }
file() { local f; for f in "$@"; do printf '%s' "$f" > "$f"; done; } # files that hold their own names
# tree: everything in here, with what it holds or says
tree() { find . -mindepth 1 | LC_ALL=C sort | while read -r f; do
  if [ -L "$f" ]; then echo "$f -> $(readlink "$f")"; elif [ -d "$f" ]; then echo "$f/"; else echo "$f=$(cat "$f")"; fi; done; }
# one <a> <b>: whether two names are one file (links not followed)
one() { local a b; a="$(ls -di "$1" | awk '{print $1}')"; b="$(ls -di "$2" | awk '{print $1}')"; [ "$a" = "$b" ] && echo yes || echo no; }
help="|Try 'ln --help' for more information."
hard() { echo "|'$1' => '$2'"; }
soft() { echo "|'$1' -> '$2'"; }

# ---- the four forms
file a;               check "hard link" 0 a b;                       same "one file" yes "$(one a b)"
                      check "symbolic link" 0 -s a s;                same "what it says" a "$(readlink s)"
                      check "to nothing" 0 -s no/where t;            same "what it says" no/where "$(readlink t)"
mkdir d;              check "into a folder" "$(lines "0$(hard d/a a)" "$(hard d/b b)")" -v a b d
                      check "folder/" "0$(soft d/x x)" -sv x d/
                      check "-t" "$(lines "0$(soft d/p p)" "$(soft d/q q)")" -sv p -t d q
                      check "-td" "0$(soft d/r r)" -svtd r
                      check "--target-directory=" "0$(soft d/u u)" -sv --target-directory=d u
                      check "one operand" "0$(soft ./z /y/z)" -sv /y/z
                      check "one operand, slashes" "0$(soft ./w /y/w//)" -sv /y/w//
                      check "one operand, hard" "0$(hard ./r d/r)" -v d/r
                      check "odd names" "0$(soft 'é 🙂' 'a b')" -sv 'a b' 'é 🙂'
                      check "--" "0$(soft -x -s)" -sv -- -s -x
                      check "folder, symbolic" "0$(soft dd d)" -sv d dd
                      check "link to a folder is a folder" "0$(soft dd/k k)" -sv k dd
                      check "--sym --verb" "0$(soft m k)" --sym --verb k m

# ---- what does not work
fresh; file a b; mkdir d
check "exists" "1|ln: failed to create hard link 'b': File exists" a b
check "exists, symbolic" "1|ln: failed to create symbolic link 'b': File exists" -s a b
check "itself" "1|ln: failed to create hard link 'a': File exists" a a
check "missing" "1|ln: failed to access 'no': No such file or directory" no c
check "missing, -f" "1|ln: failed to access 'no': No such file or directory" -f no b
check "missing, into a folder" "$(lines "1$(hard d/b b)" "|ln: failed to access 'no': No such file or directory")" -v no b d
check "hard link to a folder" "1|ln: d: hard link not allowed for directory" d c
check "no folder for it" "1|ln: failed to create symbolic link 'no/c': No such file or directory" -s a no/c
check "no folder for it, hard" "1|ln: failed to create hard link 'no/c' => 'a': No such file or directory" a no/c
check "below a file" "1|ln: failed to create symbolic link 'a/c': Not a directory" -s x a/c
check "below a file, -f" "1|ln: failed to access 'a/c': Not a directory" -sf x a/c
check "target not a folder" "1|ln: target 'b': Not a directory" a a b
check "target missing" "1|ln: target 'no': No such file or directory" a b no
check "-t missing" "1|ln: failed to access 'no': No such file or directory" -t no a
check "-t a file" "1|ln: target 'b' is not a directory" -t b a
check "-T a folder" "1|ln: failed to create symbolic link 'd': File exists" -sT a d
check "-T a folder, -f" "1|ln: d: cannot overwrite directory" -sfT a d
check "-T, one" "$(lines "1|ln: missing destination file operand after 'a'" "$help")" -T a
check "-T, three" "$(lines "1|ln: extra operand 'd'" "$help")" -T a b d
check "-T -t" "1|ln: cannot combine --target-directory and --no-target-directory" -T -t d a
check "-t twice" "1|ln: multiple target directories specified" -t d -t d a
check "-r without -s" "1|ln: cannot do --relative without --symbolic" -r a c
check "no operand" "$(lines "1|ln: missing file operand" "$help")"
check "bad letter" "$(lines "1|ln: invalid option -- 'q'" "$help")" -sq a
check "bad option" "$(lines "1|ln: unrecognized option '--nope'" "$help")" --nope
check "ambiguous" "$(lines "1|ln: option '--no' is ambiguous; possibilities: '--no-dereference' '--no-target-directory'" "$help")" --no a
check "no argument" "$(lines "1|ln: option requires an argument -- 't'" "$help")" a -t
check "no argument, long" "$(lines "1|ln: option '--suffix' requires an argument" "$help")" a --suffix
check "argument not allowed" "$(lines "1|ln: option '--force' doesn't allow an argument" "$help")" --force=x a
same "nothing changed" "$(lines ./a=a ./b=b ./d/ ./d/b=b)" "$(tree)"
same "no links made" "no" "$(one a b)"
if [ "$(id -u)" != 0 ]; then
  chmod 500 d
  check "read-only folder" "1|ln: failed to create symbolic link 'd/x': Permission denied" -s a d/x
  check "read-only folder, -f" "1|ln: failed to create symbolic link 'd/b': Permission denied" -sf a d/b
  check "read-only folder, -b" "1|ln: cannot backup 'd/b': Permission denied" -sb a d/b
  chmod 700 d; same "still there" b "$(cat d/b)"
fi

# ---- replacing: -f, -i
fresh; file a b c d;  check "-f" "0$(hard b a)" -fv a b;             same "-f, linked" yes "$(one a b)"
                      check "-f, linked already" "0$(hard b a)" -fv a b
                      check "-sf" "0$(soft c a)" -sfv a c
                      check "-sf over a link" "0$(soft c x)" -sfv x c
input=y;              check "-i, yes" "$(lines "0$(soft d a)" "|ln: replace 'd'? ")" -siv a d
same "replaced, nothing left over" "$(lines ./a=a ./b=a "./c -> x" "./d -> a")" "$(tree)"
input=n;              check "-i, no" "0|ln: replace 'b'? " -si x b
input="";             check "-i, end of input" "0|ln: replace 'b'? " -si x b
                      check "-fi" "0|ln: replace 'b'? " -sfi x b
                      check "-i, nothing there" "0$(soft new x)" -siv x new
same "not replaced" a "$(cat b)"
                      check "-if" "0$(soft b x)" -sifv x b

# ---- never over itself
fresh; file a; mkdir d; ln a twin; ln -s a link; ln -s d dlink; file d/x; ln d/x d/y; ln -s d/x dx
check "itself, -f" "1|ln: 'a' and 'a' are the same file" -f a a
check "itself, -sf" "1|ln: 'a' and './a' are the same file" -sf a ./a
check "itself, -b" "1|ln: 'a' and 'a' are the same file" -b a a
check "itself through a link to its folder" "1|ln: 'd/x' and 'dlink/x' are the same file" -f d/x dlink/x
check "itself, one name" "1|ln: 'd/x' and 'dlink/x' are the same file" -sf d/x dlink/x
check "its link over a file" "1|ln: 'link' and 'a' are the same file" -f link a
check "its link over a file, -s" "1|ln: 'link' and 'a' are the same file" -sf link a
check "itself in a folder" "1|ln: 'a' and './a' are the same file" -f a .
check "itself, -rs" "1|ln: 'd/x' and 'dlink/x' are the same file" -rsf d/x dlink/x
same "all still there" "$(lines ./a=a ./d/ ./d/x=d/x ./d/y=d/x './dlink -> d' './dx -> d/x' './link -> a' ./twin=a)" "$(tree)"
check "a twin may go" "0$(soft twin a)" -sfv a twin
fresh; mkdir x y d; printf 1 > x/f; printf 2 > y/f
check "just created" "$(lines "1$(hard d/f x/f)" "|ln: will not overwrite just-created 'd/f' with 'y/f'")" -fv x/f y/f d
same "the first stays" 1 "$(cat d/f)"
fresh; file readme
if [ -e README ]; then
  check "other case" "1|ln: 'readme' and 'README' are the same file" -sf readme README
  ln readme twin
  check "other case, twin" "1|ln: 'readme' and 'README' are the same file" -sf readme README
  same "other case, kept" readme "$(cat readme)"
fi

# ---- -n, -L, -P, -d
fresh; file a; mkdir d e; ln -s d to
check "-n" "1|ln: failed to create symbolic link 'to': File exists" -sn e to
check "-nf" "0$(soft to e)" -snfv e to
check "-n, folder" "0$(soft d/q q)" -snv q d
check "-n, three" "1|ln: target 'to': Not a directory" -sn a b to
check "without -n" "0$(soft to/q q)" -sv q to
fresh; file a; ln -s a l; ln -s none broken
check "-P" 0 -P l p;            same "-P, the link" yes "$(one l p)"
check "by default" 0 l p2;      same "by default, the link" yes "$(one l p2)"
check "-L" 0 -L l f;            same "-L, the file" yes "$(one a f)"
check "-L -P" 0 -L -P l p3;     same "-L -P, the link" yes "$(one l p3)"
check "-L, broken" "1|ln: failed to access 'broken': No such file or directory" -L broken x
check "-P, broken" 0 -P broken y; same "-P, broken" none "$(readlink y)"
rm f
check "-L, itself" "1|ln: 'l' and 'a' are the same file" -Lf l a
mkdir d;                        check "-d is still refused" "1|ln: failed to create hard link 'd2' => 'd': Operation not permitted" -d d d2

# ---- -r
fresh; mkdir -p a/b c; file a/f; ln -s a/b deep; ln -s a/f fl; ln -s loop loop; ln -s c/none dangling
check "-r, down" "0$(soft x a/f)" -srv a/f x
check "-r, up" "0$(soft a/b/x ../f)" -srv a/f a/b/x
check "-r, across" "0$(soft c/x ../a/f)" -srv a/f c/x
check "-r, into a folder" "0$(soft c/f ../a/f)" -srv a/f c
check "-r, absolute" "0$(soft c/abs ../a/f)" -srv "$PWD/a/f" c/abs
check "-r, through a link" "0$(soft deep/y ../../c)" -srv c deep/y
check "-r, a link is followed" "0$(soft c/z ../a/f)" -srv fl c/z
check "-r, nothing there" "0$(soft c/no ../no/x)" -srv no/where/../x/ c/no
check "-r, a broken link" "0$(soft dg c/none)" -srv dangling dg
check "-r, dots" "0$(soft c/dots ../a)" -srv ./c/..//a/. c/dots
check "-r, its own folder" "0$(soft c/me .)" -srv c c/me
check "-r, the folder above" "0$(soft c/above ..)" -srv . c/above
check "-r, a loop" "0$(soft c/loop loop)" -srv loop c/loop
check "-r, -f" "0$(soft x c)" -srfvT c x
same "they lead there" "a/f a/f" "$(cat a/b/x) $(cat c/x)"

# ---- backups
fresh; file a b
check "-b" "0$(echo "|'b~' ~ 'b' => 'a'")" -bv a b
check "-b, linked already" "0|'b~' ~ 'b' => 'a'" -bv a b
same "-b" "$(lines ./a=a ./b=a ./b~=a)" "$(tree)"
fresh; file a b; mkdir d; file d/a
check "numbered" "0|'b.~1~' ~ 'b' -> 'a'" -sv --backup=numbered a b
check "numbered again" "0|'b.~2~' ~ 'b' -> 'x'" -sv --backup=t x b
check "existing" "0|'b.~3~' ~ 'b' -> 'y'" -sbv y b
check "simple" "0|'b~' ~ 'b' -> 'z'" -sv --backup=simple z b
check "-S" "0|'d/a.old' ~ 'd/a' -> 'a'" -sv -S .old a d
check "--backup=none" "1|ln: failed to create symbolic link 'b': File exists" -s --backup=none a b
check "bad control" "$(lines "1|ln: invalid argument 'x' for 'backup type'" "|Valid arguments are:" "|  - 'none', 'off'" "|  - 'simple', 'never'" "|  - 'existing', 'nil'" "|  - 'numbered', 't'" "$help")" --backup=x a b
same "backups" "$(lines ./a=a './b -> z' './b.~1~=b' './b.~2~ -> a' './b.~3~ -> x' './b~ -> y' ./d/ './d/a -> a' ./d/a.old=d/a)" "$(tree)"
fresh; file a b; export VERSION_CONTROL=numbered SIMPLE_BACKUP_SUFFIX=.bak
check "VERSION_CONTROL" "0|'b.~1~' ~ 'b' => 'a'" -bv a b
VERSION_CONTROL=simple
check "SIMPLE_BACKUP_SUFFIX" "0|'b.bak' ~ 'b' => 'a'" -bv a b
unset VERSION_CONTROL SIMPLE_BACKUP_SUFFIX
fresh; file b b~
check "the backup is the source" "1|ln: backing up 'b' might destroy source;  'b~' not linked" -b b~ b
check "the backup is the source, -s" "1|ln: backing up 'b' might destroy source;  'b~' not linked" -sb b~ b
same "both kept" "$(lines ./b=b ./b~=b~)" "$(tree)"
fresh; file a; check "to itself, with a backup" "0|'a~' ~ 'a' -> 'a'" -sbv a a; same "the file is the backup" a "$(cat a~)"
long="$(printf '%05000d' 0)"
fresh; file a; check "a backup goes back" "1|ln: failed to create symbolic link 'a' -> '$long': File name too long" -sb "$long" a
same "it is back" ./a=a "$(tree)"

# ---- help, version, and the caller's standard input
check "--version" "0|ln (silica-examples) 1.0" --version
same "--help" "Usage: ln [OPTION]... [-T] TARGET LINK_NAME" "$("$bin" --help | head -1)"
fresh
printf '1\n2\nexit\n3\n' | while read -r f; do "$bin" -s x "$f"; done
same "in a while read loop" "$(lines './1 -> x' './2 -> x' './3 -> x' './exit -> x')" "$(tree)"

exit "$failed"
