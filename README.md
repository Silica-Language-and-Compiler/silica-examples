# Silica examples

Small, runnable programs written in [Silica](https://github.com/Silica-Language-and-Compiler/silica), a memory-safe, functional systems language. Each folder is one project, and the [`silica` CLI](https://github.com/Silica-Language-and-Compiler/silica-cli) builds and runs it with one command.

| Example | Shows |
| ------- | ----- |
| [`general/hello-world`](general/hello-world/) | Printing a line: the `device_io` effect inside a `sequence proc` block |
| [`general/list-pipeline`](general/list-pipeline/) | `List[int64, mem(normal)]`, list patterns, and `map`/`filter`/`fold` with function literals |
| [`general/shapes`](general/shapes/) | A sum type of tagged tuples, matched with `case`, with `float64` arithmetic |
| [`general/countdown`](general/countdown/) | Timers: an actor that schedules its own messages with `send_after` and measures elapsed time |
| [`general/simple-web-server`](general/simple-web-server/) | An HTTP server on `127.0.0.1:5173` that answers every request with one fixed response, built from actors and the standard library's `(:tcp)` carrier |
| [`general/complex-web-server`](general/complex-web-server/) | A web server on `127.0.0.1:8080` with a static site read from `public/` at request time, through `(:store)` carriers started for each file, an LRU page cache with ETags, `304 Not Modified` and coalesced reads, and a JSON to-do API over an in-memory database |
| [`general/ml-linear-regression`](general/ml-linear-regression/) | Least-squares linear regression over a CSV file, replayed from a `(:store)` storage carrier: records unframed, `decode`d and parsed, with flat memory however long the file is |
| [`general/read-log-file`](general/read-log-file/) | Reading a text log through a `(:store)` storage carrier and printing its `[ERROR]` rows, with a byte-level parser and per-level counts |
| [`general/local-persistence`](general/local-persistence/) | A log that survives between runs: each run appends to a `(:store)` carrier on a `(:backing)` file, syncs it to disk and replays everything stored so far |
| [`general/self-healing-workers`](general/self-healing-workers/) | Let it crash: a `Supervisor` restarts workers that die on poisoned jobs, a `FailureReporter` prints each crash, and the work carries on |
| [`general/kv-server`](general/kv-server/) | A small Redis-like key-value server on `127.0.0.1:6380` (`SET`, `GET`, `DEL`, `KEYS`): the `(:tcp)` carrier for clients and a `(:store)` log that restores the data after a restart |
| [`general/route-planner`](general/route-planner/) | Dijkstra shortest paths and Prim's minimum spanning tree over a European road network, using the standard library's weighted graph and Brodal–Okasaki priority queue |
| [`general/sensor-telemetry`](general/sensor-telemetry/) | Timer-driven sensor actors send `wire_etf`-encoded readings over the `(:udp)` carrier to a collector that prints a live min/max/mean dashboard |
| [`general/parallel-wordcount`](general/parallel-wordcount/) | Map-reduce word count: one mapper actor pinned to each CPU core, merged by a reducer into totals and a top-10 list |
| [`general/glass-mine`](general/glass-mine/) | A choose-your-own-adventure played from the keyboard: standard input through the `(:serial) (:stdin)` carrier, put back into lines with `wireframe`'s `:lines` framing (needs a compiler from `compiler-84b6e087` on; see its README) |
| [`games/billiards`](games/billiards/) | Eight-ball pool for two at one Mac, ray-traced on the GPU at 60 frames a second: a Metal kernel draws each frame into a `gui` canvas, while Silica runs the physics, the rules and a camera that follows the shot, with mouse and keyboard controls and a self-test that plays the break. macOS only |
| [`games/city`](games/city/) | A city with no edge to roam on foot, by car and by helicopter, ray-cast on the GPU at up to 60 frames a second: nothing of it is stored, since Silica (for walls and traffic) and a Metal kernel (for every ray) work out the same buildings from each cell's two numbers. Traffic that obeys signals, four times of day, four views, a map, and a self-test that drives, walks and flies. macOS only |
| [`games/rubics`](games/rubics/) | A cube puzzle to paint and to learn: colour the 54 stickers as your own cube looks, on the unfolded cube or on the cube itself, and the beginner's layer-by-layer method is taught on it in seven stages, one animated move at a time, each step saying what it is for. It says why a cube that cannot be solved cannot. Drawn with `gui` polygons in whole-number 3D, with a self-test that paints, scrambles and plays a lesson to the end. macOS only |
| [`games/skiing`](games/skiing/) | Downhill skiing on a mountain with no end, ray-marched on the GPU at 60 frames a second with CC0 photographed snow, rock and bark: a winding groomed piste between pine forests and snowy ridges, a 2 km course of gates against the clock, kickers to fly off and spin, ski tracks in the snow, four lights including a snowfall, and a self-test that checks Silica and Metal build the same mountain, then pushes off, carves, brakes and jumps. macOS only |
| [`gpu/housing-prices`](gpu/housing-prices/) | A neural network that learns California house prices from a Kaggle dataset on a Mac's GPU: a CSV parser, a held-out test set, and backpropagation with Adam from matrix products and Metal kernels. macOS only |
| [`gpu/linear-regression`](gpu/linear-regression/) | Gradient descent over a million rows on a Mac's GPU, through the `gpu` extension: a Metal kernel that makes the data, and matrix products joined into runs, with only the loss and the weights read back. macOS only |
| [`gpu/mnist`](gpu/mnist/) | Handwritten digit recognition on a Mac's GPU: a neural network with softmax, trained in mini-batches on images that go from file to GPU without passing through Silica, and that draws the digits it reads. Downloads its images first. macOS only |
| [`gpu/ray-tracer`](gpu/ray-tracer/) | A ray tracer on a Mac's GPU: glass, metal and matte spheres with depth of field, drawn in strips by four actors under a supervisor that restarts the one that crashes on purpose, and saved as a picture straight from the GPU. macOS only |
| [`gui/text-editor`](gui/text-editor/) | A native Mac text editor through the `gui` extension: a text area, a File menu with shortcuts, Open and Save panels, and a "save changes?" alert before anything is lost, with files read and written through `io` and `process`. macOS only |
| [`unix/bash`](unix/bash/) | A shell rewritten from scratch: pipelines, `if`/`while`/`for`/`case`, functions, here documents, `$( )`, `$(( ))`, `${x%.*}` and globs, as a machine with an explicit stack in one actor. It runs the other `unix` commands: `ls` is `unix/ls`, and `cd` asks `unix/cd` |
| [`unix/cat`](unix/cat/) | `cat` rewritten from scratch with every GNU option: binary-safe, streaming in 64 KiB chunks, with the `-n`, `-b`, `-s`, `-E`, `-T` and `-v` formatting in Silica |
| [`unix/cd`](unix/cd/) | `cd` rewritten from scratch: `-L`, `-P`, `-`, `CDPATH` and logical `..`, with a small bash and zsh function that moves the shell to the folder the Silica program finds |
| [`unix/chmod`](unix/chmod/) | `chmod` rewritten from scratch with every GNU option: octal and symbolic modes, `-R` with `-H`/`-L`/`-P`, `-v`, `-c` and `--reference` |
| [`unix/cp`](unix/cp/) | `cp` rewritten from scratch with GNU's options: `-r`, `-a`, `-p`, `-i`, `-u`, backups, hard and symbolic links and `--parents` |
| [`unix/cut`](unix/cut/) | `cut` rewritten from scratch with every GNU option: fields, bytes, range lists, `--complement` and `--output-delimiter`, streaming the input |
| [`unix/echo`](unix/echo/) | `echo` rewritten from scratch in pure Silica, with no C: `-n`, `-e`, `-E` and every GNU escape, byte for byte (NUL included) |
| [`unix/find`](unix/find/) | `find` rewritten from scratch, read-only: names, types, sizes, times, owners and permissions, with `!`, `-a`, `-o`, `,`, `-prune` and `-quit`, and loop detection under `-L` |
| [`unix/grep`](unix/grep/) | `grep` rewritten from scratch with GNU's options and its own UTF-8 regular-expression engine: a lazy DFA in a mutable buffer, and a backtracker for back-references |
| [`unix/head`](unix/head/) | `head` rewritten from scratch with every GNU option: `-n` and `-c` with negative counts and size suffixes, `-q`, `-v`, `-z` and the old `-N`, stopping as soon as it has enough |
| [`unix/ln`](unix/ln/) | `ln` rewritten from scratch with GNU's options: hard and symbolic links, `-r` relative links, prompts and backups |
| [`unix/ls`](unix/ls/) | `ls` rewritten from scratch: `-l`, `-a`, `-R`, `-t`, `-S`, `-h`, `-F` and terminal-width columns, reading the file system through the `path` extension's FFI worker, with an actor that runs one request at a time |
| [`unix/mkdir`](unix/mkdir/) | `mkdir` rewritten from scratch with every GNU option: `-p`, `-v` and `-m` with octal and symbolic modes |
| [`unix/mv`](unix/mv/) | `mv` rewritten from scratch with GNU's options: prompts, `-u`, backups, and moves between file systems that delete the source only after a complete copy |
| [`unix/pwd`](unix/pwd/) | `pwd` rewritten from scratch with every GNU option: `-P`, and `-L` that believes `$PWD` only when it names the current folder |
| [`unix/rm`](unix/rm/) | `rm` rewritten from scratch with every GNU option: `-r`, `-f`, `-i`, `-I`, `-d` and `-v`, walking folders through open descriptors so that it never follows a symbolic link |
| [`unix/sort`](unix/sort/) | `sort` rewritten from scratch in C-locale byte order: `-n`, `-g`, `-h`, `-M`, `-V`, full `-k` keys, `-u`, `-s`, `-c` and `-m`, with a stable merge sort in a mutable buffer |
| [`unix/tail`](unix/tail/) | `tail` rewritten from scratch with GNU's options except following: last or `+NUM` lines and bytes, `-z`, headers and the old `-NUM`, keeping only the end of what it reads |
| [`unix/touch`](unix/touch/) | `touch` rewritten from scratch: `-a`, `-m`, `-c`, `-h`, `-r`, `-t`, and `-d` with ISO 8601, `@seconds` and relative dates, in local time across daylight saving |
| [`unix/tr`](unix/tr/) | `tr` rewritten from scratch with every GNU option: `-c`, `-d`, `-s` and `-t`, with ranges, escapes, classes and repeats, byte for byte (NUL included) |
| [`unix/uniq`](unix/uniq/) | `uniq` rewritten from scratch with GNU's options: `-c`, `-d`, `-D`, `-u`, `--group`, `-i`, `-f`, `-s`, `-w` and `-z`, keeping only the line it compares with |
| [`unix/wc`](unix/wc/) | `wc` rewritten from scratch with every GNU option: lines, words, UTF-8 characters, bytes and display width, streaming in 64 KiB chunks, with `--files0-from` and `--total` |
| [`tempus-viewer`](tempus-viewer/) | A larger project: a macOS viewer for TEMPUS networks, a SwiftUI app around a Silica core of supervised actors, with a local test network of Silica nodes built on BEES. Built with its own scripts, which fetch the latest releases of the Silica compiler, [project-bees](https://github.com/Silica-Language-and-Compiler/project-bees) and [PQC_encrypt](https://github.com/Silica-Language-and-Compiler/PQC_encrypt) through the `silica` CLI; see its [RUNNING.md](tempus-viewer/RUNNING.md) |

`glass-mine` is the one example you play yourself: it reads the keyboard through the standard-input carrier.

## Install the CLI

The CLI runs on macOS on Apple Silicon, Linux on AArch64 and Linux on x86-64. You need `curl` and `tar`. To assemble and link programs, you also need `clang` on macOS (from the Xcode Command Line Tools: `xcode-select --install`) or `cc` on Linux.

```bash
curl -fsSL https://github.com/Silica-Language-and-Compiler/silica-cli/releases/latest/download/install.sh | bash
```

The installer puts everything in `~/.silica`. Add its `bin` folder to your `PATH`, for example in `~/.zshrc` or `~/.bashrc`:

```bash
export PATH="$HOME/.silica/bin:$PATH"
```

Then check it:

```console
$ silica version
```

The first build downloads the latest Silica compiler for your machine. It also downloads the standard library when an example needs it.

## Run an example

Clone this repository, and run an example from its root:

```console
$ git clone https://github.com/Silica-Language-and-Compiler/silica-examples.git
$ cd silica-examples
$ silica run general/hello-world
   Compiling hello-world (1 module) with silica-999921-macos-applesilicon
  Assembling hello-world
     Linking hello-world
    Finished general/hello-world/.silica-build/hello-world/hello-world
     Running general/hello-world/.silica-build/hello-world/hello-world
Hello, world!
```

`silica run <folder>` compiles every `.silica` file in the folder, assembles the output, links an executable and runs it. Build output goes to `<folder>/.silica-build/`, so the source tree stays clean. To build without running, use `silica build <folder>`.

A Silica `main` that returns an atom exits with that atom's index. `hello-world` returns `:ok`, so its exit status is **2**, not 0.

To try the web server, run it in one terminal and query it from another:

```console
$ silica run general/simple-web-server
$ curl http://localhost:5173
Hello Web Server
```

`complex-web-server` serves the files in `general/complex-web-server/public/`, so pack them first. Then open <http://localhost:8080>:

```console
$ python3 general/complex-web-server/pack_public.py
$ silica run general/complex-web-server
```

`ml-linear-regression` reads its CSV through a storage log, so convert the CSV first, from the repository root:

```console
$ python3 general/ml-linear-regression/csv_to_sildat.py
$ silica run general/ml-linear-regression
```

`gpu/mnist` learns from images that are not in this repository, so download them first:

```console
$ gpu/mnist/get_data.sh
$ silica run gpu/mnist
```

`read-log-file` reads a text log through the same kind of backing. `silica sildat` packs the log; `--capacity` is the size in the program's `(:backing)` link:

```console
$ silica sildat general/read-log-file/app.log general/read-log-file/__ignore__app.sildat --capacity 1048576
$ silica run general/read-log-file
```

The `unix` commands (all but `echo`) reach the operating system through the extensions [`path`](https://github.com/Silica-Language-and-Compiler/extension-path), [`fs`](https://github.com/Silica-Language-and-Compiler/extension-fs), [`io`](https://github.com/Silica-Language-and-Compiler/extension-io) and [`process`](https://github.com/Silica-Language-and-Compiler/extension-process). Each lists the ones it uses in its `silica.bom`, and the first build installs them. Arguments after `--` go to the program:

```console
$ silica run unix/ls -- -lah unix
```

`local-persistence` creates its own log file on the first run, so there is nothing to convert. Run it a few times to watch the log grow, and delete `general/local-persistence/__ignore__journal.sildat` to start over.

See [`general/simple-web-server/README.md`](general/simple-web-server/README.md) for how the web server works.

## Adding an example

Each pull request builds, runs and checks every example on macOS (Apple Silicon), Linux on AArch64 and Linux on x86-64. It uses the latest `silica` CLI and the latest released compiler ([`.github/workflows/examples.yml`](.github/workflows/examples.yml)). Any top-level folder with a `.silica` file directly in it counts as an example, and so does any folder with one directly in it inside a top-level folder that groups examples, such as `unix/ls`. A new one is picked up without changing the workflow. An example passes when:

1. `silica build <folder>` succeeds, and
2. `silica run <folder>` exits with status 0 or 2 (`:ok`) within 3 minutes.

If the example uses an extension, run `silica install <name>` in its folder and commit the `silica.bom` that this creates: every build installs what it lists. `ext/` folders are not committed. See [`unix/ls/silica.bom`](unix/ls/silica.bom). To try a local build of an extension, `silica install` its zip in the example's folder, and `git checkout` the `silica.bom` when you are done.

If the example does not run on every platform, name those it does in a file called `platforms`, as [`gpu/linear-regression/platforms`](gpu/linear-regression/platforms) does. It is skipped on the others.

If the build needs anything else first, add a `ci-setup.sh`. It runs before step 1, with `bash` from the repository root, and it must exit 0.

If an example needs setup first, never exits on its own (like a server), or prints output worth checking, add a `ci.sh` to its folder. It then runs in place of step 2, with `bash` from the repository root, and it must exit 0. Anything it leaves running is stopped afterwards. See [`general/read-log-file/ci.sh`](general/read-log-file/ci.sh) and [`general/simple-web-server/ci.sh`](general/simple-web-server/ci.sh) for examples.

To run the same checks locally, from the repository root:

```console
$ .github/scripts/run-examples.sh                      # every example
$ .github/scripts/run-examples.sh general/hello-world  # just this one
$ .github/scripts/run-examples.sh unix/ls              # one from another group
```

## Learn more

- `silica spec` shows where the language specification is installed and how to search it
- [Language specification](https://github.com/Silica-Language-and-Compiler/silica/blob/main/compiler/design_documents/silica-specification.md)
- [Tutorials](https://github.com/Silica-Language-and-Compiler/silica/tree/main/compiler/tutorials_and_howtos)
- [silica-cli README](https://github.com/Silica-Language-and-Compiler/silica-cli#readme), with every command and environment variable
