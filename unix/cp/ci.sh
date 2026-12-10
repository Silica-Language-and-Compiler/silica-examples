#!/usr/bin/env bash
# CI check for unix/cp. .github/scripts/run-examples.sh runs it from the repository root after
# `silica build unix/cp`. It copies files in a scratch folder and checks the copies, the
# messages and the exit statuses. Where the system's cp agrees with GNU's, it checks against it.
set -uo pipefail

bin="$PWD/unix/cp/.silica-build/cp/cp"
work="$(mktemp -d "${TMPDIR:-/tmp}/silica-cp.XXXXXX")"
work="$(cd "$work" && pwd -P)"
trap 'chmod -R u+rwx "$work" 2>/dev/null; rm -rf "$work"' EXIT
mkdir "$work/w"
cd "$work/w" || exit 1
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
answer=/dev/null
# check <label> <expected status and output> <args...>: the output is stdout, then stderr.
check() {
  local label="$1" want="$2" status=0; shift 2
  "$bin" "$@" > "$work/out" 2> "$work/err" < "$answer" || status=$?
  same "$label" "$want" "$status$(cat "$work/out" "$work/err" | sed 's/^/|/')"
}
stats() { # stats <GNU format> <BSD format> <file>
  case "$(uname)" in Darwin) /usr/bin/stat -f "$2" "$3" ;; *) stat -c "$1" "$3" ;; esac
}
mode() { stats '%a' '%Lp' "$1"; }
ino() { stats '%i' '%i' "$1"; }
links() { stats '%h' '%l' "$1"; }
mtime() { stats '%Y' '%m' "$1"; }
equal() { cmp -s "$2" "$3"; same "$1" 0 "$?"; }
put() { printf '%s\n' "$1" > "$2"; }
has() { same "$1" "$2" "$(cat "$3" 2>&1)"; }
try="|Try 'cp --help' for more information."

# Contents
put one a; put two b
check "file"                  "0" a c;                          has "its contents" one c
check "overwrite"             "0" b c;                          has "its new contents" two c
: > empty;                    "$bin" empty empty2;              equal "empty file" empty empty2
put long long; "$bin" a long;                                   has "shorter than before" one long
head -c 3000000 /dev/urandom > bin; "$bin" bin bin2;            equal "binary file" bin bin2
head -c 300000000 /dev/zero > large; echo end >> large
"$bin" large large2;                                            equal "large file" large large2
rm -f large large2
put odd ' a'\''é🙂 b'; "$bin" ' a'\''é🙂 b' odd2;               has "odd name" odd odd2
same "/dev/stdin" hello "$(echo hello | "$bin" /dev/stdin in1; cat in1)"
check "to /dev/null"          "0" a /dev/null
dd if=/dev/zero of=holes bs=1 count=1 seek=20000000 2>/dev/null
"$bin" holes holes2; equal "sparse file" holes holes2
head -c 1000000 /dev/zero > zeros; "$bin" --sparse=always zeros zeros2; equal "--sparse=always" zeros zeros2
"$bin" --sparse=never holes holes3; equal "--sparse=never" holes holes3
rm -f holes* zeros* bin*

# Operands
mkdir d e
check "into a folder"         "0" a b d;                        has "both are there" "$(lines one two)" <(cat d/a d/b)
check "-t"                    "0|'a' -> 'e/a'" -vt e a
check "-t last"               "0|'a' -> 'e/a'" -v a --target-directory=e
check "-T"                    "1|cp: cannot overwrite directory 'd' with non-directory" -T a d
check "target is a file"      "1|cp: target 'a': Not a directory" b c a
check "no target"             "1|cp: target 'no': No such file or directory" a b no
check "no -t target"          "1|cp: target directory 'no': No such file or directory" -t no a
check "no source"             "1|cp: cannot stat 'no': No such file or directory" no x
check "goes on"               "$(lines "1|'a' -> 'd/a'" "|cp: cannot stat 'no': No such file or directory")" -v no a d
check "no operand"            "$(lines "1|cp: missing file operand" "$try")"
check "one operand"           "$(lines "1|cp: missing destination file operand after 'a'" "$try")" a
check "-T extra"              "$(lines "1|cp: extra operand 'c'" "$try")" -T a b c
check "-T with -t"            "$(lines "1|cp: cannot combine --target-directory (-t) and --no-target-directory (-T)" "$try")" -T -t d a
check "slash after new"       "1|cp: cannot create regular file 'new/': Not a directory" a new/
check "in no folder"          "1|cp: cannot create regular file 'no/x': No such file or directory" a no/x
check "below a file"          "1|cp: cannot stat 'a/x': Not a directory" b a/x
check "folder"                "1|cp: -r not specified; omitting directory 'd'" d x
check "same file"             "1|cp: 'a' and 'a' are the same file" a a
check "same file, other name" "1|cp: 'a' and './a' are the same file" a ./a
mkdir d/twin; put three d/twin/a
check "just created"          "$(lines "1|'a' -> 'e/a'" "|cp: will not overwrite just-created 'e/a' with 'd/twin/a'")" -v a d/twin/a e
check "named twice"           "0|cp: warning: source file 'a' specified more than once" a a e
check "strip slashes"         "0|'a' -> 'x'" -v --strip-trailing-slashes a/ x
rm -r d/twin x

# Modes
put s s; chmod 750 s; "$bin" s m1;               same "new file's mode"        750 "$(mode m1)"
chmod 777 s; "$bin" s m2;                        same "less the umask"         755 "$(mode m2)"
chmod 777 s; "$bin" -p s m3;                     same "-p mode"                777 "$(mode m3)"
put t m4; chmod 600 m4; "$bin" s m4;             same "old file's mode"        600 "$(mode m4)"
"$bin" --preserve=mode s m4;                     same "old file, --preserve"   777 "$(mode m4)"
"$bin" --no-preserve=mode s m5;                  same "--no-preserve=mode"     644 "$(mode m5)"
"$bin" -p --no-preserve=mode s m6;               same "-p --no-preserve=mode"  644 "$(mode m6)"
"$bin" --preserve=ownership s m7;                same "--preserve=ownership"   755 "$(mode m7)"
chmod 4755 s; "$bin" s m8;                       same "set-user-ID goes"       755 "$(mode m8)"
"$bin" -p s m9;                                  same "set-user-ID stays, -p"  4755 "$(stats '%a' '%Mp%03Lp' m9)"
touch -t 202301150930 s; "$bin" -p s m10;        same "-p time"                "$(mtime s)" "$(mtime m10)"
"$bin" --preserve=timestamps s m10;              same "--preserve=timestamps"  "$(mtime s)" "$(mtime m10)"
"$bin" --attributes-only -p s m11;               same "--attributes-only"      "0 $(mtime s)" "$(wc -c < m11 | tr -d ' ') $(mtime m11)"
put keep m12; "$bin" --attributes-only s m12;    has "--attributes-only, old"  keep m12
rm -f m* s

# Force, and permissions
if [ "$(id -u)" != 0 ]; then
  put ro ro; chmod 444 ro
  check "read-only"           "1|cp: cannot create regular file 'ro': Permission denied" a ro
  check "-f"                  "$(lines "0|'a' -> 'ro'" "|removed 'ro'")" -fv a ro;  has "-f copied" one ro
  put no un; chmod 0 un
  check "unreadable"          "1|cp: cannot open 'un' for reading: Permission denied" un x
  mkdir shut; chmod 0 shut
  check "unreadable folder"   "1|cp: cannot access 'shut': Permission denied" -r shut x
  same "its mode"             0 "$(mode x)"
  chmod 755 shut x; rm -rf ro un shut x
fi
ln a hard
check "same, hard link"       "1|cp: 'a' and 'hard' are the same file" a hard
check "--remove-destination"  "$(lines "0|removed 'hard'" "|'a' -> 'hard'")" -v --remove-destination a hard
same "not a link now"         1 "$(links a)"

# -i, -n, -u
put y "$work/yes"; put n "$work/no"
answer="$work/no"
check "-i, no"                "1|cp: overwrite 'b'? " -i a b;                   has "-i, no: kept" two b
answer="$work/yes"
"$bin" b c
"$bin" b c; check "-i, yes"   "0|cp: overwrite 'c'? " -i a c;                   has "-i, yes: copied" one c
chmod 400 c
check "-i, read-only"         "$([ "$(id -u)" = 0 ] && echo "0|cp: overwrite 'c'? " || echo "0|cp: replace 'c', overriding mode 0400 (r--------)? ")" -if a c
rm -f c; answer=/dev/null
"$bin" b c; check "-i, end"   "1|cp: overwrite 'c'? " -i a c
check "-n"                    "0" -n a c;                                       has "-n: kept" two c
check "-n, new"               "0|'a' -> 'cn'" -nv a cn
check "-in: the last wins"    "0" -i -n a c
check "--update=none"         "0" --update=none a c
check "--update=none-fail"    "1|cp: not replacing 'c'" --update=none-fail a c; has "kept" two c
touch -t 202001010000 c
check "-u, newer"             "0|'a' -> 'c'" -uv a c
check "-u, not newer"         "0" -uv a c
check "-u, older"             "0" -p -uv b c

# Backups
rm -f c*; "$bin" b c
check "-b"                    "0|'a' -> 'c' (backup: 'c~')" -bv a c;            has "-b: backup" two c~
check "-S"                    "0|'a' -> 'c' (backup: 'c.old')" -v -S .old a c
check "--backup=numbered"     "0|'a' -> 'c' (backup: 'c.~1~')" -v --backup=numbered a c
check "--backup=t again"      "0|'a' -> 'c' (backup: 'c.~2~')" -v --backup=t a c
check "-b, numbered exist"    "0|'a' -> 'c' (backup: 'c.~3~')" -bv a c
check "--backup=none"         "0|'a' -> 'c'" -v --backup=none a c
check "--backup=simple"       "0|'a' -> 'c' (backup: 'c~')" -v --backup=simple a c
same  "VERSION_CONTROL"       "'a' -> 'c' (backup: 'c.~4~')" "$(VERSION_CONTROL=numbered "$bin" -bv a c)"
same  "SIMPLE_BACKUP_SUFFIX"  "'a' -> 'c' (backup: 'c.x')" "$(SIMPLE_BACKUP_SUFFIX=.x "$bin" -v --backup=simple a c)"
put s z~; put d z
check "backup is the source"  "1|cp: backing up 'z' might destroy source;  'z~' not copied" --backup=simple z~ z
check "-n with -b"            "$(lines "1|cp: --backup is mutually exclusive with -n or --update=none-fail" "$try")" -bn a c
rm -f c* z*

# Folders
mkdir -p t/sub/deep; put x t/x; put y t/sub/y; ln -s x t/link; ln -s nowhere t/dangling; : > t/sub/deep/z
check "-r"                    "0" -r t u;                       same "-r copied" "" "$(diff -r t u 2>&1 | grep -v dangling)"
same  "-r keeps links"        "x nowhere" "$(readlink u/link) $(readlink u/dangling)"
check "-r, again"             "0" -r t u;                       has "inside it now" x u/t/x
check "-rT"                   "0" -rT t u
check "-R v"                  "$(lines "0|'t/sub' -> 'v'" "|'t/sub/deep' -> 'v/deep'" "|'t/sub/deep/z' -> 'v/deep/z'" "|'t/sub/y' -> 'v/y'")" -Rv t/sub v
check "-r dir/."              "0" -r t/. v;                     has "dir/. copies contents" x v/x
(cd v; mkdir p; cd p; "$bin" -r .. ../../q 2>/dev/null); has "dir/.." x q/x
check "-rL"                   "1|cp: cannot stat 't/dangling': No such file or directory" -rL t l
same  "-rL follows"           file "$([ -L l/link ] || { [ -f l/link ] && echo file; })"
check "into itself"           "1|cp: cannot copy a directory, 't', into itself, 't/in'" -r t t/in
same  "into itself, copied"   "x no" "$(cat t/in/x) $([ -e t/in/in ] && echo yes || echo no)"
rm -r t/in
check "into itself, itself"   "1|cp: cannot copy a directory, 't', into itself, 't/t'" -r t t
rm -r t/t
check "folder over file"      "1|cp: cannot overwrite non-directory 'a' with directory 't'" -r t a
mkdir -p w1/x
check "file over folder"      "1|cp: cannot overwrite directory 'w1/x' with non-directory" t/x w1
chmod 750 t/sub; chmod 555 t/sub/deep
touch -t 202001020304 t/sub/deep t/sub t/x t
check "-a"                    "0" -a t ar
same  "-a modes"              "750 555" "$(mode ar/sub) $(mode ar/sub/deep)"
same  "-a times"              "$(mtime t) $(mtime t/sub) $(mtime t/x)" "$(mtime ar) $(mtime ar/sub) $(mtime ar/x)"
check "-a again"              "0" -aT t ar
"$bin" -r t/sub/deep ro1;     same "-r, read-only folder" "555 z" "$(mode ro1) $(ls ro1)"
"$bin" -r --no-preserve=mode t/sub/deep ro2; same "--no-preserve=mode, folder" 755 "$(mode ro2)"
(umask 077; "$bin" -r t um);  same "-r and the umask" "700 600" "$(mode um) $(mode um/x)"
(umask 0777; "$bin" -r t um2); chmod 700 um2; same "-r, umask 777" "0 0" "$(mode um2/x) $(mode um2/sub)"
chmod -R u+rwx t ar ro1 um um2
"$bin" -r t sys1; /bin/cp -R t sys2 2>/dev/null; same "-r as the system's cp" "$(cd sys2; ls -lR | awk '{print $1,$2,$5,$9,$11}')" "$(cd sys1; ls -lR | awk '{print $1,$2,$5,$9,$11}')"
"$bin" -a t sys3; /bin/cp -pR t sys4; same "-a as the system's cp -pR" "$(cd sys4; ls -lR)" "$(cd sys3; ls -lR)"
check "-x"                    "0" -rx t xf;                     has "-x copies" x xf/x
mkdir many; (cd many; touch $(seq 1 1500)); "$bin" -r many many2; same "many files" 1500 "$(ls many2 | wc -l | tr -d ' ')"
rm -rf many* sys* um* ro1 ro2 ar u v q l xf w1

# Links and special files
ln -s a la; ln -s nowhere dang
check "follows a link"        "0" la c;                         has "followed" one c; rm c
check "-P"                    "0|'la' -> 'c'" -Pv la c;         same "-P copies it" a "$(readlink c)"
check "-P over a link"        "0" -P dang c;                    same "-P replaces it" nowhere "$(readlink c)"; rm c
check "through a dangling"    "1|cp: not writing through dangling symlink 'dang'" a dang
rm -f dang; ln -s nowhere dang
check "over a dangling"       "$(lines "0|removed 'dang'" "|'a' -> 'dang'")" -v --remove-destination a dang
"$bin" b c; ln -s c lc; check "through a link" "0" a lc;        has "wrote through it" one c
check "link and its file"     "1|cp: 'la' and 'a' are the same file" la a
check "-b, link and its file" "1|cp: 'la' and 'a' are the same file" -b la a
mkdir dd; put in dd/in; ln -s dd ld
check "-rH"                   "0" -rH ld h;                     has "-H follows" in h/in
check "-r of a link"          "0" -r ld h2;                     same "-r does not" dd "$(readlink h2)"
mkdir lt lt2; ln -s ../lt2 lt/dd; check "folder onto a link" "1|cp: cannot overwrite non-directory 'lt/dd' with directory 'dd'" -r dd lt
check "--keep-directory-symlink" "0" -r --keep-directory-symlink dd lt; has "kept" in lt2/in
check "-l"                    "0|'a' -> 'al'" -lv a al;         same "-l links" "$(ino a)" "$(ino al)"
check "-l, over another"      "1|cp: cannot create hard link 'b' to 'a': File exists" -l a b
check "-l, the same"          "0" -l a al
check "-s"                    "0|'a' -> 'as'" -sv a as;         same "-s links" a "$(readlink as)"
check "-s, there"             "1|cp: cannot create symbolic link 'b' to 'a': File exists" -s a b
check "-sf"                   "0" -sf a as
check "-s elsewhere"          "1|cp: d/as: can make relative symbolic links only in current directory" -s a d/as
check "-s absolute"           "0" -s "$PWD/a" d/as;             same "absolute" "$PWD/a" "$(readlink d/as)"
check "-ls"                   "$(lines "1|cp: cannot make both hard and symbolic links" "$try")" -ls a x
check "-rl"                   "0" -rl dd dl;                    same "-rl links" "$(ino dd/in)" "$(ino dl/in)"
mkdir hl; put h hl/1; ln hl/1 hl/2
"$bin" -a hl hl2;             same "-a keeps hard links" "$(ino hl2/1)" "$(ino hl2/2)"
"$bin" -a hl/1 hl/2 e;        same "-a, operands" "$(ino e/1)" "$(ino e/2)"
"$bin" -r hl hl3;             same "-r does not" "1 1" "$(links hl3/1) $(links hl3/2)"
"$bin" -d hl/1 hl/2 d;        same "-d keeps hard links" "$(ino d/1)" "$(ino d/2)"
mkfifo ff; chmod 640 ff; check "-r fifo" "0" -r ff ff2
same "is a fifo"              "fifo 640" "$([ -p ff2 ] && echo fifo) $(mode ff2)"
(echo piped > ff) & check "fifo, read" "0" ff ff3;              has "fifo, contents" piped ff3
wait

# --parents
mkdir -p pp/q; put deep pp/q/f; mkdir to; chmod 750 pp
check "--parents"             "$(lines "0|pp -> to/pp" "|pp/q -> to/pp/q" "|'pp/q/f' -> 'to/pp/q/f'")" -v --parents pp/q/f to
same  "--parents mode"        750 "$(mode to/pp)"
check "--parents again"       "0|'pp/q/f' -> 'to/pp/q/f'" -v --parents pp/q/f to
check "--parents -r"          "0" -r --parents pp/q to
check "--parents, no folder"  "$(lines "1|cp: with --parents, the destination must be a directory" "$try")" --parents pp/q/f nope
put f to2; mkdir to3; put f to3/pp
check "--parents, in the way" "1|cp: 'to3/pp' exists but is not a directory" --parents pp/q/f to3

# The command line
check "bad option"            "$(lines "1|cp: invalid option -- 'y'" "$try")" -y a x
check "unknown long option"   "$(lines "1|cp: unrecognized option '--nope'" "$try")" --nope a x
check "ambiguous"             "$(lines "1|cp: option '--re' is ambiguous; possibilities: '--recursive' '--reflink' '--remove-destination'" "$try")" --re a x
check "shortened"             "0|'a' -> 'x'" --verb --rem a x
check "-S alone"              "$(lines "1|cp: option requires an argument -- 'S'" "$try")" a x -S
check "--sparse alone"        "$(lines "1|cp: option '--sparse' requires an argument" "$try")" a x --sparse
check "--force=x"             "$(lines "1|cp: option '--force' doesn't allow an argument" "$try")" --force=x a x
check "--update=x"            "$(lines "1|cp: invalid argument 'x' for '--update'" "|Valid arguments are:" "|  - 'all'" "|  - 'none'" "|  - 'none-fail'" "|  - 'older'" "$try")" --update=x a x
check "--preserve"            "0" --preserve --preserve=mode,time,link a x
put dash ./-v
check "--"                    "0|'-v' -> 'x'" -v -- -v x
same  "--help"                "Usage: cp [OPTION]... [-T] SOURCE DEST" "$("$bin" --help | head -1)"
same  "--version"             "cp (silica-examples) 1.0" "$("$bin" --version)"
same  "leaves standard input alone" "3 x1 x2 x3" "$(printf 'x1\nx2\nx3\n' | { n=0; while read -r f; do "$bin" a "$f"; n=$((n+1)); done; echo $n x?; })"

exit "$failed"
