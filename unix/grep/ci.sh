#!/usr/bin/env bash
# CI check for unix/grep. .github/scripts/run-examples.sh runs it from the repository root
# after ci-setup.sh and `silica build unix/grep`. It searches small files in a scratch folder and checks the
# output, the messages and the exit statuses.
set -uo pipefail

bin="$PWD/unix/grep/.silica-build/grep/grep"
work="$(mktemp -d "${TMPDIR:-/tmp}/silica-grep.XXXXXX")"
trap 'chmod -R u+rwx "$work"; rm -rf "$work"' EXIT
cd "$work" || exit 1
failed=0

same() { # same <label> <expected> <actual>
  if [ "$2" == "$3" ]; then
    echo "ok    $1"
  else
    echo "FAIL  $1"; echo "--- expected"; printf '%s\n' "$2"; echo "--- got"; printf '%s\n' "$3"
    failed=1
  fi
}
# check <expected> <args...>: status, then "|" before each line of stdout, then of stderr. NUL
# shows as 0 and ESC as ^.
check() {
  local want="$1" status=0; shift
  "$bin" "$@" > "$work/../out.$$" 2> "$work/../err.$$" < "${in:-/dev/null}" || status=$?
  same "$*" "$want" "$status$(cat "$work/../out.$$" "$work/../err.$$" | tr '\000\033' '0^' | sed 's/^/|/' | tr -d '\n')"
  rm -f "$work/../out.$$" "$work/../err.$$"
}
# match <pattern> <text> <args...>: the pattern selects the text.  differ: it does not.
match()  { same "'$1' fits '$2' ${*:3}" 0 "$(printf '%s\n' "$2" | "$bin" -q "${@:3}" -e "$1" 2>&1; echo $?)"; }
differ() { same "'$1' does not fit '$2' ${*:3}" 1 "$(printf '%s\n' "$2" | "$bin" -q "${@:3}" -e "$1" 2>&1; echo $?)"; }
# spans <pattern> <text> <matches> <args...>: the parts that match.
spans()  { same "'$1' in '$2' ${*:4}" "$3" "$(printf '%s\n' "$2" | "$bin" -o "${@:4}" -e "$1" 2>&1 | tr '\n' ',')"; }
# wrong <pattern> <message> <args...>
wrong()  { local out status=0; out="$("$bin" "${@:3}" -e "$1" /dev/null 2>&1)" || status=$?; same "'$1' is wrong ${*:3}" "grep: $2 2" "$out $status"; }

# ---- regular expressions

match 'a*b' 'a*b';        match '*a' 'x*a';          differ '*a' 'xa';         match '^*a' '*a'
match '\(*a\)' '*a';      match 'a\{2\}' 'aa';       differ '^a\{2\}$' 'aaa';  match 'a\{2,\}' 'aaa'
match 'a\|b' 'b';         match 'a\+b' 'aab';        differ 'a\+b' 'b';        match 'ab\?c' 'ac'
match 'a+b' 'a+b';        match 'a{2}' 'a{2}';       match '(a)' '(a)';        match 'a|b' 'a|b'
match 'a^b' 'a^b';        match 'a$b' 'a$b';         match '\(^a\)' 'ab';      differ '\(^a\)' 'ba'
match 'a\(b$\)' 'ab';     match '\.' 'a.b';          differ 'a\.b' 'axb';      match '' ''
match 'a|b' 'b' -E;       match '(ab)+c' 'ababc' -E; match 'a{1' 'a{1' -E;     match 'a{,2}b' 'aab' -E
differ '^a{,2}b' 'aaab' -E; match '()' 'x' -E;       match 'a||b' 'x' -E;      match '*a' 'a' -E
match '(|a)b' 'b' -E;     match 'a\{2' 'a{2' -E;     match '(^|x)a' 'xa' -E;   match 'a{2}{2}' 'aaaa' -E
match '^$' '';            match 'x*' 'abc';          match '(a*)*b' 'aab' -E;  match '(a|ab)(c|bcd)(d*)$' 'abcd' -E
differ '^a{3,5}$' 'aa' -E; match '^a{3,5}$' 'aaaa' -E; differ '^a{3,5}$' 'aaaaaa' -E; match '^(a{2}){2,3}$' 'aaaaaa' -E
match '[]a]' ']';         match '[^]a]' 'b';         differ '[^]a]' ']a';      match '[a-c]x' 'bx'
match '[a-]' '-';         match '[\.]' '\';          match '[[:digit:]_]' '_'; match '[^[:space:]]' 'x'
differ '[^[:space:]]' ' '; match '[[.-.]x]' '-';     match '[[=a=]]' 'a';      match '[[:alpha:][:digit:]]$' '7'
match '\<b' 'a b';        differ '\<b' 'ab';         match 'a\>' 'a b';        differ 'a\>' 'ab'
match 'a\b' 'a-';         match 'a\B' 'ab';          differ 'a\B' 'a b';       match '\w\W\w' 'a-b'
match 'a\sb' 'a b';       match 'a\Sb' 'axb';        match '\`a' 'a';          match "a\\'" 'a'
match '\(a*\)b\1$' 'aabaa'; differ '^\(a*\)b\1$' 'aaba'; match '(.)\1' 'xaay' -E; differ '(.)\1' 'xaya' -E
match '^(.*)\1$' 'abab' -E; match '\(a\)\(b\)\2\1' 'abba'; match '(a*)+b\1c' 'aabc' -E; match '(.)\1' 'aA' -Ei
match '((a)|b)*\2' 'aba' -E; match '(a)(b)(c)(d)(e)(f)(g)(h)(i)\9' 'abcdefghii' -E
match 'ABC' 'xabcx' -i;   match '[A-C]' 'b' -i;      differ '[^a]' 'A' -i;     match 'É' 'é' -i
match '^.$' 'é';          match '^.$' '🙂';          match '^[é🙂]$' '🙂';     differ '[^é]' 'é'
match '^[α-ω]+$' 'λογος' -E; match 'é{2}' 'éé' -E;   differ 'é{2}' 'é' -E;     match '^\w+$' 'straße' -E
differ '^.$' $'\xff';     match '[[:alpha:]]' 'é';   match 'a.c' 'a*c';        differ 'a.c' 'a*c' -F
match 'a|b' 'a|b' -F;     match 'ab' 'xABx' -Fi;     match $'a\nb' 'b';        match $'x\n(b)' 'b' -E
match 'b' 'a b c' -w;     differ 'b' 'abc' -w;       match 'b' 'abc b' -w;     differ 'b' '_b' -w
match 'a.*' 'a!' -w;      match 'foo|foobar' 'foobar' -Ew; match '' '' -w;     differ '' 'a' -w
match 'abc' 'abc' -x;     differ 'abc' 'abcd' -x;    match 'a|abc' 'abc' -Ex;  differ 'c' 'a c' -wx
spans 'a*' 'baaac' 'aaa,';           spans 'ab|abcd|bc' 'abcde' 'abcd,' -E;   spans 'x*' 'abc' ''
spans '(a|ab)(c|bcd)' 'abcd' 'abcd,' -E; spans '.' 'aé🙂' 'a,é,🙂,';           spans '^a' 'aaa' 'a,'
spans '\<.' 'ab cd' 'a,c,';          spans 'b' 'abc b' 'b,' -w;               spans '\(.\)\1*' 'aabccc' 'aa,b,ccc,'
spans 'foo' 'FooxfOO' 'Foo,fOO,' -i; spans 'a\{1,2\}' 'aaaaa' 'aa,aa,a,';     spans 'b*$' 'abb' 'bb,'
wrong '[a' 'Unmatched [, [^, [:, [., or [=';   wrong '\(a' 'Unmatched ( or \(';      wrong '(a' 'Unmatched ( or \(' -E
wrong 'a\)' 'Unmatched ) or \)';               wrong 'a)' 'Unmatched ) or \)' -E;    wrong '[b-a]' 'Invalid range end'
wrong 'a\{1' 'Unmatched \{';                   wrong 'a\{x\}' 'Invalid content of \{\}'; wrong 'a{2,1}' 'Invalid content of \{\}' -E
wrong '\1' 'Invalid back reference';           wrong '(a\1)' 'Invalid back reference' -E; wrong 'a\' 'Trailing backslash'
wrong '[[:foo:]]' 'Invalid character class name'; wrong 'a{99999}' 'Regular expression too big' -E
wrong '[:space:]' 'character class syntax is [[:space:]], not [:space:]'
# A pattern that a backtracker would take forever on.
match '^(a*)*(a*)*(a*)*$' "$(printf 'a%.0s' $(seq 3000))" -E
differ '^(a|aa)*$' "$(printf 'a%.0s' $(seq 3000))b" -E

# ---- output

printf 'one\ntwo\nthree\nfour\nfive\nsix\nseven\neight\nnine\nten\n' > n
printf 'alpha\nbeta\n' > f
printf 'one\nlast' > g
printf 'ab\0cd\nxy\n' > bin
printf 'caf\351 one\nplain one\n' > latin
: > empty
check '0|one' one n;                     check '1' zzz n;                    check '0|three|seven' -E 'ee|eve' n
check '0|1:one|9:nine' -nE '^(o|n)' n;   check '0|0:one|40:nine' -bE '^(o|n)' n;  check '0|41:ine' -bo ine n
check '0|4' -c e$ n;                     check '1|0' -c zzz n;               check '0|6' -vc e$ n
check '0|f:alpha' alpha f g;             check '0|alpha' -h alpha f g;       check '0|f:alpha' -H alpha f
check '0|f:1:0:alpha' -Hnb alpha f;      check '0|f0alpha' -HZ alpha f;      check '0|f:1|g:0' -c alpha f g
check '0|f' -l alpha f g;                check '0|g' -L alpha f g;           check '0|f0' -lZ a f
check '0|last' last g;                   check '0|one|last' '' g;            check '1' '' empty;   check '1' -v x empty
check '0|one|two' -m2 '' n;              check '0|2' -cm2 '' n;              check '1' -m0 '' n
check '0|one|two|three' -m1 -A2 one n;   check '0|one' -m1 -A2 -E 'one|two' n
check '0|two|three|four' -C1 three n;    check '0|two|three|four' -1 three n;  check '0|two|three' -B1 three n
check '0|one|two|--|five|six' -A1 -E 'one|five' n;       check '0|one|two|three|four' -A1 -E 'one|three' n
check '0|one|two|==|five|six' -A1 --group-separator='==' -E 'one|five' n
check '0|one|two|five|six' -A1 --no-group-separator -E 'one|five' n
check '0|2-two|3:three|4-four' -nC1 three n;             check '0|f-alpha|f:beta|--|g-one|g:last' -B1 -E 'beta|last' f g
check '0|one|--|three' -A0 -E 'one|three' n;             check '0|ten' -A5 ten n
check '0|ne|ne' -o ne n;                 check '0|0:one|40:nine' -b 'ne$' n; check '0|1:ne|42:ne' -ob ne n
check '0|1:o' -no o g;                   check '1' -o zzz n;                 check '0' -ov zzz n
check '0|^[01;31m^[Kon^[m^[Ke' --color=always on n
check '0|^[35m^[Kf^[m^[K^[36m^[K:^[m^[K^[32m^[K2^[m^[K^[36m^[K:^[m^[Kb^[01;31m^[Ket^[m^[Ka' --color=always -Hn et f
check '0|one' --color=auto one n
check '0' -q one n;                      check '0|grep: nope: No such file or directory' -q one nope n; check '2|one|grep: nope: No such file or directory' -h one nope n
check '2|one' -sh one nope n;            check '1' -q zzz n
check '0|grep: bin: binary file matches' ab bin;         check '0|ab0cd' -a ab bin;   check '1' -I ab bin;  check '0|1' -c ab bin
check '0|grep: bin: binary file matches' xy bin;         check '0|bin' -l ab bin;     check '0|ab0cd' --binary-files=text ab bin
check '0|plain one' plain latin;         check '0|grep: latin: binary file matches' one latin
printf 'a\nb\0c\0' > z
check '0|a|b0' -z b z;                   check '1' -z '^b' z;                check '0|a|b0' -z 'a.b' z;  check '0|c0' -zx c z

# ---- standard input

in=f check '0|alpha' al;                 in=f check '0|alpha' al -;          in=f check '0|(standard input):alpha' -H al
in=f check '0|me:alpha' -H --label=me al; in=f check '0|(standard input):alpha|f:alpha' al - f
in=f check '0|(standard input)' -l al
same "leaves a loop its input" "1 2 " "$(printf '1\nexit\n2\n' | while read -r l; do [ "$l" = exit ] || printf '%s ' "$l"; "$bin" -q x f; done)"
same "'exit' is a line" "exit" "$(printf 'a\nexit\n' | "$bin" exit)"
same "closed input" 2 "$("$bin" x <&- 2>/dev/null; echo $?)"
same "a pipe that closes" "y" "$(yes | head -n 200000 | "$bin" y | head -n 1)"
same "long lines" "3000001" "$({ head -c 3000000 /dev/zero | tr '\0' 'a'; echo b; } | "$bin" 'ab$' | tr -d '\n' | wc -c | tr -d ' ')"
seq 1 300000 > many
same "pieces of a long line" "2:b 3:c" "$({ head -c 5000000 /dev/zero | tr '\0' 'a'; printf '\nb\nc'; } > long; "$bin" -nE '^(b|c)' long | tr '\n' ' ' | sed 's/ $//')"
same "closes its files" "200" "$(mkdir fds; for i in $(seq 200); do seq 9 > "fds/$i"; done; ulimit -n 32; "$bin" -rlm1 5 fds | wc -l | tr -d ' ')"
same "a file named -" "-:q" "$(mkdir dash; echo q > dash/-; cd dash; echo q q | "$bin" -r q)"
same "pieces of a file" "1 299999:299999" "$("$bin" -nx 299999 many | sed 's/^/1 /')"
same "context across pieces" "$(seq 180000 180010)" "$("$bin" -C5 '^180005$' many)"
same "offsets across pieces" "$(($(seq 1 299999 | wc -c)))" "$("$bin" -bx 300000 many | cut -d: -f1)"
same "counts across pieces" "$(seq 1 300000 | awk '/7$/' | wc -l | tr -d ' ')" "$("$bin" -c '7$' many)"
same "own output" "grep: own: input file is also the output" "$(cat f > own; "$bin" a own 2>&1 >> own)"

# ---- patterns

printf 'al\nzz\n' > pats; printf '' > nopats
check '0|alpha' -f pats f;               check '1' -f nopats f;              check '0|alpha|beta' -vf nopats f
check '0|alpha|beta' -e al -e be f;      check '0|alpha|beta' -f pats -e be f;  check '0|alpha' -e alpha -- f
check '2|grep: none: No such file or directory' -f none f
in=pats check '0|alpha' -f - f;          check '1' -e -x f;                  check '0|alpha' -Fxf <(echo alpha) f

# ---- folders

mkdir -p d/sub/deep d/skip; echo hit > d/a.c; echo hit > d/b.h; echo hit > d/sub/c.c; echo hit > d/skip/d.c; echo hit > d/sub/deep/e.c
ln -s ../f d/link; ln -s ../d d/loop
tree() { same "$*" "$want" "$("$bin" "$@" 2>/dev/null | sort | tr '\n' ' ')"; }
want='d/a.c d/b.h d/skip/d.c d/sub/c.c d/sub/deep/e.c '  ; tree -rl hit d
want='d/a.c:hit d/b.h:hit '                              ; tree -r --include='[ab].*' hit d
want='d/a.c d/skip/d.c d/sub/c.c d/sub/deep/e.c '        ; tree -rl --include='*.c' hit d
want='d/a.c d/skip/d.c d/sub/c.c d/sub/deep/e.c '        ; tree -rl --exclude='*.h' hit d
want='d/a.c d/b.h d/sub/c.c d/sub/deep/e.c '             ; tree -rl --exclude-dir=skip hit d
want='d/a.c d/b.h d/skip/d.c '                           ; tree -rl --exclude-dir=s[u]b/ hit d
echo '*.c' > ex
want='d/b.h '                                            ; tree -rl --exclude-from=ex hit d
want=''                                                  ; tree -rl alpha d
want='d/link '                                           ; tree -Rl alpha d
want='hit '                                              ; tree -r hit d/a.c
want='hit '                                              ; tree -rh hit d/a.c
want='d/a.c d/b.h '                                      ; tree -l hit d/a.c d/b.h --include='?.?'
want='d/a.c '                                            ; tree -l hit d/a.c d/b.h --exclude='*.h'
same "-r without a folder" "a.c b.h " "$(cd d && "$bin" -rl --exclude-dir='s*' hit | sort | tr '\n' ' ')"
check '2|grep: d: Is a directory' hit d; check '1' -d skip hit d;            check '0|d/a.c:hit' hit d/a.c d -d skip
check '1|grep: d/loop: warning: recursive directory loop' -R --include=none hit d
if [ "$(id -u)" != 0 ]; then
  echo x > locked; chmod 000 locked
  check '2|grep: locked: Permission denied' x locked
fi

# ---- the command line

usage='|Usage: grep [OPTION]... PATTERNS [FILE]...|Try '"'grep --help' for more information."
check "2$usage";                         check "2$usage" -E
check "2|grep: invalid option -- 'k'$usage" -k x;        check "2|grep: option requires an argument -- 'e'$usage" -e
check "2|grep: unrecognized option '--nope'$usage" --nope x
check "2|grep: option '--no' is ambiguous; possibilities: '--no-ignore-case' '--no-messages' '--no-filename' '--no-group-separator'$usage" --no x
check "2|grep: option '--count' doesn't allow an argument$usage" --count=1 x
check "2|grep: option '--file' requires an argument$usage" --file
check '2|grep: x: invalid context length argument' -A x y;  check '2|grep: invalid max count' -m x y
check '2|grep: unknown binary-files type' --binary-files=x y;  check '2|grep: Perl matching is not supported' -P x f
check '0|alpha' --reg=al f;              check '0|1' --cou --regexp al f;    check '0|alpha' al f --exclude=zz --exclude-dir zz
check '0|alpha' f -e al;                 check '0|alpha' -E -F al f;         check '0|one' -x -e one n
check '0|2:beta' -vne al f;              check '0|al' -oeal f;               check '0|alpha' --ignore-case AL f
check '1' -i --no-ignore-case AL f;      check '0|alpha|beta' -5 al f;       check '0|one' -m-1 one n
check '0|grep (silica-examples) 1.0' -V
same "--help" "Usage: grep [OPTION]... PATTERNS [FILE]..." "$("$bin" --help | head -n 1)"

exit "$failed"
