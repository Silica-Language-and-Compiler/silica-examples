# complex-web-server

A web server in Silica that does more than answer one fixed response. It serves a static site from `public/`, reading each file from disk when a request first needs it. It keeps pages in an LRU cache with ETags and `304 Not Modified`. It also serves a JSON API over an in-memory database. The site is a small to-do app that runs in the browser and calls that API.

It listens on `127.0.0.1:8080`.

## What it shows

- **Reading files chosen at run time.** Silica has no file API. A program reads bytes through a `(:store)` storage carrier on a `.sildat` backing. Other examples declare their backings with `carried_on` at compile time. Here, the `files` actor starts a carrier for whichever file a request needs. It uses `spawn_dangerous` with the carrier's initial state, and the backing's path is one field of that state.
- **A cache in an actor.** Pages are kept most recently used first, up to 16 pages and 256 KiB. Requests for a page that is already being read wait for that read (**request coalescing**). Each page carries an `ETag`, so a browser revalidates with `If-None-Match` and gets `304 Not Modified`.
- **A site that changes while the server runs.** The manifest of `public/` is re-read when a request finds it more than a second old. A cached page whose file changed is dropped, so an edit shows on the next reload. An idle server reads nothing.
- **An in-memory database** behind `/api/todos`. One actor owns the table, so writes are applied one message at a time with no locks. It also caches the rendered JSON of the list until the next write.
- **HTTP/1.1 parsing**: a request is collected until its headers end and its `Content-Length` body has arrived, however many TCP segments it comes in. Responses get the right status, `Content-Type`, `Content-Length`, `Allow` and `Location` headers. Over-large requests get 413.
- **One actor per concern**, as in [`simple-web-server`](../simple-web-server) and [`kv-server`](../kv-server), split over several modules (as in [`stock-exchange`](../stock-exchange)).

## Run it

From the `silica-examples` root, pack the site, then start the server:

```console
$ python3 general/complex-web-server/pack_public.py
packed 6 files from general/complex-web-server/public into general/complex-web-server/__ignore__site
  /404.html                    581 bytes  9670f7aeece96684  text/html; charset=utf-8
  /about.html                 1379 bytes  efefcb143c8935bc  text/html; charset=utf-8
  ...
$ silica run general/complex-web-server
site: 6 files in general/complex-web-server/__ignore__site/
complex-web-server listening on 127.0.0.1, port:8080
```

Open <http://localhost:8080> in a browser. Each request prints one access-log line with its status, how it was answered and how long it took:

```text
200 GET /  (miss)  960 us
200 GET /style.css  (miss)  1151 us
200 GET /app.js  (miss)  1412 us
200 GET /api/todos  (api, list cache miss)  73 us
200 GET /api/stats  (api)  59 us
304 GET /  (not modified)  39 us
200 GET /about.html  (hit)  40 us
```

The runtime also prints `[silica] root actor exited (no supervisor)` to standard error when connections and reads end. Each connection is a carrier and a session, and each read from disk is a carrier and a loader. They all end normally, so the lines are expected.

(`silica run .` from inside this folder also works; the server then finds the site in `__ignore__site/`.)

### Edit the site while it runs

In a third terminal, keep the site packed as you edit:

```console
$ python3 general/complex-web-server/pack_public.py --watch
```

Change `public/index.html` and reload the browser: the server prints `site changed: 6 files` and serves the new page. New files are served at their path, and deleted ones answer 404. Without `--watch`, run `pack_public.py` again after each change.

### Use the API from the command line

```console
$ curl -s localhost:8080/api/todos
[{"id":3,"title":"Edit public/index.html and reload the page","done":false},...]
$ curl -s -X POST --data 'Water the plants' localhost:8080/api/todos
{"id":4,"title":"Water the plants","done":false}
$ curl -s -X POST localhost:8080/api/todos/4/toggle
{"id":4,"title":"Water the plants","done":true}
$ curl -s -o /dev/null -w '%{http_code}\n' -X DELETE localhost:8080/api/todos/4
204
$ curl -s localhost:8080/api/stats
{"uptime_ms":41210,"cache":{"pages":6,"bytes":10512,"hits":14,"misses":6,...},"site":{...},"db":{...}}
```

| Request | Answer |
| ------- | ------ |
| `GET /api/todos` | 200, the list, newest first (`X-Cache` says whether the rendered list was reused) |
| `POST /api/todos` | 201 and the new item, with `Location`. The body is the title as plain text, 1 to 200 bytes; otherwise 400 |
| `GET /api/todos/<id>` | 200 and the item, or 404 |
| `POST /api/todos/<id>/toggle` | 200 and the item, or 404 |
| `DELETE /api/todos/<id>` | 204, or 404 |
| `GET /api/stats` | 200: cache, site and database counters |
| any other path | a file from `public/`: 200, 304 with a matching `If-None-Match`, or 404 with `public/404.html` |

Static files answer `GET` and `HEAD`; other methods get 405. A path ending in `/` means the `index.html` in that folder.

And the cache headers:

```console
$ curl -si localhost:8080/about.html | grep -i 'etag\|x-cache'
ETag: "efefcb143c8935bc"
X-Cache: MISS
$ curl -si localhost:8080/about.html | grep -i 'x-cache'
X-Cache: HIT
$ curl -si -H 'If-None-Match: "efefcb143c8935bc"' localhost:8080/about.html | head -1
HTTP/1.1 304 Not Modified
```

## How it works

```text
             ┌────────┐ accepted fd ┌─────────┐  (:page, ...)   ┌───────┐  start_read  ┌────────┐
 browser ───▶│ server │────────────▶│ session │────────────────▶│ files │─────────────▶│ loader │──▶ (:store) carrier
             └────────┘   spawns    └─────────┘◀── (:respond) ──└───────┘◀─(:loaded)───└────────┘    on <etag>.sildat
                                         │  ▲                       ▲
                                (:api, …)│  │(:respond)             │ (:stats, …)
                                         ▼  │                       │
                                        ┌──────┐────────────────────┘
                                        │  db  │  the to-do table (in memory)
                                        └──────┘
```

| File | What it holds |
| ---- | ------------- |
| `dangerous_complex_web_server.silica` | The actors: `server`, `session`, `files`, `loader`, `db` and `main` |
| `http.silica` | When a request is complete, its method, path, headers and body; building responses |
| `site.silica` | The manifest, the page cache (LRU, by etag), the requests waiting on reads and those held for a manifest re-read |
| `todos.silica` | The in-memory to-do table and its JSON |
| `text.silica` | Byte-level string helpers: search, slice, numbers to text and back, trimming, JSON and HTML escaping |
| `pack_public.py` | Packs `public/` into backings and a manifest; `--watch` repacks on every change |
| `public/` | The site: the to-do app (`index.html`, `app.js`, `style.css`), `about.html`, `docs/index.html` and `404.html` |

1. **Packing.** `pack_public.py` turns each file in `public/` into one storage log, `__ignore__site/<etag>.sildat`. The etag is the first 16 hex digits of the SHA-256 of the file, and the file's bytes are stored as strings of up to 3000 bytes. It also writes `manifest.sildat`, one line per file: `<url-path> <etag> <capacity> <size> <content-type>`. Every backing is written to a temporary name and renamed into place, so the server never reads a half-written file. A new version of a page is a new backing.
2. **Starting.** `main` starts the TCP listener carrier, then the `files`, `db` and `server` actors. `files` reads the manifest first, falling back to the project-folder path when the program runs inside it. Only then does it open the listener.
3. **A request.** For each connection, `server` starts a connection carrier and a `session`. The session collects bytes until `http@request_state` says the request is complete. It sends `/api/...` requests to `db` and the rest to `files`, and prints the access-log line when the response comes back.
4. **A page.** If the manifest is more than a second old, `files` holds the request and starts a read of the manifest. When the manifest arrives, every held request is served from it. A path the manifest doesn't list gets the site's `404.html`, so a request for any other path never reaches the disk. That matters, because a backing is opened with `O_CREAT`. A listed page is answered with a 304 if the etag matches, from the cache if the page is there, or after a read from disk.
5. **A read.** `files` starts a backing carrier on `<etag>.sildat` and a `loader` that owns it. The loader replays the records, unframes and **decodes** each one (bytes read from storage are untrusted until `decode` re-creates the value) and joins the chunks. It sends `(:loaded, etag, content)` to `files` and closes the carrier. `files` answers every request waiting for that etag, puts the page at the front of the cache and cuts the cache back to its limits.
6. **The database.** `db` keeps the to-dos as a list in its state. A write changes the list and clears the rendered JSON. The next `GET /api/todos` renders the list again and keeps the result. For `/api/stats`, `db` adds its counters and passes the request to `files`, which adds the cache and site counters and answers.

The module's name starts with `dangerous_` because it starts TCP and `(:backing)` carriers, which are dangerous actors over FFI wrappers. See the dangerous FFI security model in the Silica repository.

## Notes

- Every response closes its connection (`Connection: close`). There is no keep-alive and no chunked encoding.
- Only UTF-8 text files are served: `.html`, `.css`, `.js`, `.json`, `.svg`, `.txt`, `.md` and `.xml`. `pack_public.py` skips anything else and says so.
- The to-dos live in memory and reset when the server restarts. [`kv-server`](../kv-server) shows how to keep data across restarts with a `(:store)` log.
- A file larger than the whole cache (256 KiB) is served but not cached.
- Plain HTTP with no TLS and no authentication, reachable only from this machine. To accept connections from other machines, change `listen_address()` to `"listen:any:8080"`.
- If the server prints `listener down`, something else already listens on port 8080.
