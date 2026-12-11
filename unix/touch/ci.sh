#!/usr/bin/env bash
# CI check for unix/touch. .github/scripts/run-examples.sh runs it from the repository root after
# `silica build unix/touch`. It touches files in a scratch folder and checks their times, the
# messages and the exit statuses. The expected times are written out, in seconds from 1970.
set -uo pipefail

bin="$PWD/unix/touch/.silica-build/touch/touch"
work="$(mktemp -d "${TMPDIR:-/tmp}/silica-touch.XXXXXX")"
trap 'chmod -R u+rwx "$work"; rm -rf "$work"' EXIT
cd "$work" || exit 1
umask 022
# New York, written so that no time zone database is needed.
export LC_ALL=C TZ='EST5EDT,M3.2.0,M11.1.0'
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
  "$bin" "$@" > .out 2> .err < /dev/null || status=$?
  same "$label" "$want" "$status$(sed 's/^/|/' .out .err)"
}
case "$(uname)" in
  Darwin)
    times() { /usr/bin/stat -f '%a %m' "$1"; }        # access and modification, of a link itself
    fine() { /usr/bin/stat -f '%Fa %Fm' "$1"; }       # to the nanosecond
    mode() { /usr/bin/stat -f '%Lp' "$1"; } ;;
  *)
    times() { stat -c '%X %Y' "$1"; }
    fine() { stat -c '%.9X %.9Y' "$1"; }
    mode() { stat -c '%a' "$1"; } ;;
esac
# recent <label> <file> [which]: both its times, or only one, are now, give or take.
recent() {
  local now t
  now="$(date +%s)"
  for t in $(times "$2" | cut -d' ' -f"${3:-1,2}"); do
    if [ $((now - t)) -gt 30 ] || [ $((t - now)) -gt 30 ]; then same "$1" "about $now" "$t"; return; fi
  done
  echo "ok    $1"
}
old() { "$bin" -d @1000000000 "$@"; }
# date_is <-d argument> <seconds>, and stamp_is the same for -t
date_is() { "$bin" -d "$1" at; same "-d '$1'" "0 $2 $2" "$? $(times at)"; }
stamp_is() { "$bin" -t "$1" at; same "-t $1" "0 $2 $2" "$? $(times at)"; }
bad_date() { check "-d '$1' refused" "1|touch: invalid date format '$1'" -d "$1" never; }
bad_stamp() { check "-t '$1' refused" "1|touch: invalid date format '$1'" -t "$1" never; }
help="|Try 'touch --help' for more information."

# Making files
check  "a new file"            "0"  new
recent "is of now"             new
same   "its size and mode"     "0 644"  "$(wc -c < new | tr -d ' ') $(mode new)"
(umask 077; "$bin" private); same "umask" 600 "$(mode private)"
check  "several, odd names"    "0"  'two words' 'é🙂' -- -dash
same   "are there"             "yes"  "$([ -f 'two words' ] && [ -f 'é🙂' ] && [ -f ./-dash ] && echo yes)"
check  "-c"                    "0"  -c none
check  "--no-create"           "0"  --no-create none
check  "-h makes nothing"      "1|touch: setting times of 'none': No such file or directory"  -h none
check  "-ch"                   "0"  -ch none
same   "no file"               "no"  "$([ -e none ] && echo yes || echo no)"
check  "no folder"             "1|touch: cannot touch 'none/x': No such file or directory"  none/x
check  "below a file"          "1|touch: cannot touch 'new/x': Not a directory"  new/x
check  "below a file, -c"      "1|touch: setting times of 'new/x': Not a directory"  -c new/x
check  "empty name"            "1|touch: cannot touch '': No such file or directory"  ""
check  "goes on"               "1|touch: cannot touch 'none/x': No such file or directory"  none/x after
same   "to the next"           "yes"  "$([ -f after ] && echo yes)"
check  "-d makes files"        "0"  -d @5 dated
same   "with that time"        "5 5"  "$(times dated)"
check  "-a -d makes files"     "0"  -a -d @6 dated_a
same   "access only"           "6"  "$(times dated_a | cut -d' ' -f1)"
recent "modified now"          dated_a 2

# Files that are there
printf 'kept\n' > full; old full
same   "to the second"         "1000000000 1000000000"  "$(times full)"
check  "touch"                 "0"  full
recent "now"                   full
same   "contents are kept"     "kept"  "$(cat full)"
old full; "$bin" -a full
recent "-a: access"            full 1
same   "-a: not modified"      "1000000000"  "$(times full | cut -d' ' -f2)"
old full; "$bin" -m full
recent "-m: modified"          full 2
same   "-m: not access"        "1000000000"  "$(times full | cut -d' ' -f1)"
"$bin" -d @1.25 full; "$bin" -a -d @7 full; same "-a -d leaves the other" "7.000000000 1.250000000" "$(fine full)"
"$bin" -d @1.25 full; "$bin" -m -d @7 full; same "-m -d leaves the other" "1.250000000 7.000000000" "$(fine full)"
"$bin" -am -d @8 full;                   same "-am is both"   "8 8"  "$(times full)"
"$bin" -f -d @9 full;                    same "-f"            "9 9"  "$(times full)"
for w in access atime use ac u; do "$bin" -d @1 full; "$bin" --time=$w -d @2 full; same "--time=$w" "2 1" "$(times full)"; done
for w in modify mtime m; do "$bin" -d @1 full; "$bin" --time $w -d @2 full; same "--time $w" "1 2" "$(times full)"; done
"$bin" -d @1 full; "$bin" --time=use --time=modify -d @2 full; same "--time twice" "2 2" "$(times full)"
mkdir dir; old dir;                      same "a folder"      "1000000000 1000000000" "$(times dir)"
mkfifo fifo; check "a fifo is not waited on" "0" fifo
old fifo;                                same "a fifo's time" "1000000000 1000000000" "$(times fifo)"
check "standard output" "0" -
"$bin" -d @3 - > to;                     same "- -d"          "3 3" "$(times to)"
same "- makes no file" "no" "$([ -e ./- ] && echo yes || echo no)"

# Links
: > target; old target; ln -s target link; ln -s made_by_link dangling
"$bin" -d @11 link;                      same "a link is followed"  "11 11" "$(times target)"
"$bin" -h -d @12 link;                   same "-h"                  "12 12 11 11" "$(times link) $(times target)"
"$bin" --no-dereference -m -d @13 link;  same "-h -m"               "13 11 11" "$(times link | cut -d' ' -f2) $(times target)"
check "a dangling link" "0" dangling;    same "leads to a new file" "yes" "$([ -f made_by_link ] && echo yes)"

# -r
"$bin" -a -d @21.5 ref; "$bin" -m -d @22.123456789 ref
"$bin" -r ref full;                      same "-r"                  "21.500000000 22.123456789" "$(fine full)"
"$bin" -d @1 full; "$bin" -m --reference=ref full; same "-m --reference" "1.000000000 22.123456789" "$(fine full)"
"$bin" -r ref -d '+1 hour' full;         same "-r and -d"           "3621.500000000 3622.123456789" "$(fine full)"
"$bin" -r ref -d '1 day' full;           same "-r and -d, days"     "86421.500000000 86422.123456789" "$(fine full)"
"$bin" -h -r link full;                  same "-r link, -h"         "13" "$(times full | cut -d' ' -f2)"
check "-r nothing" "1|touch: failed to get attributes of 'none': No such file or directory" -r none full

# -t: local time
stamp_is 202601020304.05 1767341045      # winter, 5 hours from UTC
stamp_is 202607020304    1782975840      # summer, 4 hours
stamp_is 0001010000      946702800       # a year of 2000
stamp_is 6901010000      -31518000       # 1969
stamp_is 6812312359      3124241940      # 2068
stamp_is 202601010000.60 1767243660
stamp_is 202402290000    1709182800
"$bin" -t 03040506 at; "$bin" -t "$(date +%Y)03040506" at2; same "-t with no year" "$(times at2)" "$(times at)"
for s in '' 1 202613010000 202602300000 202502290000 202601012400 202601010060 202601010000.61 202601010000.5 2026010100001 x; do bad_stamp "$s"; done
bad_stamp 202603080230                   # an hour that the clocks skip
stamp_is 202603080159.59 1772953199
stamp_is 202603080300    1772953200
stamp_is 202611010130    1793511000      # an hour that comes twice: the first
stamp_is 202611010200    1793516400

# -d
date_is '2026-01-02T03:04:05Z'           1767323045
date_is '2026-01-02T03:04:05+05:30'      1767303245
date_is '2026-01-02 03:04:05 -0800'      1767351845
date_is '2026-01-02 03:04 utc'           1767323040
date_is '20260102 03:04Z'                1767323040
date_is '2026-01-02t03:04:05'            1767341045
date_is '2026-07-02 3:04'                1782975840
date_is '2026/07/02'                     1782964800
date_is '03:04 2026-07-02'               1782975840
date_is '  2026-07-02  03:04  '          1782975840
date_is '1969-12-31T23:59:59Z'           -1
date_is '@0'                             0
date_is '@-5'                            -5
date_is '@1700000000'                    1700000000
date_is '2026-01-31 +1 month'            1772514000   # March 3
date_is '2024-02-29 1 year ago'          1677646800   # March 1
date_is '2026-01-01 next day'            1767330000
date_is '2026-01-01 1 week 2 days ago'   1767675600
date_is '2026-03-07 12:00 +1 day'        1772985600   # 23 hours: the clocks go forward
date_is '2026-03-07 12:00 +24 hours'     1772989200
date_is '2026-01-02 03:04Z -90 seconds'  1767322950
date_is '2026-01-02 03:04Z yesterday'    1767236640
"$bin" -d '2026-01-02T03:04:05.25Z' at;  same "-d with a fraction" "1767323045.250000000 1767323045.250000000" "$(fine at)"
"$bin" -d '2026-01-02T03:04:05,1234567899Z' at; same "-d with a long one" "1767323045.123456789 1767323045.123456789" "$(fine at)"
"$bin" -d '@-1.5' at;                    same "-d @-1.5"  "-2" "$(times at | cut -d' ' -f1)"
"$bin" -d now at;                        recent "-d now" at
"$bin" -d today at;                      recent "-d today" at
"$bin" -d '1 hour ago 60 min' at;        recent "-d '1 hour ago 60 min'" at
now="$(date +%s)"; "$bin" -d '2 HOURS AGO' at; t="$(times at | cut -d' ' -f2)"
same "-d '2 HOURS AGO'" yes "$([ $((now - 7200 - t)) -lt 30 ] && [ $((t - now + 7200)) -lt 30 ] && echo yes)"
"$bin" -d '' at; "$bin" -d 00:00 at2;    same "-d '' is midnight" "$(times at2)" "$(times at)"
for s in x 'friday' '2026-02-29' '2026-13-01' '2026-01-01 24:00' '2026-01-01 10:60' '10:00pm' '1/2/2026' 'Jan 2 2026' \
  '@' '@1x' '@1 day' '@99999999999' '2026-01-01 2026-01-02' '10:00 11:00' '10:00Z Z' '+05:00' '5' '5 apples' 'next' \
  '2026-01-01T' '2026-03-08 02:30' '9999-01-01' 'now; rm'; do bad_date "$s"; done
same "nothing was made" "no" "$([ -e never ] && echo yes || echo no)"

# Permission
if [ "$(id -u)" != 0 ]; then
  : > locked; chmod 400 locked; mkdir ro; : > ro/in; chmod 555 ro
  check "the owner may"        "0"  locked
  check "a folder one may not write to" "1|touch: cannot touch 'ro/x': Permission denied"  ro/x
  check "a file in it"         "0"  ro/in
  check "another's file"       "1|touch: cannot touch '/etc/passwd': Permission denied"  /etc/passwd
  check "another's folder"     "1|touch: setting times of '/etc': Permission denied"  /etc
fi

# The command line
check "no file"                "$(lines "1|touch: missing file operand" "$help")"
check "only options"           "$(lines "1|touch: missing file operand" "$help")"  -a -d now
check "unknown letter"         "$(lines "1|touch: invalid option -- 'x'" "$help")"  -ax f
check "unknown option"         "$(lines "1|touch: unrecognized option '--nope'" "$help")"  --nope f
check "ambiguous"              "$(lines "1|touch: option '--no' is ambiguous; possibilities: '--no-create' '--no-dereference'" "$help")"  --no f
check "-d without one"         "$(lines "1|touch: option requires an argument -- 'd'" "$help")"  f -d
check "--date without one"     "$(lines "1|touch: option '--date' requires an argument" "$help")"  f --date
check "--help=x"               "$(lines "1|touch: option '--help' doesn't allow an argument" "$help")"  --help=x
check "-t and -d"              "$(lines "1|touch: cannot specify times from more than one source" "$help")"  -t 202601010000 -d now f
check "-t and -r"              "$(lines "1|touch: cannot specify times from more than one source" "$help")"  -t 202601010000 -r full f
check "--time=x"               "$(lines "1|touch: invalid argument 'x' for '--time'" "|Valid arguments are:" "|  - 'atime', 'access', 'use'" "|  - 'mtime', 'modify'" "$help")"  --time=x f
check "grouped"                "0"  -cmd @31 full
same  "does all of it"         "31"  "$(times full | cut -d' ' -f2)"
check "shortened"              "0"  --da=@32 full
same  "is understood"          "32 32"  "$(times full)"
check "--version"              "0|touch (silica-examples) 1.0"  --version
same  "--help"                 "Usage: touch [OPTION]... FILE..."  "$("$bin" --help < /dev/null | head -n 1)"
printf 'l1\nl2\n' > list; while read -r f; do "$bin" "$f"; done < list
same  "leaves standard input"  "yes"  "$([ -f l1 ] && [ -f l2 ] && echo yes)"

exit $failed
