#!/usr/bin/env bash
# CI check for unix/mv. .github/scripts/run-examples.sh runs it from the repository root after
# `silica build unix/mv`. It moves files about in a scratch folder and checks where they end
# up, the messages and the exit statuses. Moves between file systems are tested with /dev/shm
# on Linux, and with a small disk image on macOS.
set -uo pipefail

bin="${MV:-$PWD/unix/mv/.silica-build/mv/mv}"
base="$(mktemp -d "${TMPDIR:-/tmp}/silica-mv.XXXXXX")" || exit 1
other="" image=""
cleanup() {
  cd /
  chmod -R u+rwx "$base/work" 2>/dev/null
  if [ -n "$image" ]; then
    hdiutil detach -quiet "$image" || hdiutil detach -quiet -force "$image" || { echo "could not detach $image" >&2; return; }
    other=""
  fi
  [ -z "$other" ] || { chmod -R u+rwx "$other"; rm -rf "$other"; }
  rm -rf "$base"
}
trap cleanup EXIT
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
xdev="Invalid cross-device link"; [ "$(uname)" != Darwin ] || xdev="Cross-device link"
input=""
# check <label> <expected status and output> <args...>: the output is stdout, then stderr.
check() {
  local label="$1" want="$2" status=0; shift 2
  printf '%s' "$input" | "$bin" "$@" > "$base/out" 2> "$base/err" || status=$?
  same "$label" "$want" "$status$(sed 's/^/|/' "$base/out" "$base/err")"
}
fresh() { chmod -R u+rwx "$base/work"; find "$base/work" -mindepth 1 -delete; }
file() { local f; for f in "$@"; do printf '%s' "$f" > "$f"; done; } # files that hold their own names
# tree: every file below here, with what it holds
tree() { find "${1:-.}" -mindepth 1 | LC_ALL=C sort | while read -r f; do
  if [ -L "$f" ]; then echo "$f -> $(readlink "$f")"; elif [ -d "$f" ]; then echo "$f/"; else echo "$f=$(cat "$f")"; fi; done; }
help="Try 'mv --help' for more information."
re() { echo "|renamed '$1' -> '$2'"; }

# ---- plain moves
file a;                 check "rename" "0" a b;                      same "renamed" "./b=a" "$(tree)"
file c;                 check "overwrite" "0$(re c b)" -v c b;       same "overwritten" "./b=c" "$(tree)"
mkdir d; file x y
check "into a folder" "$(lines "0$(re x d/x)" "$(re y d/y)")" -v x y d
same  "moved into it" "$(lines ./b=c ./d/ ./d/x=x ./d/y=y)" "$(tree)"
file z;                 check "folder/" "0$(re z d/z)" -v z d/
                        check "rename a folder" "0$(re d e)" -v d e
mkdir f;                check "folder into folder" "0$(re e/ f/e)" -v e/ f
                        check "folder to new/" "0$(re f g/)" -v f g/
file 'a b' 'é🙂';       check "odd names" "$(lines "0$(re 'a b' 'g/a b')" "$(re 'é🙂' 'g/é🙂')")" -v 'a b' 'é🙂' g
fresh; file -- -x;      check "--" "0$(re -x y)" -v -- -x y
check "missing" "1|mv: cannot stat 'nope': No such file or directory" nope q
file p q; mkdir d
check "goes on after an error" "$(lines "1$(re q d/q)" "|mv: cannot stat 'nope': No such file or directory")" -v nope q d
check "no such target" "1|mv: cannot move 'p' to 'no/p': No such file or directory" p no/p
check "file to new/" "1|mv: cannot move 'p' to 'no/': Not a directory" p no/
check "below a file" "1|mv: cannot stat 'p/x': Not a directory" d/q p/x
check "last not a folder" "1|mv: target 'p': Not a directory" d p p
check "last missing" "1|mv: target 'no': No such file or directory" d p no
check "folder over file" "1|mv: cannot overwrite non-directory 'p' with directory 'd'" d p
mkdir -p t/p; file t/p/k
check "file over folder" "1|mv: cannot overwrite directory 't/p' with non-directory" p t
mkdir -p u/p; rm p; mkdir p
check "over an empty folder" "0$(re p u/p)" -v p u
mkdir p
check "over a full folder" "1|mv: cannot overwrite 't/p': Directory not empty" p t
check "into itself" "1|mv: cannot move 't' to a subdirectory of itself, 't/t'" t t
check "into below itself" "1|mv: cannot move 't' to a subdirectory of itself, 't/p/t'" t t/p
ln -s nowhere l;        check "a broken link" "0$(re l m)" -v l m;   same "still a link" nowhere "$(readlink m)"

# ---- the same file
fresh; file a o; mkdir d
check "onto itself" "1|mv: 'a' and 'a' are the same file" a a
check "onto itself, spelled otherwise" "1|mv: 'a' and './d/../a' are the same file" a ./d/../a
check "onto itself with -b" "1|mv: 'a' and './a' are the same file" -b a ./a
check "folder onto itself" "1|mv: 'd' and 'd' are the same file" -T d d
ln a twin; check "hard link" "0|removed 'twin'" -v twin a;           same "one is left" "./a=a ./d/ ./o=o" "$(echo $(tree))"
ln -s a l; check "link onto its file" "1|mv: 'l' and 'a' are the same file" l a
           check "file onto its link" "0$(re a l)" -v a l;           same "no link any more" a "$(cat l)"
ln l k;    check "hard link with -b" "0|renamed 'l' -> 'k' (backup: 'k~')" -bv l k
file readme
if [ -e README ]; then
  check "change of case" "0$(re readme README)" -v readme README
  same  "changed case" README "$(find . -iname readme | sed 's,./,,')"
fi
fresh; mkdir x y d; printf 1 > x/f; printf 2 > y/f
check "just created" "1|mv: will not overwrite just-created 'd/f' with 'y/f'" x/f y/f d
same  "both are safe" "12" "$(cat d/f y/f)"
check "just created, numbered" "0" --backup=t y/f d; same "numbered" 12 "$(cat d/f.~1~ d/f)"

# ---- -i, -f, -n, -u
fresh; file a b
input=$'n\n';    check "-i, no" "0|mv: overwrite 'b'? " -i a b;      same "not overwritten" "ab" "$(cat a b)"
input="";        check "-i, no answer" "0|mv: overwrite 'b'? " -i a b
input=$'yes\n';  check "-i, yes" "0|mv: overwrite 'b'? " -i a b;     same "overwritten" "./b=a" "$(tree)"
file a c d x y; mkdir dir; file dir/x dir/y
input=$'n\ny\n'; check "-i twice" "0|mv: overwrite 'dir/x'? mv: overwrite 'dir/y'? " -i x y dir
same "one of the two" "dir/xy" "$(cat dir/x dir/y)"
input=""
check "-n" "0" -vn a b;           same "-n keeps both" "aa" "$(cat a b)"
check "-n, new" "0$(re a n)" -vn a n
check "-f after -n -i" "0$(re n b)" -vnif n b
file a; check "-n after -f" "0" -vfn a b
file old; touch -t 202001010000 old; file new
check "-u, older" "0" -vu old new; same "-u keeps both" "oldnew" "$(cat old new)"
check "-u, newer" "0$(re new old)" -vu new old
file e1 e2; touch -t 202001010000 e1 e2
check "-u, same age" "0" -vu e1 e2
check "-u, new" "0$(re e1 e3)" -vu e1 e3
check "--update=none" "0" -v --update=none e2 e3
check "--update=none-fail" "1|mv: not replacing 'e3'" -v --update=none-fail e2 e3
check "--update=older" "0" -v --update=older e2 e3
check "--update=all" "0$(re e2 e3)" -uv --update=all e2 e3
file ro w; chmod 400 ro
if [ "$(id -u)" != 0 ]; then
  check "-i, write-protected" "0|mv: replace 'ro', overriding mode 0400 (r--------)? " -i w ro
fi
check "write-protected, no terminal" "0" w ro

# ---- -t, -T
fresh; file a b c; mkdir d
check "-t" "$(lines "0$(re a d/a)" "$(re b d/b)")" -vt d a b
check "-td" "0$(re c d/c)" -v -td c
check "--target-directory=" "0$(re d/c ./c)" -v --target-directory=. d/c
check "-t missing" "1|mv: target directory 'no': No such file or directory" -t no c
check "-t file" "1|mv: target directory 'c': Not a directory" -t c d
mkdir e; check "-T" "0$(re d e)" -vT d e;      same "-T replaced it" "$(lines ./c=c ./e/ ./e/a=a ./e/b=b)" "$(tree)"
check "-T, three" "$(lines "1|mv: extra operand 'z'" "|$help")" -T x y z
check "-T and -t" "$(lines "1|mv: cannot combine --target-directory (-t) and --no-target-directory (-T)" "|$help")" -T -t x y
check "-t twice" "$(lines "1|mv: multiple target directories specified" "|$help")" -t e -t e c
ln -s e l; check "link to a folder" "0$(re c l/c)" -v c l
check "--strip-trailing-slashes" "0$(re l m)" -v --strip-trailing-slashes l/ m; same "moved the link" e "$(readlink m)"

# ---- backups
fresh; file a b c d e f
check "-b" "0|renamed 'a' -> 'f' (backup: 'f~')" -bv a f
check "-b again" "0|renamed 'b' -> 'f' (backup: 'f~')" -bv b f;      same "one backup" "ab" "$(cat f~ f)"
check "numbered" "0|renamed 'c' -> 'f' (backup: 'f.~1~')" -v --backup=numbered c f
check "existing" "0|renamed 'd' -> 'f' (backup: 'f.~2~')" -v --backup d f
check "simple" "0|renamed 'e' -> 'f' (backup: 'f~')" -v --backup=simple e f
file a b c d e
check "-S" "0|renamed 'a' -> 'f' (backup: 'f.~3~')" -v -S .bak a f
check "-S, simple" "0|renamed 'b' -> 'f' (backup: 'f.bak')" -v --backup=never -S .bak b f
check "none" "0$(re c f)" -v --backup=none c f
VERSION_CONTROL=simple SIMPLE_BACKUP_SUFFIX=.env check "environment" "0|renamed 'd' -> 'f' (backup: 'f.env')" -bv d f
mkdir g;  check "folder over file with -b" "0|renamed 'g' -> 'f' (backup: 'f.~4~')" -bvT --backup=t g f
file g f~; check "the backup itself" "1|mv: backing up 'g' might destroy source;  'g~' not moved" -b --backup=simple "$(mv g~ g~ 2>/dev/null; file g~; echo g~)" g
same "backup kept" "gg~" "$(cat g g~)"
check "bad control" "$(lines "1|mv: invalid argument 'x' for 'backup type'" "|Valid arguments are:" "|  - 'none', 'off'" "|  - 'simple', 'never'" "|  - 'existing', 'nil'" "|  - 'numbered', 't'" "|$help")" --backup=x a b
check "-b with -n" "$(lines "1|mv: cannot combine --backup with -n or --update=none" "|$help")" -bn a b

# ---- no permission: the backup is put back
if [ "$(id -u)" != 0 ]; then
  fresh; mkdir ro; file ro/a b; chmod 555 ro
  check "no permission" "1|mv: cannot move 'ro/a' to 'c': Permission denied" ro/a c
  check "no permission, -b" "1|mv: cannot move 'ro/a' to 'b': Permission denied" -b ro/a b
  same "nothing lost" "$(lines ./b=b ./ro/ ./ro/a=ro/a)" "$(tree)"
fi

# ---- the command line
fresh; file a
check "missing operand" "$(lines "1|mv: missing file operand" "|$help")"
check "one operand" "$(lines "1|mv: missing destination file operand after 'a'" "|$help")" a
check "bad option" "$(lines "1|mv: invalid option -- 'x'" "|$help")" -fx a b
check "unknown long option" "$(lines "1|mv: unrecognized option '--nope'" "|$help")" --nope a b
check "ambiguous" "$(lines "1|mv: option '--no-c' is ambiguous; possibilities: '--no-clobber' '--no-copy'" "|$help")" --no-c a b
check "-t alone" "$(lines "1|mv: option requires an argument -- 't'" "|$help")" a -t
check "--suffix alone" "$(lines "1|mv: option '--suffix' requires an argument" "|$help")" a --suffix
check "--force=x" "$(lines "1|mv: option '--force' doesn't allow an argument" "|$help")" --force=x a b
check "--update=x" "$(lines "1|mv: invalid argument 'x' for '--update'" "|Valid arguments are:" "|  - 'all'" "|  - 'none'" "|  - 'none-fail'" "|  - 'older'" "|$help")" --update=x a b
same "nothing moved" "./a=a" "$(tree)"
check "options last, shortened" "0$(re a b)" a b --verb --int
same "--help" "Usage: mv [OPTION]... [-T] SOURCE DEST" "$("$bin" --help | head -1)"
same "--version" "mv (silica-examples) 1.0" "$("$bin" --version)"
file 1 3
printf '1\nexit\n3\n' | while read -r f; do [ "$f" == exit ] || "$bin" "$f" "$f.x"; done
same "leaves standard input alone" "1.x 3.x" "$(echo ?.x)"

# ---- waiting at a prompt costs next to no processor time
fresh; file a b
mkfifo pipe
"$bin" -i a b < pipe 2> /dev/null & pid=$!
exec 9> pipe
sleep 3
used="$(ps -o time= -p "$pid" | tr -d ' ')"
echo y >&9; exec 9>&-; wait "$pid"
same "idle at a prompt" 0 "$(echo "$used" | awk -F'[:.]' '{ t = 0; n = NF; if (index($0, ".")) n--; for (i = 1; i <= n; i++) t = t * 60 + $i; print t + 0 }')"
rm pipe; same "and goes on" "./b=a" "$(tree)"

# ---- between file systems
case "$(uname)" in
  Darwin)
    if hdiutil create -quiet -size 40m -fs HFS+X -volname silicamv "$base/v.dmg" && mkdir "$base/vol" &&
       hdiutil attach -quiet -nobrowse -mountpoint "$base/vol" "$base/v.dmg"; then
      image="$base/vol" other="$base/vol/t"
      mkdir "$other"
    fi ;;
  Linux)
    if [ -w /dev/shm ] && [ "$(stat -c %d /dev/shm)" != "$(stat -c %d .)" ]; then
      other="$(mktemp -d /dev/shm/silica-mv.XXXXXX)"
    fi ;;
esac
about() { # mode, size, time, links of a file
  case "$(uname)" in
    Darwin) /usr/bin/stat -f '%Mp%03Lp %z %m %l' "$1" ;;
    *) stat -c '%04a %s %Y %h' "$1" ;;
  esac
}
if [ -z "$other" ]; then
  echo "skip  moves between file systems: there is no second file system here"
else
  fresh; o="$other"
  head -c 3000000 /dev/urandom > big; cp big "$base/big"; chmod 750 big; touch -t 202001020304 big
  want="$(about big)"
  check "across" "$(lines "0|copied 'big' -> '$o/big'" "|removed 'big'")" -v big "$o"
  same "across, kept mode and time" "$want" "$(about "$o/big")"
  same "across, kept the bytes" 0 "$(cmp "$base/big" "$o/big"; echo $?)"
  same "across, gone here" "" "$(tree)"
  file a; file b; printf old > "$o/a"; check "across, overwrite" 0 a "$o/a"; same "across, overwritten" a "$(cat "$o/a")"
  check "across, -b" 0 -b b "$o/a";   same "across, backed up" "ab" "$(cat "$o/a~" "$o/a")"
  file a; check "across, -n" 0 -n a "$o/a"; check "across, --no-copy" "1|mv: cannot move 'a' to '$o/new': $xdev" --no-copy a "$o/new"
  check "across, --no-copy -b" "1|mv: cannot move 'a' to '$o/a': $xdev" --no-copy --backup=numbered a "$o/a"
  same "across, backup put back" "$(lines "$o/a=b" "$o/a~=a")" "$(tree "$o" | grep -a "^$o/a")"

  fresh; find "$o" -mindepth 1 -delete
  mkdir -p d/sub d/ro; file d/f d/sub/g d/ro/h; ln d/f d/hard; ln -s f d/link; ln -s none d/broken; mkfifo d/pipe
  chmod 1750 d/sub; touch -t 202001020304 d/ro/h d/ro d/sub d/f; chmod 400 d/ro/h; chmod 500 d/ro
  touch -h -t 201901020304 d/link; touch -t 201801020304 d
  wants="$(for f in d/f d/hard d/sub/g d/ro/h; do about $f; done)" dirs="$(for f in d d/sub d/ro d/link; do about $f | cut -d' ' -f 1,3; done)"
  rm d/pipe; listing="$(cd d; tree)"; mkfifo d/pipe; touch -t 201801020304 d
  if [ "$(id -u)" != 0 ]; then
    check "across, source cannot be deleted" "1|mv: cannot remove 'd/ro/h': Permission denied" d "$o"
    same "across, it is still there" d/ro/h "$(cat d/ro/h)"
    same "across, and the copy whole" "./broken -> none|./f=d/f|./hard=d/f|./link -> f|./ro/|./ro/h=d/ro/h|./sub/|./sub/g=d/sub/g" "$(cd "$o/d"; rm pipe; tree | tr '\n' '|' | sed 's/|$//')"
    fresh; chmod -R u+rwx "$o"; mkdir -p d/sub d/ro; file d/f d/sub/g d/ro/h; ln d/f d/hard; ln -s f d/link; ln -s none d/broken
    chmod 1750 d/sub; touch -t 202001020304 d/ro/h d/ro d/sub d/f; chmod 400 d/ro/h; touch -h -t 201901020304 d/link
    mkfifo d/pipe; touch -t 201801020304 d; chmod 700 d/ro
    wants="$(for f in d/f d/hard d/sub/g d/ro/h; do about $f; done)" dirs="$(for f in d d/sub d/ro d/link; do about $f | cut -d' ' -f 1,3; done)"
  fi
  find "$o" -mindepth 1 -delete
  check "across, a folder" 0 d "$o"
  same "across, kept files" "$wants" "$(cd "$o"; for f in d/f d/hard d/sub/g d/ro/h; do about $f; done)"
  same "across, kept folders and links" "$dirs" "$(cd "$o"; for f in d d/sub d/ro d/link; do about $f | cut -d' ' -f 1,3; done)"
  same "across, kept hard links" yes "$([ "$o/d/f" -ef "$o/d/hard" ] && echo yes)"
  same "across, kept a fifo" yes "$([ -p "$o/d/pipe" ] && echo yes)"; rm "$o/d/pipe"
  same "across, the same tree" "$listing" "$(cd "$o/d"; tree)"
  same "across, folder gone here" "" "$(tree)"

  find "$o" -mindepth 1 -delete
  file x; ln x y
  check "across, hard links of two operands" 0 x y "$o"
  same "across, still linked" yes "$([ "$o/x" -ef "$o/y" ] && echo yes)"
  mkdir d "$o/d"; file d/f; check "across, over an empty folder" 0 d "$o"; same "across, replaced" d/f "$(cat "$o/d/f")"
  mkdir d; check "across, over a full folder" "1|mv: inter-device move failed: 'd' to '$o/d'; unable to remove target: Directory not empty" d "$o"
  check "across, back, verbose" "$(lines "0|created directory 'e'" "|copied '$o/d/f' -> 'e/f'" "|removed '$o/d/f'" "|removed directory '$o/d'")" -v "$o/d" e

  if [ "$(id -u)" != 0 ]; then
    fresh; find "$o" -mindepth 1 -delete
    mkdir s; file s/1 s/2; printf keep > "$o/2"; chmod 000 s/2
    check "across, unreadable" "1|mv: cannot open 's/2' for reading: Permission denied" s/2 "$o"
    same "across, unreadable, target kept" "$o/2=keep" "$(tree "$o")"
    check "across, unreadable inside" "1|mv: cannot open 's/2' for reading: Permission denied" s "$o"
    chmod 600 s/2
    same "across, unreadable inside, all kept" "$(lines ./s/ ./s/1=s/1 ./s/2=s/2)" "$(tree)"
    same "across, no copy left" "$o/2=keep" "$(tree "$o")"
    mkdir -p x/shut; chmod 000 x/shut
    check "across, unreadable folder" "1|mv: cannot access 'x/shut': Permission denied" x "$o"
    chmod 700 x/shut; chmod 500 "$o"
    check "across, target read-only" "1|mv: cannot create regular file '$o/1': Permission denied" s/1 "$o"
    chmod 700 "$o"
  fi

  if [ -n "$image" ]; then
    # The disk image is 40 MB: a bigger file does not fit on it.
    fresh; find "$o" -mindepth 1 -delete
    mkdir d; file d/a; head -c 60000000 /dev/zero > d/b; file d/c; printf old > "$o/b"
    check "across, disk full" "1|mv: error writing '$o/b': No space left on device" d/b "$o"
    same "across, disk full, nothing lost" "60000000 $o/b=old" "$(echo $(wc -c < d/b) "$(tree "$o")")"
    check "across, disk full, folder" "1|mv: error writing '$o/d/b': No space left on device" d "$o"
    same "across, disk full, nothing lost" "d/a 60000000 d/c $o/b=old" "$(echo $(cat d/a) $(wc -c < d/b) $(cat d/c) "$(tree "$o")")"
    rm -rf d; file f; xattr -w silica.test yes f
    check "across, xattr" 0 f "$o"; same "across, kept the xattr" yes "$(xattr -p silica.test "$o/f")"
  fi

  if [ -n "$image" ]; then
    # A folder moved into a file system that is mounted inside it must not copy its own copy.
    out="$(cd "$base" && "$bin" "$base" "$o/x" 2>&1; echo $?)"
    same "across, into itself" 1 "$(tail -1 <<< "$out")"
    same "across, into itself, all there" yes "$([ -d "$base/work" ] && [ -e "$base/big" ] && [ ! -e "$o/x" ] && echo yes)"
  fi
fi

exit "$failed"
