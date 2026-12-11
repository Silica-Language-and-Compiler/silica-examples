#!/usr/bin/env bash
# CI check for unix/find. .github/scripts/run-examples.sh runs it from the repository root
# after `silica build unix/find`. It searches small folders in a scratch folder and checks the
# output, the messages and the exit statuses.
set -uo pipefail

bin="$PWD/unix/find/.silica-build/find/find"
work="$(mktemp -d "${TMPDIR:-/tmp}/silica-find.XXXXXX")"
trap 'chmod -R u+rwx "$work"; rm -rf "$work"' EXIT
mkdir "$work/top" "$work/io" && cd "$work/top" || exit 1
export LC_ALL=C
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
run() { status=0; "$bin" "$@" > ../io/out 2> ../io/err < /dev/null || status=$?; }
# check <expected> <args...>: the status, then "|" before each line of stdout and of stderr.
# NUL shows as 0.
check() {
  local want="$1"; shift
  run "$@"
  same "$*" "$want" "$status$(cat ../io/out ../io/err | tr '\000' '0' | sed 's/^/|/' | tr -d '\n')"
}
# fits <pattern> <name> [-iname]: the pattern fits a file of this name.  differ: it does not.
glob() { : > "../io/g/$2"; "$bin" ../io/g -type f "${4:--name}" "$1" | sed 's|^../io/g/||' > ../io/out; rm -f "../io/g/$2"; same "'$1' and '$2'" "$3" "$(cat ../io/out)"; }
fits()   { glob "$1" "$2" "$2" "${3:--name}"; }
differ() { glob "$1" "$2" "" "${3:--name}"; }
mkdir ../io/g

#   a            b/c.txt  b/.h   b/d/       b/d/e.TXT (3 bytes)   link -> b   dead -> nowhere
mkdir -p b/d
printf 'abc' > b/d/e.TXT
: > b/c.txt
: > b/.h
: > a
ln -s b link
ln -s nowhere dead

# ---- walking

check '0|.|./a|./b|./b/.h|./b/c.txt|./b/d|./b/d/e.TXT|./dead|./link'
check '0|.|./a|./b|./b/.h|./b/c.txt|./b/d|./b/d/e.TXT|./dead|./link' -print
check '0|b/|b/.h|b/c.txt|b/d|b/d/e.TXT'          b/
check '0|a|b/d|b/d/e.TXT'                         a b/d
check '0|./b/.h|./b/c.txt|./b/d/e.TXT|./b/d|./b' ./b -depth
check '0|b'                                       b -maxdepth 0
check '0|b/d/e.TXT'                               b -mindepth 2
check '0|b/.h|b/c.txt|b/d'                        b -mindepth 1 -maxdepth 1
check '0|b/d|b'                                   b -depth -type d
check '0|b|b/d'                                   b -xdev -type d
check '0|b/d|b/d/e.TXT'                           -- b/d
check "1|a|find: 'nope': No such file or directory" nope a
check '0|b0b/d0b/d/e.TXT0'                        b -not -name '*c*' -a -not -name .h -print0

# ---- symbolic links

check '0|link'                                    link
check '0|link|link/.h|link/c.txt|link/d|link/d/e.TXT' -H link
check '0|link/d/e.TXT'                            -L link -name 'e*'
check '0|link|dead'                               link dead -type l
check '0|dead'                                    -L link dead -type l
check '0|dead'                                    -H dead
check '0|link'                                    -L -P link
mkdir loop loop/in
ln -s ../in loop/in/self
ln -s .. loop/in/up
check "1|loop|loop/in|find: File system loop detected; 'loop/in/self' is part of the same file system loop as 'loop/in'.|find: File system loop detected; 'loop/in/up' is part of the same file system loop as 'loop'." -L loop
check '0|loop|loop/in|loop/in/self|loop/in/up'    loop
rm -r loop
ln -s round round
check "1|find: 'round': Too many levels of symbolic links" -L round
check '0|round'                                   round
rm round

# ---- names

check '0|b/c.txt'               b -name '*.txt'
check '0|b/c.txt|b/d/e.TXT'     b -iname '*.txt'
check '0|b/.h|b/c.txt'          b -path 'b/?*' -not -path 'b/d*'
check '0|b/d/e.TXT'             b -path 'b*T'
check '0|b/d/e.TXT'             b -wholename 'b/d/*'
check '0|b/d|b/d/e.TXT'         b -ipath 'B/D*'
check '0|.'                     . -name .
check '0|b/d//'                 b/d// -name d
check '0|/'                     / -maxdepth 0 -name /
fits '*' .x;         fits '?x' .x;        fits 'a*b*c' aXbXbXc;  differ 'a*b' aXbX
fits '[a-c]?' bz;    differ '[!a-c]?' bz; fits '[^a-c]?' dz;     differ '?' ab
fits '[]x]' ']';     fits '[a-]' '-';     fits 'a[' 'a[';        fits '\*' '*'
differ '\*' x;       fits '[\]x]' ']';    fits '[[:digit:]]*' 1a; differ '[[:alpha:]]' 1
fits '[[:upper:]x]' A; fits '[[.-.]]' '-'; fits '**' ab;         differ 'a' A
fits 'a' A -iname;   fits '[a-z]' Q -iname; differ '[!q]' Q -iname; differ 'a\' 'a'
fits '?.c' 'é.c';    fits '[à-ü]' 'é';    differ '??' 'é';       fits '[[:upper:]]' a -iname
fits '*a*a*a*a*a*a*a*a' aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa;  differ '*a*a*a*a*a*a*a*b' aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa

# ---- tests

check '0|./a|./b/.h|./b/c.txt|./b/d/e.TXT'  . -type f
check '0|.|./b|./b/d|./dead|./link'         . -type d,l
check '0|./b/d/e.TXT'                       . -type f -size 1
check '0|./a|./b/.h|./b/c.txt'              . -type f -size 0
check '0|./b/d/e.TXT'                       . -type f -size 3c
check '0|./b/d/e.TXT'                       . -type f -size 2w
check '0|./b/d/e.TXT'                       . -type f -size +2c
check '0|./a|./b/.h|./b/c.txt'              . -type f -size -3c
check '0|./a|./b/.h|./b/c.txt'              . -type f -size -1M
check '0|./b/d/e.TXT'                       . -type f -size 1G
check '0'                                   . -type f -size +1k
mkdir hollow
check '0|./a|./b/.h|./b/c.txt|./hollow'     . -empty
check '0|./hollow'                          . -depth -type d -empty
rmdir hollow
touch -t 200001010000 a
check '0|./a'                               . -type f -mtime +1000
check '0|./a'                               . -type f -mmin +9999
check '0|./b/.h|./b/c.txt|./b/d/e.TXT'      . -type f -mtime 0
check '0|./b/.h|./b/c.txt|./b/d/e.TXT'      . -type f -mtime -1
check '0|./b/.h|./b/c.txt|./b/d/e.TXT'      . -type f -mmin -60
check '0|./a|./b/.h|./b/c.txt|./b/d/e.TXT'  . -type f -cmin -60 -ctime 0
check '0|./a'                               . -type f -atime +1000 -amin +9999
check '0|./b/.h|./b/c.txt|./b/d/e.TXT'      . -type f -newer a
check '0'                                   a -newer a
check "1|find: 'nope': No such file or directory" . -newer nope
chmod 640 a; chmod 4755 b/c.txt
check '0|./a'                               . -type f -perm 640
check '0|./a'                               . -type f -perm u=rw,g=r
check '0|./b/c.txt'                         . -type f -perm -u+x
check '0|./b/.h|./b/c.txt|./b/d/e.TXT'      . -type f -perm /o+r,g+w
check '0|./b/c.txt'                         . -type f -perm /7000
check '0|./a|./b/.h|./b/c.txt|./b/d/e.TXT'  . -type f -perm /000
chmod 644 b/c.txt
check '0|a'                                 a -user "$(id -un)" -uid "$(id -u)" -user "$(id -u)"
check '0|a'                                 a -uid -"$(($(id -u) + 1))" -not -uid +"$(id -u)"
check '0'                                   a -user no-such-user
group="$(ls -ln a | awk '{ print $4 }')"
check '0|a'                                 a -gid "$group" -group "$group"
check '0|a'                                 a -group "$(ls -l a | awk '{ print $4 }')"
ln a twin
check '0|a|twin'                            a b twin -samefile a -links 2
check '0|a'                                 a twin -prune -inum "$(ls -i a | awk '{ print $1 }')" -print -quit
rm twin
if [ "$(id -u)" -ne 0 ]; then
  mkdir shut; chmod 000 shut
  check "1|shut|find: 'shut': Permission denied"  shut
  check "1|shut|find: 'shut': Permission denied"  shut -depth
  check "1|find: 'shut': Permission denied"       shut -empty
  rmdir shut
fi

# ---- operators and actions

check '0|b|b/.h|b/d|b/d/e.TXT'   b -not -name 'c*'
check '0|b/.h|b/c.txt'           b -maxdepth 1 ! -type d
check '0|b/.h|b/c.txt'           b -name .h -o -name 'c*'
check '0|b/c.txt|b/d/e.TXT'      b -false -a -true -o -name '*.[tT]*' -type f
check '0|b/c.txt'                b -name .h -o -name 'c*' -print
check '0|b/.h|b/c.txt'           b '(' -name .h -o -name 'c*' ')' -print
check '0|b/d/e.TXT'              b ! '(' -name .h -o -name 'c*' ')' -type f
check '0|b/c.txt'                b ! ! -name 'c*'
check '0|b/d'                    b -name nope -o -type d , -name d
check '0|b|b/.h|b/c.txt'         b -name d -prune -o -print
check '0|b|b/.h|b/c.txt|b/d'     b -name d -prune , -print
check '0|b/d'                    b -name d -prune
check '0|b/.h|b/c.txt|b/d/e.TXT|b/d|b' b -depth -name d -prune , -true -print
check '0|b|b|b/.h|b/.h'          b -maxdepth 1 -print -name '*' -print -name .h -quit
check '0'                        b -name c.txt -quit
check '0|b/c.txt'                b -name c.txt -print -quit
check '0|a0a|b0b|'"b/.h0b/.h|b/c.txt0b/c.txt|b/d0b/d"  a b -maxdepth 1 -print0 -print
check '0'                        b -true -false

# ---- the command line

check "1|find: unknown predicate \`-nope'"                  . -nope
check "1|find: missing argument to \`-name'"                . -name
check "1|find: paths must precede expression: \`x'"         . -print x
check "1|find: -exec is not supported by this find"         . -exec ls '{}' ';'
check "1|find: -delete is not supported by this find"       . -delete
check "1|find: -printf is not supported by this find"       . -printf %p
check "1|find: -newermt is not supported by this find"      . -newermt 2020-01-01
check "1|find: invalid argument \`1x' to \`-mtime'"         . -mtime 1x
check "1|find: invalid argument \`+' to \`-links'"          . -links +
check "1|find: invalid -size type \`x'"                     . -size 1x
check "1|find: invalid argument \`k' to -size"              . -size k
check "1|find: invalid mode 'u+q'"                          . -perm u+q
check "1|find: invalid mode '888'"                          . -perm 888
check "1|find: Unknown argument to -type: x"                . -type x
check "1|find: Must separate multiple arguments to -type using: ','" . -type fd
check "1|find: Last file type in list argument to -type is missing, i.e., list is ending on: ','" . -type f,
check "1|find: Expected a positive decimal integer argument to -maxdepth, but got '-1'" . -maxdepth -1
check "1|find: invalid expression; I was expecting to find a ')' somewhere but did not see one." . '(' -true
check "1|find: invalid expression; you have too many ')'"   . -true ')'
check "1|find: invalid expression; empty parentheses are not allowed." . '(' ')'
check "1|find: expected an expression after '-o'"           . -true -o
check "1|find: expected an expression after '!'"            . !
check "1|find: expected an expression between '-a' and ')'" . '(' -true -a ')'
check "1|find: invalid expression; you have used a binary operator '-o' with nothing before it." . -o -true
check '0|find (silica-examples) 1.0'                        --version
same "--help" "Usage: find [-H] [-L] [-P] [path...] [expression]" "$("$bin" --help | sed -n 1p)"

# ---- many files: a folder with a long list of names, which is read in pieces

mkdir many && (cd many && i=0 && while [ $i -lt 1500 ]; do : > "a-name-of-some-length-$i"; i=$((i + 1)); done; mkdir dir; : > dir/z)
same "many files"        1503 "$("$bin" many | wc -l | tr -d ' ')"
same "many, each once"   1503 "$("$bin" many | sort -u | wc -l | tr -d ' ')"
same "many, by size"     1501 "$("$bin" many -size 0 -type f | wc -l | tr -d ' ')"
same "many, -depth ends" "many/dir/z many/dir many" "$("$bin" many -depth ! -name 'a-*' | tr '\n' ' ' | sed 's/ $//')"
same "one line is read"  "many" "$("$bin" many | head -n 1)"

# Standard input belongs to the caller's loop.
same "leaves standard input alone" "a a exit a b a" \
  "$(printf 'a\nexit\nb\n' | while read -r line; do echo "$line"; "$bin" a; done | tr '\n' ' ' | sed 's/ $//')"

exit "$failed"
