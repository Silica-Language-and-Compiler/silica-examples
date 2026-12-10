# unix/ls

`ls`, rewritten from scratch in Silica. It lists folders and files, in one column, in columns
that fit the terminal, or in the long format of `ls -l`, with local times. It supports the
flags most people use:

| Flag | Meaning |
| ---- | ------- |
| `-a` | Show every name, including those that start with `.`, and `.` and `..` |
| `-A` | Like `-a`, without `.` and `..` |
| `-l` | Long format: mode, links, owner, group, size, date and name (`-> target` for a link), after a `total` line in 1K blocks |
| `-1` | One name per line (the default when the output is not a terminal) |
| `-C` | Columns, filled top to bottom (the default on a terminal) |
| `-h` | Sizes as `1.5K`, `23M`, `4.0G` (with `-l`) |
| `-F` | Mark folders `/`, links `@`, executables `*`, fifos `\|` and sockets `=` |
| `-t` / `-S` | Sort by time (newest first) / by size (largest first) instead of by name |
| `-r` | Reverse the order |
| `-d` | List folders themselves, not their contents |
| `-R` | List subfolders too, recursively |

Flags combine (`-lah`), and when they disagree the last one wins, as in GNU `ls`. With no
operand it lists `.`.

## Run it

The program reads the file system through the [`path` extension](https://github.com/Silica-Language-and-Compiler/extension-path), and uses the [`io` extension](https://github.com/Silica-Language-and-Compiler/extension-io) to leave standard input alone, so install both into `ext/` first. From the `silica-examples` root:

```console
$ bash unix/ls/ci-setup.sh          # silica install path and io, into unix/ls/ext
$ silica run unix/ls -- -lh unix/ls
total 132K
-rw-r--r-- 1 you staff 7.0K Dec 10 09:22 README.md
-rwxr-xr-x 1 you staff  559 Dec 10 09:20 ci-setup.sh
-rwxr-xr-x 1 you staff 4.7K Dec 10 09:21 ci.sh
drwxr-xr-x 3 you staff   96 Dec 10 09:15 dangerous_exposure_source
-rw-r--r-- 1 you staff  59K Dec 10 09:19 dangerous_ls.silica
drwxr-xr-x 3 you staff   96 Dec 10 09:21 ext
-rw-r--r-- 1 you staff  35K Dec 10 09:19 ls_format.silica
-rw-r--r-- 1 you staff 6.1K Dec 10 09:19 ls_options.silica
-rw-r--r-- 1 you staff 6.9K Dec 10 09:12 ls_text.silica
```

`README.md` sorts first because names sort in byte order, and uppercase letters come before
lowercase ones. Everything after `--` goes to the program. `silica run` prints its own lines on standard error,
so `silica run unix/ls -- -R . > listing.txt` captures only the listing. The program itself is
`unix/ls/.silica-build/ls/ls`, which you can run directly.

Exit status: 0 when everything was listed, 1 when a subfolder found by `-R` could not be read,
and 2 when an operand could not be found or read, or the command line was wrong. These are GNU
`ls`'s codes.

## What Silica was missing, and where it comes from

Silica has no files or folders in the language yet, so an `ls` needs four things from outside
it. The [`path` extension](https://github.com/Silica-Language-and-Compiler/extension-path)
provides them through a small C wrapper run by an FFI worker actor:

| Needed for | Silica today | From `path` (v0.2.0 or later) |
| ---------- | ------------ | ----------------------------- |
| The names in a folder, and each one's kind, mode, size, owner, times and link target | `list_directory` is designed (spec §5.2.4) but not built, and gives names only | `:list_info`, `:info`, `:info_follow` |
| Columns only on a terminal, as wide as the terminal | nothing | `:terminal` (`isatty` and the window size, else `$COLUMNS`) |
| Dates in local time, daylight saving included | `current_time()` gives UTC only | `:utc_offsets`: the zone's offset at each file's own time |
| Owner and group names | nothing | in every entry (`getpwuid`, `getgrgid`) |

Silica also has no `int_to_string`, no string ordering and no date formatting, so
[`ls_text.silica`](ls_text.silica) writes them in a few lines each: decimal numbers, byte-order
comparison, `-h` sizes, and days-to-date conversion for the date column.

## How it works

| File | What it does |
| ---- | ------------ |
| [`dangerous_ls.silica`](dangerous_ls.silica) | `main` and the `lister` actor. The name starts with `dangerous_` because it uses the FFI worker module `dangerous_path_fs` |
| [`ls_options.silica`](ls_options.silica) | The command line: grouped flags, `--`, and the error for an unknown flag |
| [`ls_format.silica`](ls_format.silica) | Hidden names, a stable merge sort by name, time or size, the `-l` lines, and the column layout |
| [`ls_text.silica`](ls_text.silica) | Numbers, padding, byte-order comparison, `-h` sizes and dates |
| [`ci-setup.sh`](ci-setup.sh), [`ci.sh`](ci.sh) | Install the extensions; then build a folder with known names, sizes and times and check what `ls` prints for each flag |

The C wrappers are the extensions': they arrive with `silica install` in
`ext/*/dangerous_exposure_source/`, and the `silica` CLI builds them from there. This example
has no C of its own and no link to make. It uses `path` only through `use path_fs` and
`use dangerous_path_fs`, and `io` through `use dangerous_io`; the module is named `dangerous_ls` because Silica requires that of
any module that uses a `dangerous_*` module.

`main` reads the arguments (only `main` may call `program_args`), then starts three actors: a
failure reporter, the `path` extension's FFI worker on its own thread, and the `lister`. It casts the
worker the first questions and waits for the lister to end the program with `cast_exit`.

`main` waits in `wait_for_exit`, which reads standard input. In
`while read -r d; do ls "$d"; done < list` that would take the rest of the list, and a line
`exit` would end `ls` early. `use dangerous_io` prevents it: a program that includes that module
has its real standard input moved out of `wait_for_exit`'s reach before `main` starts. `ls`
needs nothing else from `io`, and starts no worker for it.

The worker answers each request with a `(:path_reply, raw)` message. The reply's bytes come
from C, so the lister re-creates them (`recreate`) in the handler that receives them before it
reads anything. One worker answers in the order it was asked, so the lister is a small state
machine that counts the replies it is waiting for:

1. **`:operands`**: is standard output a terminal, and how wide is it? Then, for each operand,
   `lstat` and `stat`. A missing operand is reported at once. A symbolic link is followed unless
   `-l`, `-d` or `-F` is given, as GNU `ls` does.
2. The file operands are sorted and shown first, then each folder operand in turn.
3. **`:listing`**: one folder's entries, plus `.` and `..` with `-a`. They are filtered, sorted
   and shown. With `-R`, the subfolders go on the front of the stack, so the walk is depth
   first, in display order. Symbolic links to folders are not followed.
4. **`:zones`**: before an `-l` section is printed, one request asks for the local time
   zone's offset at every time in it. Offsets change at daylight-saving transitions, so one
   offset per folder could put some files an hour off.

## Differences from GNU `ls`

- Names sort in byte order, as `LC_ALL=C ls` sorts them, not by the locale's collation.
- Names are printed as they are: no quoting of spaces or control characters, and no colors.
- Columns are measured in characters (`length_chars`), so wide characters such as CJK or emoji
  can misalign them.
- Device files show their size, not their major and minor numbers.
- No long options (`--all`), and none of `-i`, `-s`, `-u`, `-c`, `-x`, `-n`, `-g`, `-G`, `-L`,
  `-H`, `--color` or `--time-style`.
- The `total` of `-l` is in 1024-byte blocks, as GNU `ls` counts it; BSD `ls` on macOS counts
  512-byte blocks.

## Notes for Silica

- The record types are written out in full wherever they are used, because Silica has no type
  aliases. The lister's state is one record, and Silica allows at most 8 parameters to a
  function, which shaped it.
- `wait_for_exit` may be called only in `main`, and `program_args` only lexically in `main`.
- A `*_test.silica` file next to this program would break `silica build`: the CLI excludes test
  files from the build but still counts their `fn main` when it looks for the program's entry.
  The checks therefore live in `ci.sh`.
