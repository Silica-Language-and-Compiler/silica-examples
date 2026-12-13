# simple-web-server

A minimal HTTP server in Silica. It listens on `127.0.0.1:5173` and answers every request with `Hello Web Server`.

```console
$ silica run general/simple-web-server
    Building libsilica_sockets.a
   Compiling simple-web-server (3 modules) with silica-999921-macos-applesilicon
  Assembling simple-web-server
     Linking simple-web-server
    Finished general/simple-web-server/.silica-build/simple-web-server/simple-web-server
     Running general/simple-web-server/.silica-build/simple-web-server/simple-web-server
Hello Web Server listening on 127.0.0.1, port:5173
```

In another terminal:

```console
$ curl http://localhost:5173
Hello Web Server
```

Stop it with Ctrl-C.

The server uses the standard library's TCP carrier. The `silica` CLI downloads the standard library on first use, then builds the C socket wrappers (`libsilica_sockets.a`) into `.silica-build/`, so there is nothing to set up. To build against a local Silica checkout instead, set `SILICA_STDLIB=<checkout>/compiler/stdlib`.

## How it works

`dangerous_web_server.silica` uses the standard library's `(:tcp)` carrier (`dangerous_tcp_carrier`). The carrier is a dangerous actor over the C socket wrappers in `compiler/stdlib/net/silica_sockets.c`.

1. `main` spawns a carrier and opens it with `"listen:5173"`. The listener binds loopback only.
2. For each connection, the listener sends `(:accepted, fd, peer)` to the `server` actor. The listener does not start an actor for the connection, so `server` starts a connection carrier for the descriptor `fd` with `spawn_dangerous`, spawns a `session`, and opens the carrier with the session as its owner.
3. The `session` grants one receive credit and collects the request until the blank line that ends its headers. A browser may send them in several pieces, so the session grants one more credit after each piece. It then sends a fixed `HTTP/1.1 200` response (with `Content-Length` and `Connection: close`) and `:close`. On `:link_down`, it stops.

The module's name starts with `dangerous_` because it depends on FFI wrappers. See the dangerous FFI security model in the Silica repository.

## Notes

- While the server runs, it prints `[silica] root actor exited (no supervisor)` twice per request. These lines come from the connection's carrier and session ending normally.
- The server answers once per connection. It reads the request only to find where its headers end, so every path and method gets the same response.
- Port 5173 is also the Vite dev server's default port. If something else already listens on `*:5173`, this server still binds `127.0.0.1:5173` and answers there, but once you stop it, `localhost:5173` reaches the other program. If the server prints `listener down`, the port is taken.
- It is plain TCP with no TLS, reachable only from this machine. To accept connections from other machines, change the address to `"listen:any:5173"`.
