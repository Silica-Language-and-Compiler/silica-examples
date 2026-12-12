#!/usr/bin/env bash
# CI check for unix/bash. .github/scripts/run-examples.sh runs it from the repository root after
# `silica build unix/bash`. Each piece of script below runs twice, in the system's bash and in
# the Silica one, in a new folder with the same few files; what they print, their exit status,
# and whether they wrote to standard error must be the same.
#
# The Silica bash starts the commands of the folders beside it (unix/ls and so on) before
# those of $PATH. So that both shells run the same programs, the ones that are built are put in
# a folder at the front of the system bash's $PATH. Its own builtins (echo, pwd, test, printf)
# stay its own: the checks use those in ways where they and the programs agree.
set -uo pipefail

unix="$PWD/unix"
bin="$unix/bash/.silica-build/bash/bash"
work="$(cd -P "${TMPDIR:-/tmp}" && mktemp -d "$PWD/silica-bash.XXXXXX")" || exit 1
trap 'rm -rf "$work"' EXIT
failed=0
export LC_ALL=C

# The commands beside this one that are built.
mkdir "$work/bin"
for dir in "$unix"/*/; do
  name="$(basename "$dir")"
  [ "$name" = bash ] && continue
  [ -x "$dir.silica-build/$name/$name" ] && ln -s "$dir.silica-build/$name/$name" "$work/bin/$name"
done

fresh() {
  rm -rf "$work/w"
  mkdir -p "$work/w/dir/sub"
  cd "$work/w" || exit 1
  printf 'one\ntwo\nthree\n' > f.txt
  printf 'b\na\nc\n' > g.txt
  : > dir/x.c; : > dir/y.c; : > dir/z.h; : > .hidden
}

# run <shell> <arguments>: what it prints, its status, and "stderr" if it wrote any.
run() {
  local out status=0
  fresh
  out="$("$@" 2> "$work/err" < /dev/null)" || status=$?
  printf '%s\n(%s)\n' "$out" "$status"
  [ -s "$work/err" ] && echo stderr
  return 0
}

same() { # same <label> <expected> <actual>
  if [ "$2" == "$3" ]; then
    echo "ok    $1"
  else
    echo "FAIL  $1"; echo "--- expected"; printf '%s\n' "$2"; echo "--- got"; printf '%s\n' "$3"
    failed=1
  fi
}

like() { # like <script>: the same from both shells
  local label="${1%%$'\n'*}"
  same "${label:0:70}" "$(PATH="$work/bin:$PATH" run bash -c "$1")" "$(run "$bin" -c "$1")"
}

gives() { # gives <label> <expected> <script>: where the system's bash may be too old, or differ
  same "$1" "$2" "$(run "$bin" -c "$3")"
}

# The pieces of script, each ended by a line of three dashes.
while IFS= read -r line; do
  if [ "$line" == "---" ]; then
    like "$piece"
    piece=""
  else
    piece="${piece:+$piece
}$line"
  fi
done <<'PIECES'
echo hello
---
x=1; y="a b"; echo $x "$y" '$x' "\$x"
---
echo a; false; echo $?; true; echo $?
---
if true; then echo yes; else echo no; fi; if false; then echo yes; elif true; then echo elif; fi
---
for i in 1 2 3; do echo "i=$i"; done
---
i=0; while [ $i -lt 3 ]; do echo $i; i=$((i+1)); done
---
f() { echo "f got $1 and $#"; return 3; }; f a b; echo $?
---
case foo.txt in *.c) echo c;; *.txt) echo txt;; *) echo other;; esac
---
cat f.txt | sort | head -2
---
echo $(echo inner) and `echo back`
---
ls dir; ls dir/*.c; echo dir/*.h dir/*.nope
---
echo out > o.txt; cat o.txt; echo more >> o.txt; cat o.txt
---
cat <<EOF
here ${x:-default} and $((2 + 3))
EOF
---
x=hello; echo ${#x} ${x%lo} ${x#he} ${x/l/L} ${x//l/L} ${x:1:3} ${y:-unset} ${x:+set}
---
true && echo and; false || echo or; false && echo no; true || echo no
---
(cd dir; pwd | sed 's|.*/||'); pwd | sed 's|.*/||'
---
cd dir && pwd | sed 's|.*/||'; cd ..; cd - > /dev/null; echo $OLDPWD | sed 's|.*/||'
---
a="x y z"; for w in $a; do echo "[$w]"; done; for w in "$a"; do echo "[$w]"; done
---
set -- a "b c" d; echo $#; for p in "$@"; do echo "<$p>"; done; shift; echo $1
---
[ -f f.txt ] && echo file; [ -d dir ] && echo dir; [ -e nope ] || echo none; [ "a" = "a" ] && echo eq; [ 3 -gt 2 ] && echo gt
---
[[ abc == a* ]] && echo match; [[ -n "" ]] || echo empty; [[ 2 -lt 10 && a < b ]] && echo both
---
printf '%s-%d-%5.2f|%-5s|%05d\n' str 42 3.14159 ab 7
---
read a b <<< "one two three"; echo "$a|$b"
---
while read line; do echo "got $line"; done < f.txt
---
cat f.txt | while read l; do echo "<$l>"; done
---
echo $((1+2*3)) $((10/3)) $((10%3)) $((2**8)); ((x=5)); echo $x; (( x > 3 )) && echo big
---
x=5; y=$((x++)); echo $x $y; for ((i=0;i<3;i++)); do echo $i; done
---
export FOO=bar; env | grep '^FOO='; FOO=baz env | grep '^FOO='; echo $FOO
---
nosuchcmd; echo $?
---
exit 7
---
f() { local x=inner; echo $x; }; x=outer; f; echo $x
---
echo a; echo b >&2; echo c 2>/dev/null
---
x=$(false); echo $?; x=$(echo hi; exit 4); echo $? $x
---
! true; echo $?; ! false; echo $?
---
eval 'echo evaled $((1+1))'; v=x; eval "$v=9"; echo $x
---
for f in dir/*; do echo "${f##*/}"; done | sort -r
---
i=0; until [ $i -ge 2 ]; do i=$((i+1)); echo $i; done; for i in 1 2 3 4; do [ $i = 2 ] && continue; [ $i = 4 ] && break; echo $i; done
---
unset x; echo "${x-unset}" "${x:=assigned}" "$x"; readonly r=1; r=2; echo "r=$r"
---
IFS=:; p="a:b:c"; for x in $p; do echo $x; done; set -- 1 2 3; echo "$*"
---
trap 'echo bye' EXIT; echo working
---
set -e; echo before; false; echo after
---
echo "$(cat <<EOF
nested here document
EOF
)"
---
{ echo g1; echo g2; } | sort -r; { echo to-file; } > t.txt; cat t.txt
---
echo "a  b" | tr -s ' ' | cut -d' ' -f2; echo abc | tr a-c A-C
---
parse() { while getopts "ab:c" o; do echo "$o:${OPTARG-}"; done; shift $((OPTIND-1)); echo "rest: $*"; }; parse -a -b val -c x y
---
echo first; sleep 0.2 & wait; echo done $?
---
sh -c 'exit 9' & wait $!; echo "waited $?"
---
fact() { if [ $1 -le 1 ]; then echo 1; else echo $(( $1 * $(fact $(($1-1))) )); fi; }; fact 6
---
x=1; { x=2; }; echo $x; (x=3); echo $x; echo hi | { read v; echo "v=$v"; }; echo "v after=$v"
---
f() { echo in-f; }; f | tr a-z A-Z; f > ff.txt; cat ff.txt
---
a=1 b=2; echo $a$b; a=3 true; echo $a; c=$a$b; echo $c
---
echo "quote \"inner\" done" 'it'"'"'s'; echo a\ b; echo "multi
line"
---
v="  spaced   out  "; echo $v; echo "$v"; echo ${v}x
---
set -- one two three; echo "$1 ${2} $3 ${#} $*"; echo "${@:2}"
---
if [ -z "$nothing" ] && [ ! -e /nonexistent ]; then echo ok; fi; [ a != b -a 1 -eq 1 ] && echo compound; [ a = b -o 1 -eq 1 ] && echo or
---
echo start; exec 3> fd3.txt; echo to3 >&3; exec 3>&-; cat fd3.txt
---
echo err 1>&2 2>/dev/null; { echo o; echo e >&2; } 2>&1 | sort
---
cat <<-EOF
	tabbed
	lines
	EOF
cat <<'EOF'
no $expansion here
EOF
---
x=3; case $x in 1|2) echo low;; [3-5]) echo mid;; *) echo high;; esac; case "a b" in "a b") echo quoted;; esac
---
f() { return 5; }; f; echo $?; g() { f; }; g; echo $?
---
n=0; while read -r line; do n=$((n+1)); done < f.txt; echo "lines=$n"; while IFS=: read -r a b; do echo "$b-$a"; done <<< "k:v"
---
echo $(( 5 - -3 )) $(( -5 / 2 )) $(( 7 % -3 )) $(( 1 << 4 )) $(( 6 & 3 )) $(( 6 | 3 )) $(( 6 ^ 3 )) $(( ~5 )) $(( !0 )) $(( 3 > 2 ? 10 : 20 ))
---
i=5; let i+=10; echo $i; let "j = i * 2"; echo $j
---
p=/usr/local/bin/tool.tar.gz; echo ${p##*/} ${p%/*} ${p%%.*} ${p#*.} ${p/local/LOCAL}
---
cd /; pwd; cd /usr/bin; pwd; cd ..; pwd; cd nonexistent 2>/dev/null; echo $?; pwd
---
echo "dir/*.c"; echo dir/?.h; echo [fg].txt; echo .h*; x='*'; echo "$x"; set -f; echo *; set +f
---
ls | head -3 | sort; yes | head -2
---
outer() { local v=1; inner; echo "outer v=$v"; }; inner() { v=2; }; outer; echo "global v=${v-unset}"
---
s="a b c"; set -- $s; echo "$#:$2"; IFS=,; set -- $s; echo "$#"; unset IFS; t="x,y"; IFS=, read p q <<< "$t"; echo "$q$p"
---
if ! grep -q nothing f.txt; then echo "not found"; fi; if grep -q two f.txt; then echo found; fi; grep -c o f.txt
---
mkdir -p newdir/deep && touch newdir/deep/file && ls newdir/deep && rm -r newdir && [ ! -d newdir ] && echo removed
---
cp f.txt h.txt; mv h.txt i.txt; head -1 i.txt; tail -1 i.txt; sort g.txt | uniq | tr '\n' ' '; echo
---
x=10; while (( x > 7 )); do echo $x; (( x-- )); done; if (( x == 7 )); then echo seven; fi
---
# a comment
echo after comment # trailing
echo "# not a comment"; echo a#b
---
x=5
if [ $x -gt 3 ]
then
  echo big
else
  echo small
fi
---
echo $(echo $(echo nested)) "$(echo "quoted $(echo inner)")"
---
echo 'echo sourced $1; V=fromfile' > s.sh; . ./s.sh arg; echo $V
---
echo 'echo script $1 $#; exit 3' > sc.sh; sh sc.sh a b; echo $?
---
false | true; echo $?; set -o pipefail; false | true; echo $?
---
echo {a,b,c} x{1..3}y {a,b}{1,2} pre{,fix} {c..a} {} {x} "{a,b}"
---
f() { for i in 1 2; do echo "background $i $v"; done; }; v=carried; f & wait; echo after
---
( sleep 0.2; echo sub-done ) & echo first; wait $!; echo "status $?"
---
echo a; if then
PIECES

# What the system's bash cannot be asked: it may be bash 3.2, and its echo is a builtin.
gives "\${x^^} and \${x,,}" "ABC abc
(0)" 'x=aBc; echo ${x^^} ${x,,}'
gives ";& in case" "one
two
(0)" 'case a in a) echo one ;& b) echo two ;; c) echo three ;; esac'
same "--version" "bash (silica-examples) 0.1, a shell written in Silica" "$("$bin" --version)"

# A script in a file, and from standard input.
fresh
printf 'echo "$0 $1 $#"\nfor i in 1 2; do\n  echo $i\ndone\nexit 5\n' > s1.sh
same "a script in a file" "s1.sh a 2
1
2
(5)" "$("$bin" s1.sh a b; echo "($?)")"
same "a script from standard input" "x=this line is for read
(0)" "$(printf 'read x\nthis line is for read\necho "x=$x"\n' | "$bin"; echo "($?)")"
same "a missing script" "127" "$("$bin" nofile.sh 2> /dev/null; echo $?)"
same "a syntax error" "2" "$("$bin" -c 'echo "open' 2> /dev/null; echo $?)"

# The commands beside this one come first.
if [ -x "$unix/ls/.silica-build/ls/ls" ]; then
  same "ls is unix/ls" "ls is $unix/ls/.silica-build/ls/ls" "$("$bin" -c 'type ls')"
fi

exit "$failed"
