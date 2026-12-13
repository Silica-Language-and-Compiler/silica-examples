#!/usr/bin/env bash
# CI check for complex-web-server. .github/scripts/run-examples.sh runs it from the repository root
# after `silica build general/complex-web-server`. Packs public/, starts the server and checks the static
# site (cache hits and misses, ETag and 304, HEAD, the site's 404 page, refused methods and paths),
# a file edited, added and removed while the server runs, coalesced reads, the JSON API over the
# in-memory database, and requests that arrive in pieces. Then it stops the server and removes the
# probe file it added to public/.
set -euo pipefail

port=8080
base="http://127.0.0.1:$port"
dir=general/complex-web-server
probe="$dir/public/ci-probe.txt"
log="$(mktemp)"
server=""

pack() { python3 "$dir/pack_public.py" > /dev/null; }

cleanup() {
  if [ -n "$server" ]; then
    pkill -P "$server" 2>/dev/null || true
    kill "$server" 2>/dev/null || true
  fi
  rm -f "$probe"
  pack || true
  echo "--- server output"
  cat "$log"
  rm -f "$log"
}
trap cleanup EXIT

fail() { echo "FAIL: $*" >&2; exit 1; }
expect() { [ "$1" = "$2" ] || fail "$3: expected '$2', got '$1'"; }
contains() { grep -qF -- "$2" <<< "$1" || fail "$3: no '$2' in: $1"; }
header() { grep -i "^$2:" <<< "$1" | head -n 1 | cut -d' ' -f2- | tr -d '\r'; }
status() { head -n 1 <<< "$1" | cut -d' ' -f2; }
# The manifest is trusted for one second; wait it out so the next request re-reads it.
settle() { sleep 1.3; }
stat_of() { curl -sS "$base/api/stats" | python3 -c "import json,sys; d=json.load(sys.stdin); print(d$1)"; }

rm -f "$probe"
pack

silica run "$dir" > "$log" 2>&1 &
server=$!
for _ in $(seq 1 90); do
  kill -0 "$server" 2>/dev/null || fail "the server exited before it listened"
  grep -q "listening on 127.0.0.1, port:$port" "$log" && break
  sleep 1
done
grep -q "listening on 127.0.0.1, port:$port" "$log" || fail "the server never listened on port $port"
grep -q "^site: 6 files in " "$log" || fail "the server did not report the 6 files of the site"

echo "--- static site"
r="$(curl -sS -i "$base/")"
expect "$(status "$r")" 200 "GET /"
expect "$(header "$r" X-Cache)" MISS "first GET / X-Cache"
contains "$r" "<title>Silica to-dos</title>" "GET / body"
etag="$(header "$r" ETag)"
[ -n "$etag" ] || fail "GET / has no ETag"
r="$(curl -sS -i "$base/index.html")"
expect "$(header "$r" X-Cache)" HIT "second request for the index X-Cache"
expect "$(header "$r" ETag)" "$etag" "the ETag of /index.html"
echo "GET / -> 200, MISS then HIT, ETag $etag"

cmp <(curl -sS "$base/app.js") "$dir/public/app.js" || fail "/app.js differs from public/app.js"
cmp <(curl -sS "$base/style.css") "$dir/public/style.css" || fail "/style.css differs from public/style.css"
expect "$(curl -sS -o /dev/null -w '%{content_type}' "$base/style.css")" "text/css; charset=utf-8" "content type of /style.css"
echo "/app.js and /style.css are byte-for-byte the files in public/"

contains "$(curl -sS "$base/docs/")" "<title>API · Silica to-dos</title>" "GET /docs/"
echo "GET /docs/ -> docs/index.html"

r="$(curl -sS -i -H "If-None-Match: $etag" "$base/")"
expect "$(status "$r")" 304 "GET / with If-None-Match"
expect "$(curl -sS -o /dev/null -w '%{size_download}' -H "If-None-Match: $etag" "$base/")" 0 "the body of a 304"
echo "If-None-Match: $etag -> 304, no body"

r="$(curl -sS -I "$base/about.html")"
expect "$(status "$r")" 200 "HEAD /about.html"
expect "$(header "$r" Content-Length)" "$(wc -c < "$dir/public/about.html" | tr -d ' ')" "Content-Length of HEAD /about.html"
echo "HEAD /about.html -> 200, Content-Length $(header "$r" Content-Length)"

r="$(curl -sS -i "$base/no/such/page")"
expect "$(status "$r")" 404 "GET /no/such/page"
contains "$r" "public/404.html" "the site's own 404 page"
expect "$(curl -sS -o /dev/null -w '%{http_code}' --path-as-is "$base/../pack_public.py")" 400 "a path with .."
expect "$(curl -sS -o /dev/null -w '%{http_code}' -X POST "$base/index.html")" 405 "POST to a page"
echo "missing page -> 404 (public/404.html), '..' -> 400, POST -> 405"

echo "--- files that change while the server runs"
echo "first version" > "$probe"
pack
settle
expect "$(curl -sS "$base/ci-probe.txt")" "first version" "a file added to public/"
echo "second version" > "$probe"
pack
settle
r="$(curl -sS -i "$base/ci-probe.txt")"
expect "$(tail -n 1 <<< "$r")" "second version" "the same file, edited"
expect "$(header "$r" X-Cache)" MISS "an edited file is read again"
rm -f "$probe"
pack
settle
expect "$(curl -sS -o /dev/null -w '%{http_code}' "$base/ci-probe.txt")" 404 "a file removed from public/"
grep -q "^site changed: 7 files" "$log" || fail "the server did not report the added file"
echo "added -> served, edited -> new content (MISS), removed -> 404"

echo "--- coalesced reads"
# Eight requests for a page nobody has read yet, sent at the same moment: they share one read
# from disk. (How many say COALESCED and how many HIT depends on timing; the read count does not.)
echo "coalescing probe $(date +%s)$RANDOM" > "$probe"
pack
settle
reads="$(stat_of "['site']['reads']")"
python3 -I - "$port" <<'EOF'
import socket, sys
port = int(sys.argv[1])
socks = [socket.create_connection(("127.0.0.1", port), timeout=10) for _ in range(8)]
for s in socks:
    s.sendall(b"GET /ci-probe.txt HTTP/1.1\r\nHost: ci\r\n\r\n")
for s in socks:
    data = b""
    while chunk := s.recv(65536):
        data += chunk
    head, _, body = data.decode().partition("\r\n\r\n")
    assert head.startswith("HTTP/1.1 200"), head
    assert body.startswith("coalescing probe"), body
    print([l for l in head.split("\r\n") if l.startswith("X-Cache")][0])
EOF
expect "$(stat_of "['site']['reads']")" "$((reads + 1))" "reads from disk for 8 simultaneous requests"
echo "8 simultaneous requests -> 1 read from disk"
rm -f "$probe"
pack

echo "--- API"
r="$(curl -sS "$base/api/todos")"
contains "$r" '{"id":1,"title":"Start the server","done":true}' "GET /api/todos"
expect "$(python3 -c 'import json,sys; print(len(json.loads(sys.argv[1])))' "$r")" 3 "seeded to-dos"
expect "$(header "$(curl -sS -i "$base/api/todos")" X-Cache)" HIT "the rendered list, asked again"

r="$(curl -sS -i -X POST --data 'Water the "plants"' "$base/api/todos")"
expect "$(status "$r")" 201 "POST /api/todos"
expect "$(header "$r" Location)" "/api/todos/4" "Location of the new to-do"
expect "$(tail -n 1 <<< "$r")" '{"id":4,"title":"Water the \"plants\"","done":false}' "the new to-do"
expect "$(header "$(curl -sS -i "$base/api/todos")" X-Cache)" MISS "the list after a write"
expect "$(curl -sS -X POST "$base/api/todos/4/toggle")" '{"id":4,"title":"Water the \"plants\"","done":true}' "toggle"
expect "$(curl -sS "$base/api/todos/4")" '{"id":4,"title":"Water the \"plants\"","done":true}' "GET /api/todos/4"
expect "$(curl -sS -o /dev/null -w '%{http_code}' -X DELETE "$base/api/todos/4")" 204 "DELETE /api/todos/4"
expect "$(curl -sS -o /dev/null -w '%{http_code}' -X DELETE "$base/api/todos/4")" 404 "DELETE it again"
expect "$(curl -sS -o /dev/null -w '%{http_code}' -X POST --data '   ' "$base/api/todos")" 400 "a blank title"
expect "$(curl -sS -o /dev/null -w '%{http_code}' -X PUT "$base/api/todos")" 405 "PUT /api/todos"
expect "$(curl -sS -o /dev/null -w '%{http_code}' "$base/api/nothing")" 404 "an unknown endpoint"
expect "$(stat_of "['db']['todos']")" 3 "to-dos in /api/stats"
expect "$(stat_of "['db']['writes']")" 3 "writes in /api/stats"
echo "create 201, toggle, get, delete 204 then 404, blank 400, PUT 405, stats"

echo "--- requests in pieces"
# Headers in two pieces, then a body that arrives after them: the server waits for both.
r="$( { printf 'GET /api/todos/1 HTTP/1.1\r\nHost: ci\r\n'; sleep 1; printf '\r\n'; sleep 2; } | nc -w 5 127.0.0.1 "$port" | tail -n 1)"
expect "$r" '{"id":1,"title":"Start the server","done":true}' "a request whose headers arrive in pieces"
r="$( { printf 'POST /api/todos HTTP/1.1\r\nHost: ci\r\nContent-Length: 11\r\n\r\nSlow'; sleep 1; printf ' client'; sleep 2; } | nc -w 5 127.0.0.1 "$port" | tail -n 1)"
expect "$r" '{"id":5,"title":"Slow client","done":false}' "a body that arrives after its headers"
expect "$(head -c 70000 /dev/zero | tr '\0' a | curl -sS -o /dev/null -w '%{http_code}' -X POST --data-binary @- "$base/api/todos")" 413 "a body over 64 KiB"
echo "split headers, late body, 413 for a large body"

echo "--- parallel"
pids=()
for i in 1 2 3 4 5 6 7 8; do
  curl -sS --max-time 10 -o "$log.p$i" "$base/about.html" & pids+=($!)
done
for i in 1 2 3 4 5 6 7 8; do
  wait "${pids[$((i - 1))]}" || fail "parallel request $i failed"
  cmp -s "$log.p$i" "$dir/public/about.html" || fail "parallel request $i got the wrong body"
  rm -f "$log.p$i"
done
echo "8 parallel requests -> /about.html"
