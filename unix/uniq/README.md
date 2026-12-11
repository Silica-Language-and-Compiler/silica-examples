# unix/uniq

`uniq`, rewritten from scratch in Silica. It takes every option of GNU `uniq`, and prints GNU's
messages. It prints its input without the lines that repeat the one before:

| Option | Meaning |
| ------ | ------- |
| `-c`, `--count` | Put before each line how many times it came |
| `-d`, `--repeated` | Print only lines that are repeated, once each |
| `-u`, `--unique` | Print only lines that are not repeated |
| `-D`, `--all-repeated[=METHOD]` | Print only lines that are repeated, every time. `METHOD` says where empty lines go: `none` (the default), `prepend` before each group, or `separate` between groups |
| `--group[=METHOD]` | Print all lines, with empty lines around the groups: `separate` (the default), `prepend`, `append` or `both` |
| `-i`, `--ignore-case` | Upper and lower case are the same |
| `-f N`, `--skip-fields=N` | Do not compare the first N fields (blanks, and what follows up to the next) |
| `-s N`, `--skip-chars=N` | Nor the N bytes after them |
| `-w N`, `--check-chars=N` | Compare at most N bytes |
| `-z`, `--zero-terminated` | Lines end with a NUL byte, not a newline |
| `-N`, `+N` | The old spellings of `-f N` and `-s N` |
| `--help`, `--version` | Print help or the version |

Options combine (`-cd`), long ones may be shortened (`--rep`), options may follow the input, and
`--` ends them. With no input, or for `-`, it reads standard input. The exit status is 0 when
everything was printed, and 1 when something went wrong or the command line was wrong.

## Run it

The program reads and writes through
[`extension-io`](https://github.com/Silica-Language-and-Compiler/extension-io), which
the first build installs into `ext/` (see [`silica.bom`](silica.bom)). From the `silica-examples` root:

```console
$ printf 'one\ntwo\ntwo\n' | silica run unix/uniq -- -c
      1 one
      2 two
```

The program itself is `unix/uniq/.silica-build/uniq/uniq`, which you can run directly.

## How it works

| File | What it does |
| ---- | ------------ |
| [`dangerous_uniq.silica`](dangerous_uniq.silica) | `main`, and the `reader` actor that reads the input and writes the output |
| [`uniq_options.silica`](uniq_options.silica) | The command line |
| [`uniq_lines.silica`](uniq_lines.silica) | Which lines to print |
| [`silica.bom`](silica.bom) | The extension, which a build installs |
| [`ci.sh`](ci.sh) | Checks output, messages and exit statuses |

Silica cannot read files by itself. `extension-io` does it, in an FFI worker actor with a C
wrapper, so this example has no C of its own. Its main module is named `dangerous_uniq` because
Silica requires that of a module that uses a `dangerous_*` one. The `reader` casts the worker one
request and goes on when its answer comes back.

The `reader` takes what one `read` gives, at most 64 KiB, and writes what is known to be wanted
before it reads the next. A chunk may end anywhere in a line. So what goes from one chunk to the
next, in the actor's state, is the line to compare with and the start of the line that is not
complete: that is all `uniq` keeps of its input. The two are put in front of the next chunk, and
then every line is just a place in one string. Lines to print that stand side by side are copied
as one piece.

Plain `uniq` and `--group` print a line when it comes. The other options must know whether
the next one is the same, so they print a line when the next one has come.

`main` waits in `wait_for_exit`, which reads standard input, and that is `uniq`'s data. So before
`main` starts, `extension-io` moves standard input to another descriptor and puts `/dev/null` in its
place.

On an M-series Mac it gets through 119 MB (3.5 million lines) in 3.4 seconds and 6 MB of memory;
the system's `uniq` takes 0.6 seconds. A very long line costs more: one of 30 MB took 1 second and
340 MB of memory.

## Differences from GNU `uniq`

- It cannot write to a file: `extension-io` opens files only for reading. A second operand is an
  error, unless it is `-`, standard output. Use `>`.
- The locale is always C: `-i` knows the letters A to Z, and `-s` and `-w` count bytes.
- Names and arguments in messages are printed as they are.
- Messages are in English only.
