# unix/cat

`cat`, rewritten from scratch in Silica. It takes every option of GNU `cat`, which covers those
of POSIX too, and prints GNU's messages:

| Option | Meaning |
| ------ | ------- |
| `-n`, `--number` | Number the lines |
| `-b`, `--number-nonblank` | Number the lines that are not blank |
| `-s`, `--squeeze-blank` | Print a run of blank lines as one |
| `-E`, `--show-ends` | Print `$` at the end of each line (`^M$` for CR LF) |
| `-T`, `--show-tabs` | Print a tab as `^I` |
| `-v`, `--show-nonprinting` | Print control bytes as `^A` and bytes over 127 as `M-a` |
| `-A`, `-e`, `-t` | `-vET`, `-vE` and `-vT` |
| `-u` | Accepted and ignored: `cat` never holds output back |
| `--help`, `--version` | Print help or the version |

Options combine (`-ns`), long ones may be shortened (`--sq`), options may follow the files, and
`--` ends them. With no file, or for `-`, it reads standard input. Line numbers and `-s` carry on
from one file to the next. The exit status is 0 when everything was printed, and 1 when
something could not be or the command line was wrong.

## Run it

The program reads and writes through
[`extension-io`](https://github.com/Silica-Language-and-Compiler/extension-io), so install it
into `ext/` first. From the `silica-examples` root:

```console
$ bash unix/cat/ci-setup.sh          # silica install io -v v0.1.0, into unix/cat/ext/io
$ printf 'one\n\n\ntwo\n' | silica run unix/cat -- -nsE
     1	one$
     2	$
     3	two$
```

The program itself is `unix/cat/.silica-build/cat/cat`, which you can run directly.

## How it works

| File | What it does |
| ---- | ------------ |
| [`dangerous_cat.silica`](dangerous_cat.silica) | `main`, and the `printer` actor that goes through the files |
| [`cat_options.silica`](cat_options.silica) | The command line |
| [`cat_format.silica`](cat_format.silica) | What `-n`, `-b`, `-s`, `-E`, `-T` and `-v` do to the text |
| [`ci-setup.sh`](ci-setup.sh), [`ci.sh`](ci.sh) | Install the extension; then print files and check output, messages and exit statuses |

Silica cannot read files by itself. `extension-io` does it, in an FFI worker actor with a C
wrapper, so this example has no C of its own. Its main module is named `dangerous_cat` because
Silica requires that of a module that uses a `dangerous_*` one. The `printer` casts the worker
one request and goes on when its answer comes back.

With no formatting option, the worker copies the file straight to standard output: the bytes
are nobody's business but the system's. With one, the `printer` reads a chunk of at most 64 KiB,
formats it and writes it before it reads the next. It takes what one `read` gives, so a line typed
or piped in comes out at once. A chunk may end anywhere, so the place in the text (in a line or
at the start of one, the line number, a carriage return that may belong to a CR LF) goes from one
chunk to the next in the actor's state.

Formatting copies bytes in runs: it looks for the next byte that needs something, takes a slice up to
it, and joins the slices at the end. On an M-series Mac `-n` gets through 46 MB in 1.2 seconds,
about as long as the system's `cat -n`, and needs under 10 MB of memory.

`main` waits in `wait_for_exit`, which reads standard input, and that is `cat`'s data. So before
`main` starts, `extension-io` moves standard input to another descriptor and puts `/dev/null` in its
place. Waiting then takes no data and no processor time.

## Differences from GNU `cat`

- Names in messages are printed as they are. GNU quotes those with odd characters.
- On Linux, `/dev/stdin` is read like `-`; GNU opens the file again, from its start.
- Messages are in English only.
