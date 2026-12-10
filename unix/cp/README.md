# unix/cp

`cp`, rewritten from scratch in Silica. It takes the options of GNU `cp` and prints its
messages:

| Option | Meaning |
| ------ | ------- |
| `-r`, `-R` | Copy folders, and everything in them |
| `-a` | Copy as exactly as possible: `-dR --preserve=all` |
| `-p`, `--preserve[=LIST]`, `--no-preserve=LIST` | Keep mode, ownership, timestamps, hard links (or all), or do not |
| `-f`, `--remove-destination` | Remove a file in the way: when it cannot be opened, or always |
| `-i`, `-n` | Ask before overwriting, or never overwrite |
| `-u`, `--update[=WHEN]` | Overwrite only older files (or `all`, `none`, `none-fail`) |
| `-L`, `-P`, `-H`, `-d` | Follow symbolic links, never, or only those on the command line; `-d` is `-P` and keeps hard links |
| `-l`, `-s` | Make hard links, or symbolic links, instead of copying |
| `-b`, `--backup[=CONTROL]`, `-S SUFFIX` | Back up what would be overwritten, as `f~` or `f.~1~` |
| `-t DIR`, `-T` | Copy into this folder; never into a folder |
| `--parents` | Copy `a/b/c` into `dir` as `dir/a/b/c` |
| `-x` | Stay on one file system |
| `-v` | Print a line for each copy |
| `--attributes-only`, `--copy-contents`, `--sparse=WHEN`, `--strip-trailing-slashes`, `--keep-directory-symlink` | As in GNU `cp` |
| `-Z`, `--context[=CTX]`, `--reflink=auto`, `--reflink=never` | Accepted and ignored |
| `--help`, `--version` | Print help or the version |

Short options combine, long ones may be shortened, options may follow the files, and `--` ends
them. The exit status is 0 when everything was copied, else 1.

## Run it

The program uses four extensions, so install them into `ext/` first. From the `silica-examples`
root:

```console
$ bash unix/cp/ci-setup.sh          # silica install fs, path, process and io, into unix/cp/ext
$ silica run unix/cp -- -rv .github/scripts /tmp/copy
'.github/scripts' -> '/tmp/copy'
'.github/scripts/run-examples.sh' -> '/tmp/copy/run-examples.sh'
```

The program itself is `unix/cp/.silica-build/cp/cp`, which you can run directly.

## How it works

| File | What it does |
| ---- | ------------ |
| [`dangerous_cp.silica`](dangerous_cp.silica) | `main`, the actors, and what to copy where |
| [`cp_copy.silica`](cp_copy.silica) | Copying one file or folder: the checks, backups, links, attributes and recursion |
| [`cp_same.silica`](cp_same.silica) | Whether the source and the destination are the same file |
| [`cp_options.silica`](cp_options.silica) | The command line |
| [`cp_sys.silica`](cp_sys.silica) | What it asks of the system, as plain functions |
| [`cp_text.silica`](cp_text.silica) | Bytes, numbers, lists and path names |
| [`ci-setup.sh`](ci-setup.sh) | Installs the extensions |
| [`ci.sh`](ci.sh) | Copies files and checks the copies, messages and exit statuses |

There is no C here. Four extensions make the system calls, each in an FFI worker of its own:

| Extension | Used for |
| --------- | -------- |
| `fs` | Everything that changes a file: copying, links, folders, attributes |
| `path` | What a file is, what is in a folder, where a link leads |
| `process` | The umask, the user and the backup environment variables |
| `io` | `-i`'s questions, and leaving standard input alone |

The main module is called `dangerous_cp` because it starts those workers. A file's bytes never
become Silica strings: one operation of `fs` copies them all. Every decision is in Silica.

A worker answers by message, which would make `cp` a state machine with a state for every
system call. `cp_sys` avoids that: it has the `desk` actor send the request to the right worker,
then calls the `box` actor until the answer is in it. It asks one thing at a time, so the
workers' answers cannot overtake each other. Most answers take microseconds. While a large file
is copied, or `-i` waits for an answer, it naps between looks, so it uses almost no CPU. Silica
has no sleep, so a nap is a `call_with_timeout` that always times out.

`wait_for_exit` reads standard input, but `io` first moves that to another descriptor, where
`-i` and `/dev/stdin` find it.

## Differences from GNU `cp`

- Extended attributes, ACLs and SELinux contexts are not copied, not even by `-a`.
- `--reflink=always` is refused, and copies are never clones.
- Names in messages are printed as they are, in plain quotes.
- Folders are copied in byte order of their names.
- When a hard link to a file already copied is in the way, it is removed and then linked again;
  GNU renames a new link over it.
- `--backup --force f f`, GNU's way to make only a backup, is an error. `--debug` is `-v`.
- Messages are in English only.
