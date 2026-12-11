# unix/tr

`tr`, rewritten from scratch in Silica. It changes, deletes or squeezes the bytes of standard
input, takes every option of GNU `tr`, and prints GNU's messages:

| Option | Meaning |
| ------ | ------- |
| `tr SET1 SET2` | Change each byte of `SET1` to the one in the same place in `SET2` |
| `-d`, `--delete` | Delete the bytes of `SET1` |
| `-s`, `--squeeze-repeats` | Make a run of one byte of the last set one byte, after changing or deleting |
| `-c`, `-C`, `--complement` | Use the bytes that are not in `SET1` |
| `-t`, `--truncate-set1` | Cut `SET1` to the length of `SET2`, instead of repeating `SET2`'s last byte |
| `--help`, `--version` | Print help or the version |

A set is bytes, and:

| In a set | Meaning |
| -------- | ------- |
| `a-z` | A range |
| `\n`, `\t`, `\\`, ... | An escape: `\a \b \f \n \r \t \v \\` |
| `\012` | A byte, in octal |
| `[:alpha:]` | A class: `alnum alpha blank cntrl digit graph lower print punct space upper xdigit` |
| `[=a=]` | The bytes equivalent to `a`, which is `a` |
| `[x*5]`, `[x*]` | `x` five times, or as often as needed; in `SET2`. A count that starts with 0 is octal |

Options come before the sets, may be combined (`-cs`), and long ones may be shortened
(`--del`). The exit status is 0 when everything was written, and 1 when something could not be
or the command line was wrong.

## Run it

The program reads and writes through
[`extension-io`](https://github.com/Silica-Language-and-Compiler/extension-io), which
the first build installs into `ext/` (see [`silica.bom`](silica.bom)). From the `silica-examples` root:

```console
$ echo 'Hello, world' | silica run unix/tr -- '[:lower:]' '[:upper:]'
HELLO, WORLD
$ echo 'one, two;  three' | silica run unix/tr -- -cs 'a-z\n' '[\n*]'
one
two
three
```

The program itself is `unix/tr/.silica-build/tr/tr`, which you can run directly.

## How it works

| File | What it does |
| ---- | ------------ |
| [`dangerous_tr.silica`](dangerous_tr.silica) | `main`, and the `filter` actor that reads and writes |
| [`tr_options.silica`](tr_options.silica) | The command line |
| [`tr_sets.silica`](tr_sets.silica) | What a set's text means: escapes, ranges, classes and repeats |
| [`tr_table.silica`](tr_table.silica) | Whether the sets go together, and the tables made from them |
| [`tr_filter.silica`](tr_filter.silica) | What the tables do to a chunk of bytes |
| [`tr_bytes.silica`](tr_bytes.silica) | Bytes, and how messages show them |
| [`silica.bom`](silica.bom) | The extension, which a build installs |
| [`ci.sh`](ci.sh) | Checks output, messages and exit statuses |

`main` turns the sets into three tables before anything is read: what each byte becomes, which
bytes go, and which are squeezed. A table is a string of 256 bytes, so it is one `byte_at` to look
a byte up, however long the sets are.

Silica cannot read standard input as bytes by itself. `extension-io` does it, in an FFI worker
actor with a C wrapper, so this example has no C of its own. Its main module is named
`dangerous_tr` because Silica requires that of a module that uses a `dangerous_*` one. The
`filter` reads a chunk of at most 64 KiB, changes it and writes it before it reads the next. The
last byte before a chunk is kept in the actor's state, so a run that goes on from one chunk to the
next is squeezed too.

Translating builds the new chunk as a list of bytes. Deleting and squeezing take slices of what
stays, as long as they can be. On an M-series Mac, `a-z A-Z` took 4 to 7 seconds for 100 MB of text
(on a busy machine), and `-s a-z` one. It needs under 25 MB of memory, however long the input.

`main` waits in `wait_for_exit`, which reads standard input, and that is `tr`'s data. So before
`main` starts, `extension-io` moves standard input to another descriptor and puts `/dev/null` in its
place.

## Differences from GNU `tr`

- The locale is always C: classes and case know ASCII only. Like GNU's, sets are bytes, so a
  character beyond ASCII counts as several.
- A `[x*n]` count may have 18 digits at most.
- Names in messages are in plain quotes, and bytes over 127 in them are printed as they are.
- Messages are in English only.
