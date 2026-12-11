# unix/wc

`wc`, rewritten from scratch in Silica. It takes every option of GNU `wc`, which covers those of
POSIX too, and prints GNU's messages:

| Option | Meaning |
| ------ | ------- |
| `-l`, `--lines` | Count the newlines |
| `-w`, `--words` | Count the words |
| `-m`, `--chars` | Count the characters |
| `-c`, `--bytes` | Count the bytes |
| `-L`, `--max-line-length` | The width of the widest line, in columns of a terminal |
| `--total=WHEN` | Print a line of totals: `auto` (with several files), `always`, `only` or `never` |
| `--files0-from=F` | Count the files named in `F`, each name ended by a NUL byte; `-` is standard input |
| `--help`, `--version` | Print help or the version |

With none of the counts asked for, it is `-lwc`. The counts come in the order of this table,
whatever that of the options. Options combine (`-lw`), long ones may be shortened (`--max`), options
may follow the files, and `--` ends them. With no file, or for `-`, it reads standard input. The
exit status is 0 when everything was counted, and 1 when something could not be or the command
line was wrong.

## Run it

The program uses two extensions,
[`io`](https://github.com/Silica-Language-and-Compiler/extension-io) and
[`path`](https://github.com/Silica-Language-and-Compiler/extension-path), which the first build
installs into `ext/` (see [`silica.bom`](silica.bom)). From the `silica-examples` root:

```console
$ printf 'one two\nthree\n' > /tmp/a; printf 'héllo\n' > /tmp/b
$ silica run unix/wc -- -lwmc /tmp/a /tmp/b
 2  3 14 14 /tmp/a
 1  1  6  7 /tmp/b
 3  4 20 21 total
```

The program itself is `unix/wc/.silica-build/wc/wc`, which you can run directly.

## How it works

| File | What it does |
| ---- | ------------ |
| [`dangerous_wc.silica`](dangerous_wc.silica) | `main`, and the `counter` actor that goes through the files and prints |
| [`wc_options.silica`](wc_options.silica) | The command line |
| [`wc_count.silica`](wc_count.silica) | Counts a chunk of text |
| [`wc_width.silica`](wc_width.silica) | How many columns a character takes, for `-L` |
| [`silica.bom`](silica.bom) | The extensions, which a build installs |
| [`ci.sh`](ci.sh) | Counts files and checks output, messages and exit statuses |

Silica cannot read files by itself. The extensions do it, in FFI worker actors with C wrappers,
so this example has no C of its own. Its main module is named `dangerous_wc` because Silica
requires that of a module that uses a `dangerous_*` one. The `counter` casts a worker one request and
goes on when its answer comes back.

The `counter` reads a chunk of at most 64 KiB, counts it and forgets it. A chunk may end anywhere,
so what matters to the next one goes along in the actor's state: whether it ended inside a word, how
far into the line it is, and the first bytes of a UTF-8 sequence that it cut in two. `-l` and `-c` do
not look at characters, and `-c` alone takes the size of a file without reading it.

Columns are as wide as GNU `wc` makes them: as the total size of the files needs, or 7 when one of
them is no regular file. That is what `path` is for, as it looks the sizes up before any file is
opened.

On an M-series Mac, 100 MB of text takes about 2.5 seconds, or 0.9 with `-l`, and needs some 20 MB
of memory whatever the size of the file.

## Differences from GNU `wc`

- The locale is always UTF-8. A byte that is not part of valid UTF-8 is no character and takes no
  columns, but it is part of a word, as in recent versions of GNU `wc`.
- `-L` has its own table of widths, so for some characters it can differ from the system's.
  Unassigned characters take one column.
- `--files0-from` reads all the names before it counts the first file.
- `POSIXLY_CORRECT` is ignored.
- Names are printed as they are. GNU quotes those with odd characters in messages, and those with
  a newline everywhere.
- After `-c` on standard input that is a file, the file is not left at its end.
- On Linux, `/dev/stdin` is read like `-`; GNU opens the file again, from its start.
- Messages are in English only.
