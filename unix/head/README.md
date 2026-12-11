# unix/head

`head`, rewritten from scratch in Silica. It takes every option of GNU `head`, and prints GNU's
messages:

| Option | Meaning |
| ------ | ------- |
| `-n N`, `--lines=N` | Print the first N lines of each file (10 without it) |
| `-n -N`, `--lines=-N` | Print all but the last N lines |
| `-c N`, `--bytes=N` | Print the first N bytes |
| `-c -N`, `--bytes=-N` | Print all but the last N bytes |
| `-N` | The old form of `-n N`, as the first argument; letters may follow: `c`, `b`, `k` or `m` for bytes or blocks of them, `l`, `q`, `v` and `z` |
| `-q`, `--quiet`, `--silent` | Print no headers |
| `-v`, `--verbose` | Print a header, `==> name <==`, even for one file |
| `-z`, `--zero-terminated` | Lines end in NUL, not newline |
| `--help`, `--version` | Print help or the version |

A number may have a suffix: `b` is 512; `K`, `M`, `G`, `T` and so on to `Q` are powers of 1024,
as are `KiB` and the like; `KB` and the like are powers of 1000. `k` and `m` do for `K` and `M`.

Options combine (`-qn3`), long ones may be shortened (`--li=3`), options may follow the files,
and `--` ends them. With no file, or for `-`, it reads standard input. The exit status is 0 when
everything was printed, and 1 when something could not be or the command line was wrong.

## Run it

The program reads and writes through
[`extension-io`](https://github.com/Silica-Language-and-Compiler/extension-io), which
the first build installs into `ext/` (see [`silica.bom`](silica.bom)). From the `silica-examples` root:

```console
$ seq 100 | silica run unix/head -- -n 2
1
2
```

The program itself is `unix/head/.silica-build/head/head`, which you can run directly.

## How it works

| File | What it does |
| ---- | ------------ |
| [`dangerous_head.silica`](dangerous_head.silica) | `main`, and the `printer` actor that goes through the files |
| [`head_options.silica`](head_options.silica) | The command line |
| [`head_number.silica`](head_number.silica) | Numbers and their suffixes |
| [`head_text.silica`](head_text.silica) | Counts lines and finds where the Nth ends |
| [`silica.bom`](silica.bom) | The extension, which a build installs |
| [`ci.sh`](ci.sh) | Prints files and checks output, messages and exit statuses |

Silica cannot read files by itself. `extension-io` does it, in an FFI worker actor with a C
wrapper, so this example has no C of its own. Its main module is named `dangerous_head` because
Silica requires that of a module that uses a `dangerous_*` one. The `printer` casts the worker
one request and goes on when its answer comes back.

For the first N, it reads a chunk of at most 64 KiB, writes what is wanted of it, and stops
reading when it has enough, so `yes | head` ends at once. For `-c` it never reads a byte too many.

For all but the last N, it cannot know that a chunk may be printed until enough has come after
it. So it holds chunks back in a queue, and prints the oldest once the others have N bytes, or
N + 1 newlines: one more, since the first of the last N lines may have begun in the oldest. At
the end it knows how much of the queue to print. Two cases need no queue: `-c -N` of a regular
file, whose size is known, and N = 0.

On an M-series Mac, `-n 3000000` of a 100 MB file takes 1.8 seconds, `-n -10` 0.7 and
`-c 100000000` 0.3, all in under 20 MB of memory.

## Differences from GNU `head`

- After `-n` stops, what it read beyond the last line is lost to the next reader of the same
  open file: `(head -n 1; cat) < file`. GNU goes back to the end of the line, when it is a file
  and not a pipe; `extension-io` has no seek.
- Leaving out a large tail is slow when the queue is needed, because the queue is the actor's state
  and is copied with every message: `-c -20000000` of 100 MB from a pipe takes 16 seconds.
- Numbers of 2^63 or more count as 2^63 - 1.
- When standard input is closed, there is no header before the message.
- Names in messages are printed as they are, in plain quotes, and messages are in English only.
