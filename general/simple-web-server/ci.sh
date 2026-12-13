#!/usr/bin/env bash
# CI check for simple-web-server. .github/scripts/run-examples.sh runs it from the repository root
# after `silica build general/simple-web-server`. Starts the server, waits for it to listen on port 5173,
# checks that requests (sequential, parallel, and one whose headers arrive in pieces) get the fixed
# response, then stops it.
set -euo pipefail

log="$(mktemp)"
silica run general/simple-web-server > "$log" 2>&1 &
server=$!
stop() {
  pkill -P "$server" 2>/dev/null || true
  kill "$server" 2>/dev/null || true
  echo "--- server output"
  cat "$log"
  rm -f "$log"
}
trap stop EXIT

for _ in $(seq 1 60); do
  kill -0 "$server" 2>/dev/null || { echo "the server exited before it answered" >&2; exit 1; }
  # Wait for the server's own "listening" line rather than probing the port: another program
  # (a Vite dev server, which also defaults to 5173) may answer on it before this one binds.
  grep -q "listening on 127.0.0.1, port:5173" "$log" && break
  sleep 1
done
grep -q "listening on 127.0.0.1, port:5173" "$log" || { echo "the server never started listening" >&2; exit 1; }

for path in / /some/other/path; do
  body="$(curl -sS --max-time 5 "http://127.0.0.1:5173$path")"
  echo "GET $path -> $body"
  [ "$body" = "Hello Web Server" ] || { echo "unexpected response to GET $path" >&2; exit 1; }
done

# The full response, headers included: a browser needs Content-Length and Connection: close.
headers="$(curl -sS -D - -o /dev/null --max-time 5 http://127.0.0.1:5173/)"
echo "$headers"
grep -qi '^Content-Length: 17' <<<"$headers" || { echo "missing Content-Length: 17" >&2; exit 1; }
grep -qi '^Connection: close' <<<"$headers" || { echo "missing Connection: close" >&2; exit 1; }

# Several connections at once.
pids=()
for i in 1 2 3 4 5 6 7 8; do
  curl -sS --max-time 5 -o "$log.p$i" "http://127.0.0.1:5173/p$i" & pids+=($!)
done
for i in 1 2 3 4 5 6 7 8; do
  wait "${pids[$((i - 1))]}" || { echo "parallel request $i failed" >&2; exit 1; }
  [ "$(cat "$log.p$i")" = "Hello Web Server" ] || { echo "unexpected response to parallel request $i" >&2; exit 1; }
  rm -f "$log.p$i"
done
echo "8 parallel requests -> Hello Web Server"

# A request whose headers arrive in two pieces, as a browser's may: the server must wait for the
# blank line that ends them before it answers.
split="$( { printf 'GET /split HTTP/1.1\r\nHost: localhost\r\n'; sleep 1; printf 'Accept: */*\r\n\r\n'; sleep 2; } | nc -w 5 127.0.0.1 5173 | tail -n 1)"
echo "split GET -> $split"
[ "$split" = "Hello Web Server" ] || { echo "unexpected response to a request sent in pieces" >&2; exit 1; }
