# unix/cut

`cut`, rewritten from scratch in Silica. It takes every option of GNU `cut`, which covers those
of POSIX too, and prints GNU's messages:

| Option | Meaning |
| ------ | ------- |
| `-f`, `--fields=LIST` | Print these fields, and whole any line without a delimiter |
| `-b`, `--bytes=LIST` | Print these bytes |
| `-c`, `--characters=LIST` | The same as `-b`, as in GNU `cut` |
| `-d`, `--delimiter=DELIM` | What separates fields, one byte, instead of a tab |
| `-s`, `--only-delimited` | With `-f`, leave out lines without a delimiter |
| `--complement` | Print what the list leaves out |
| `--output-delimiter=STRING` | What to print between fields, or between ranges of bytes |
| `-z`, `--zero-terminated` | Lines end in NUL instead of a newline |
| `-n` | Accepted and ignored |
| `--help`, `--version` | Print help or the version |

A list is numbers and ranges (`1`, `3-5`, `-2`, `7-`) with commas or blanks between them.
Their order does not matter: what is printed is in the order it was read in, and once.

Options combine (`-sf1`), long ones may be shortened (`--comp`), options may follow the files,
and `--` ends them. With no file, or for `-`, it reads standard input. The exit status is 0 when
everything was printed, and 1 when something could not be or the command line was wrong.

## Run it

The program reads and writes through
[`extension-io`](https://github.com/Silica-Language-and-Compiler/extension-io), which
the first build installs into `ext/` (see [`silica.bom`](silica.bom)). From the `silica-examples` root:

```console
$ printf 'ada:x:36:London\nalan:x:41:Wilmslow\n' | silica run unix/cut -- -d: -f1,3-
ada:36:London
alan:41:Wilmslow
```

The program itself is `unix/cut/.silica-build/cut/cut`, which you can run directly.

## How it works

| File | What it does |
| ---- | ------------ |
| [`dangerous_cut.silica`](dangerous_cut.silica) | `main`, and the `cutter` actor that goes through the files |
| [`cut_options.silica`](cut_options.silica) | The command line |
| [`cut_list.silica`](cut_list.silica) | Lists: reading them, merging ranges that overlap, `--complement` |
| [`cut_lines.silica`](cut_lines.silica) | Which parts of the text are printed |
| [`silica.bom`](silica.bom) | The extension, which a build installs |
| [`ci.sh`](ci.sh) | Cuts files and checks output, messages and exit statuses |

Silica cannot read files by itself. `extension-io` does it, in an FFI worker actor with a C
wrapper, so this example has no C of its own. Its main module is named `dangerous_cut` because
Silica requires that of a module that uses a `dangerous_*` one. The `cutter` casts the worker
one request and goes on when its answer comes back.

The text is cut a chunk at a time, usually 64 KiB, and a chunk may end anywhere in a line. The
number of the field or byte it ended in goes to the next one in the actor's state.

A line without a delimiter is printed whole, or with `-s` not at all. So a first field sometimes
cannot be printed or dropped before its end is seen: it is held until then. That is the only
text that is ever held. Bytes are copied in runs: fields that are next to each other, with their
delimiters, are one slice.

On an M-series Mac, 100 MB in 2.5 million lines takes 2 to 7 seconds, depending on the list
(`-f2` 3.2 seconds; the system's `cut` takes 1.0), in under 16 MB of memory.

## Differences from GNU `cut`

- Names in messages are printed as they are. GNU quotes those with odd characters.
- Numbers in a list can go up to 9223372036854775799, half as far as GNU's.
- A first field that has to be held takes about eight times its size in memory while it is.
- On Linux, `/dev/stdin` is read like `-`; GNU opens the file again, from its start.
- Messages are in English only.
