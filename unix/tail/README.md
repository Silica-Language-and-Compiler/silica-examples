# unix/tail

`tail`, rewritten from scratch in Silica. It takes the options of GNU `tail`, all but those for
following a file as it grows, and prints GNU's messages:

| Option | Meaning |
| ------ | ------- |
| `-n NUM`, `--lines=NUM` | Print the last NUM lines, instead of the last 10 |
| `-n +NUM` | Print everything from line NUM on |
| `-c NUM`, `--bytes=NUM` | Print the last NUM bytes |
| `-c +NUM` | Print everything from byte NUM on |
| `-q`, `--quiet`, `--silent` | Never print file names above files |
| `-v`, `--verbose` | Always do. Otherwise they are printed when there is more than one file |
| `-z`, `--zero-terminated` | Lines end in NUL |
| `-NUM`, `+NUM` | The old form, as the first argument and with at most one file. `l`, `c` or `b` after it counts lines, bytes or blocks of 512 bytes |
| `--help`, `--version` | Print help or the version |

NUM may have a suffix: `b` (512), `K` (1024), `KB` (1000), `KiB` (1024), and so on for `M`, `G`,
`T`, `P`, `E`, `Z`, `Y`, `R` and `Q`. With no file, or for `-`, it reads standard input. The exit
status is 0 when everything was printed, and 1 when something could not be or the command line was
wrong.

## Run it

The program reads and writes through
[`extension-io`](https://github.com/Silica-Language-and-Compiler/extension-io), which
the first build installs into `ext/` (see [`silica.bom`](silica.bom)). From the `silica-examples` root:

```console
$ printf 'one\ntwo\nthree\n' | silica run unix/tail -- -n 2
two
three
```

The program itself is `unix/tail/.silica-build/tail/tail`, which you can run directly.

## How it works

| File | What it does |
| ---- | ------------ |
| [`dangerous_tail.silica`](dangerous_tail.silica) | `main`, and the `printer` actor that goes through the files |
| [`tail_options.silica`](tail_options.silica) | The command line |
| [`tail_number.silica`](tail_number.silica) | Numbers with suffixes |
| [`tail_keep.silica`](tail_keep.silica) | The end of what has been read, kept in block actors |
| [`tail_text.silica`](tail_text.silica) | Small tools for strings and lists |
| [`silica.bom`](silica.bom) | The extension, which a build installs |
| [`ci.sh`](ci.sh) | Prints the ends of files and checks output, messages and exit statuses |

Silica cannot read files by itself. `extension-io` does it, in an FFI worker actor with a C
wrapper, so this example has no C of its own. Its main module is named `dangerous_tail` because
Silica requires that of a module that uses a `dangerous_*` one. The `printer` casts the worker
one request and goes on when its answer comes back.

With `+NUM`, the `printer` reads up to the place to start from, and the worker copies the rest
straight to standard output. Otherwise it has to read all of the file, as `extension-io` cannot
start in the middle of one, and keeps only as much of the end as may still be printed.

What it keeps is not in its own state, because an actor's whole state is copied at each message:
keeping 55 MB there took 38 seconds. It is in *blocks*, small actors that hold at least 64 KiB of
text each, except the last. The `printer` keeps only a queue of them and how many lines or bytes
each has. A block that has left the end of the file is used again for new text. At the end, each
block in turn sends its own text to the worker.

On an M-series Mac the last 10 lines of a 100 MB file take 0.8 seconds and 5 MB of memory, and the
last million (55 MB) the same time and 134 MB.

## Differences from GNU `tail`

- It does not follow files: `-f`, `-F`, `--follow`, `--retry`, `--pid`, `-s`, `--sleep-interval`
  and `--max-unchanged-stats` are refused.
- It reads a file from its start, where GNU starts near the end of one it can.
- When standard input is closed, the message is that it cannot be opened.
- Names in messages and headers are printed as they are, and messages are in English only.
