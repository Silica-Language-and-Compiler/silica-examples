#!/usr/bin/env bash
# CI check for unix/rm. .github/scripts/run-examples.sh runs it from the repository root after
# `silica build unix/rm`. Everything it removes is in a scratch folder of its own: it stops at
# once if it cannot make that folder or get into it. The refusal of "/" is checked without
# running rm on it, by asking rm_rules.silica directly.
set -uo pipefail

here="$PWD/unix/rm"
bin="$here/.silica-build/rm/rm"
work="$(mktemp -d "${TMPDIR:-/tmp}/silica-rm.XXXXXX")" || exit 1
[ -n "$work" ] && [ -d "$work" ] && cd "$work" || exit 1
work="$(pwd -P)"
case "$work" in */silica-rm.??????) ;; *) echo "unexpected scratch folder: $work" >&2; exit 1 ;; esac
trap 'cd / && chmod -R u+rwx "$work" 2>/dev/null; /bin/rm -rf "$work"' EXIT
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
# checked <input> <label> <expected status and output> <args...>: the output is stdout, sorted
# (folders are read in no particular order), then stderr.
checked() {
  local input="$1" label="$2" want="$3" status=0; shift 3
  printf "$input" | "$bin" "$@" > .out 2> .err || status=$?
  same "$label" "$want" "$status$(LC_ALL=C sort .out | sed 's/^/|/'; sed 's/^/|/' .err)"
}
check() { checked '' "$@"; }
left() { # left <label> <names...>: exactly these are in the scratch folder
  local label="$1"; shift
  same "$label, what is left" "$*" "$(ls | tr '\n' ' ' | sed 's/ $//')"
}
help="Try 'rm --help' for more information."
gone="No such file or directory"

# Files
touch -- -x a b c 'two words' 'é🙂'
check "one"                "0"                                                  a
check "missing"            "1|rm: cannot remove 'a': $gone"                     a
check "goes on"            "$(lines "1|removed 'b'" "|rm: cannot remove 'a': $gone")"  -v a b
check "-f missing"         "0"                                                  -f a a/b
check "empty name"         "1|rm: cannot remove '': $gone"                      ''
check "-f empty name"      "0"                                                  -f ''
check "spaces, UTF-8"      "$(lines "0|removed 'two words'" "|removed 'é🙂'")"  -v 'two words' 'é🙂'
check "-x"                 "$(lines "1|rm: invalid option -- 'x'" "|$help")"    -x
check "--"                 "0|removed '-x'"                                     -v -- -x
check "file/"              "1|rm: cannot remove 'c/': Not a directory"          c/
check "below a file"       "1|rm: cannot remove 'c/d': Not a directory"         c/d
left  "files" c
check "options last"       "0|removed 'c'"                                      c -v
mkfifo p; ln -s nowhere dangling
check "fifo and link"      "0"                                                  p dangling
touch many{1..200}
check "many"               "0"                                                  many*
left  "many"

# Folders
mkdir -p d/e
check "folder"             "1|rm: cannot remove 'd': Is a directory"            d
check "folder, -f"         "1|rm: cannot remove 'd': Is a directory"            -f d
check "-d, not empty"      "1|rm: cannot remove 'd': Directory not empty"       -d d
check "-d, empty"          "0|removed directory 'd/e'"                          -dv d/e
touch d/f d/.h; mkdir d/g; touch d/g/i
check "-rv"                "$(lines "0|removed 'd/.h'" "|removed 'd/f'" "|removed 'd/g/i'" "|removed directory 'd'" "|removed directory 'd/g'")" -rv d
mkdir -p d/e
check "-R d//"             "$(lines "0|removed directory 'd//'" "|removed directory 'd/e'")" -Rv d//
mkdir d; (cd d && touch f{1..1000})
check "a full folder"      "0"                                                  -r d
deep="$(printf 'd/%.0s' $(seq 400))"; mkdir -p "$deep"
(ulimit -S -n 64; "$bin" -r d); same "a deep folder" 0 $?
left  "folders"
# In a folder of their own, so that "." and ".." are ours whatever happens.
mkdir -p nest/in; cd nest/in || exit 1
mkdir d; touch d/f
check ".: no -r"           "1|rm: cannot remove '.': Is a directory"            .
for dot in . .. ./ ../ d/. d/.. d/../; do
  check "-r $dot"          "1|rm: refusing to remove '.' or '..' directory: skipping '$dot'" -rf "$dot"
done
check "-r missing"         "1|rm: cannot remove 'no': $gone"                    -r no
check "-rf missing"        "0"                                                  -rf no
check "one system"         "0"                                                  -r --one-file-system --preserve-root=all d
left  "dots"
cd "$work" || exit 1
/bin/rm -rf nest

# Links are removed, never followed.
mkdir -p keep/in t/u; touch keep/in/f
ln -s "$work/keep" link; ln -s "$work/keep" t/link; ln -s ../../keep t/u/root; ln -s t rel
check "link"               "0|removed 'link'"                                   -rv link
ln -s "$work/keep" link
check "link/"              "1|rm: cannot remove 'link/': Not a directory"       -r link/
check "link/, -f"          "1|rm: cannot remove 'link/': Not a directory"       -rf link/
check "links inside"       "$(lines "0|removed 'link'" "|removed 't/link'" "|removed 't/u/root'" "|removed directory 't'" "|removed directory 't/u'")" -rv t link
check "link to nothing"    "0"                                                  -r rel
same  "what links named"   "keep/in/f" "$(ls keep/in/f)"
/bin/rm -rf keep
# A link put in a folder's place while rm waits for an answer: the folder that was opened is
# the one that is emptied.
mkdir -p swap/sub keep; touch swap/sub/f keep/f
mkfifo answers
"$bin" -ri swap < answers > .out 2> .err &
pid=$!
exec 9> answers
n=0
until grep -q "descend into directory 'swap/sub'" .err || [ $n -gt 100 ]; do
  [ $n = 0 ] && printf 'y\n' >&9
  n=$((n + 1)); sleep 0.1
done
mv swap/sub moved; ln -s "$work/keep" swap/sub
printf 'y\ny\ny\nn\n' >&9; exec 9>&-
wait "$pid"
same "swapped for a link"  "keep/f swap/sub" "$(ls -d keep/f moved/f swap/sub 2>/dev/null | tr '\n' ' ' | sed 's/ $//')"
/bin/rm -rf keep moved swap answers
left "links"

# The root folder (see above)
mkdir root && cp "$here/rm_rules.silica" "$here/rm_options.silica" root/
cat > root/main.silica <<'S'
use rm_options;
use rm_rules;

fn show(a: atom) -> atom {
    sequence proc[device_io]
        o: atom <- println(case a of { :root -> "root"; :enter -> "enter"; :dots -> "dots"; :is_folder -> "folder"; _: atom -> "other" })
    produces
        pure o
    end
}

fn args(a: string, b: string) -> List[string, mem(normal)] {
    sequence proc[mem(normal)]
        xs: List[string, mem(normal)] <- [a, b]
    produces
        pure xs
    end
}

fn try(a: string, path: string, id: string) -> atom {
    show(rm_rules@operand(OPTS, path, :folder, id, "1:2"))
}

fn main() -> int64 {
    _a: atom <- try("-rf", "/", "1:2");
    _b: atom <- try("-rf", "///", "1:2");
    _c: atom <- try("-d", "/", "1:2");
    _d: atom <- try("-rf", "/", "");
    _e: atom <- try("-rf", "some/where", "1:2");
    _f: atom <- try("--preserve-root", "/", "1:2");
    _g: atom <- try("-r", "/..", "1:2");
    _h: atom <- try("-rf", "some/where", "1:3");
    _i: atom <- try("--no-preserve-root", "/", "1:2");
    0
}
S
sed -i.bak 's/OPTS/rm_options@parse(args(a, a)).opts/' root/main.silica && /bin/rm root/main.silica.bak
same "root" "root root root root root folder dots enter folder" "$(silica run root 2>.err | tr '\n' ' ' | sed 's/ $//')"
/bin/rm -rf root

# Questions
touch a b; mkdir d; touch d/f
check "-i, no answer"      "0|rm: remove regular empty file 'a'? "              -i a
checked 'n\ny\n' "-i"      "$(lines "0|removed 'b'" "|rm: remove regular empty file 'a'? rm: remove regular empty file 'b'? ")" -iv a b
checked 'yes\n'  "yes"     "0|rm: remove regular empty file 'a'? "              -i a
echo text > a; ln -s a l; mkfifo p
checked 'Y\ny\ny\n' "kinds" "0|rm: remove regular file 'a'? rm: remove symbolic link 'l'? rm: remove fifo 'p'? " -i a l p
check "-i folder"          "1|rm: cannot remove 'd': Is a directory"            -i d
checked 'n\n' "-ri, no"    "0|rm: descend into directory 'd'? "                 -ri d
checked 'y\nn\n' "-ri, keep one" "0|rm: descend into directory 'd'? rm: remove regular empty file 'd/f'? " -ri d
checked 'y\ny\ny\n' "-ri"  "0|rm: descend into directory 'd'? rm: remove regular empty file 'd/f'? rm: remove directory 'd'? " -ri d
mkdir d; checked 'y\n' "-ri, empty" "0|rm: remove directory 'd'? "              -ri d
mkdir d; checked 'y\n' "-di" "0|rm: remove directory 'd'? "                     -di d
touch a b c d
check "-I, three"          "0"                                                  -I a b c
touch a b c
check "-I, four, no"       "0|rm: remove 4 arguments? "                         -I a b c d
check "-I -r, no"          "0|rm: remove 1 argument recursively? "              -rI a
checked 'y\n' "-I, four"   "0|rm: remove 4 arguments? "                         -I a b c d
touch a; check "-i -f"     "0"                                                  -if a
touch a; check "-f -i"     "0|rm: remove regular empty file 'a'? "              -fi a
check "-i --inter=never"   "0"                                                  -i --inter=never a
touch a; check "--interactive" "0|rm: remove regular empty file 'a'? "          --interactive a
check "--interactive=y"    "0|rm: remove regular empty file 'a'? "              --interactive=y a
check "--interactive=no"   "0"                                                  --interactive=no a
touch a b c d; check "--interactive=once" "0|rm: remove 4 arguments? "          --interactive=once a b c d
printf 'y\nrest\n' > in; { "$bin" -i a 2>/dev/null; cat > rest; } < in
same  "takes one line"     "rest" "$(cat rest)"
/bin/rm -f ./*
if [ "$(id -u)" != 0 ]; then
  touch a; chmod 444 a
  checked 'n\n' "write-protected" "0|rm: remove write-protected regular empty file 'a'? " ---presume-input-tty a
  check "write-protected, -f" "0"                                               ---presume-input-tty -f a
  touch a; chmod 444 a
  check "write-protected, no terminal" "0"                                      a
  mkdir d; touch d/f; chmod 555 d
  check "no permission"    "1|rm: cannot remove 'd/f': Permission denied"       -rf d
  checked 'y\ny\n' "write-protected folder" "$(lines "1|rm: descend into write-protected directory 'd'? rm: cannot remove 'd/f': Permission denied")" ---presume-input-tty -r d
  chmod 0 d
  check "unreadable"       "1|rm: cannot remove 'd': Permission denied"         -rf d
  chmod 755 d; /bin/rm -rf d; mkdir d; chmod 0 d
  check "unreadable, empty" "0"                                                 -rf d
fi
left "questions"

# Standard input belongs to the caller's loop, and waiting costs no processor time.
touch a b exit
printf 'a\nexit\nb\n' | while read -r f; do "$bin" "$f"; done
left "loop"
for i in $(seq 100); do touch a; "$bin" a || echo "run $i failed"; done
left "a hundred runs"
touch a; mkfifo hold
"$bin" -i a < hold 2>/dev/null &
pid=$!
exec 9> hold; sleep 2
used="$(ps -o time= -p "$pid" | tr -d ' ')"
printf 'y\n' >&9; exec 9>&-; wait "$pid"
case "$used" in 0:00.*|00:00:00) used=idle ;; esac
same "waits without spinning" idle "$used"
/bin/rm -f hold

# The command line
check "nothing"            "$(lines "1|rm: missing operand" "|$help")"
check "nothing, -r"        "$(lines "1|rm: missing operand" "|$help")"          -r
check "nothing, -f"        "0"                                                  -f
check "bad long option"    "$(lines "1|rm: unrecognized option '--nope=1'" "|$help")" --nope=1
check "ambiguous"          "$(lines "1|rm: option '--ver' is ambiguous; possibilities: '--verbose' '--version'" "|$help")" --ver
check "--force=x"          "$(lines "1|rm: option '--force' doesn't allow an argument" "|$help")" --force=x
check "bad --interactive"  "$(lines "1|rm: invalid argument 'x' for '--interactive'" "|Valid arguments are:" "|  - 'never', 'no', 'none'" "|  - 'once'" "|  - 'always', 'yes'" "|$help")" --interactive=x
check "bad --preserve-root" "1|rm: unrecognized --preserve-root argument: 'x'"  --preserve-root=x
check "shortened"          "1|rm: you may not abbreviate the --no-preserve-root option" --no-p a
mkdir d; check "long"      "0|removed directory 'd'"                            --rec --verb --forc d
same  "--help"             "Usage: rm [OPTION]... [FILE]..."  "$("$bin" --help | head -1)"
same  "--version"          "rm (silica-examples) 1.0"         "$("$bin" --version)"

exit "$failed"
