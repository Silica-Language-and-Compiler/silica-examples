# unix/rm

`rm`, rewritten from scratch in Silica. It takes every option of GNU `rm`, and prints GNU's
messages:

| Option | Meaning |
| ------ | ------- |
| `-r`, `-R`, `--recursive` | Remove folders and everything in them |
| `-d`, `--dir` | Remove empty folders |
| `-f`, `--force` | Missing files are fine, and never ask |
| `-i`, `--interactive[=always]` | Ask before each removal |
| `-I`, `--interactive=once` | Ask once, before removing more than three files or with `-r` |
| `--interactive=never` | Never ask |
| `-v`, `--verbose` | Print a line for each thing removed |
| `--one-file-system` | With `-r`, skip folders on another file system |
| `--preserve-root[=all]` | Refuse `/` (the default), and with `all` any operand that is a mount point |
| `--no-preserve-root` | Do not refuse `/` |
| `--help`, `--version` | Print help or the version |

When options about asking disagree, the last one wins. With none of them, `rm` asks about
write-protected files if standard input is a terminal. `.`, `..` and `/` are refused.

The exit status is 0 when everything was removed, or you said no, or it was missing and `-f` was
given. It is 1 when something could not be removed or the command line was wrong.

## Run it

The program uses two extensions,
[`fs`](https://github.com/Silica-Language-and-Compiler/extension-fs) and
[`io`](https://github.com/Silica-Language-and-Compiler/extension-io), so install them into
`ext/` first. From the `silica-examples` root:

```console
$ bash unix/rm/ci-setup.sh          # silica install fs, and io, into unix/rm/ext
$ mkdir -p a/b && touch a/b/c
$ silica run unix/rm -- -rv a
removed 'a/b/c'
removed directory 'a/b'
removed directory 'a'
```

It really removes files. The program itself is `unix/rm/.silica-build/rm/rm`, which you can run
directly.

## How it works

| File | What it does |
| ---- | ------------ |
| [`dangerous_rm.silica`](dangerous_rm.silica) | `main`, and the `remover` actor that walks the folders |
| [`rm_options.silica`](rm_options.silica) | The command line |
| [`rm_rules.silica`](rm_rules.silica) | What `rm` refuses, and when it asks |
| [`rm_reply.silica`](rm_reply.silica) | The extensions' answers, as `rm` uses them |
| [`ci-setup.sh`](ci-setup.sh), [`ci.sh`](ci.sh) | Install the extensions; then remove things in a scratch folder and check the messages and what is left |

This example has no C of its own. The FFI worker of `fs` walks the folders and removes things,
and the worker of `io` asks the questions. The main module is named `dangerous_rm` because it
starts them.

The `remover` casts one request at a time, to one worker or the other, and goes on when the
answer comes back, so nothing is removed while a question waits. Its stack of folders mirrors
the stack of open folders that `fs` keeps. If `fs` runs out of memory the two might differ, so
`rm` stops.

Symbolic links are removed, never followed, even if someone swaps one in while `rm` runs:

- Folders are opened with `O_NOFOLLOW`, and stay open while `rm` works in them. Names are looked
  up in the open folder (`unlinkat`), not through a path.
- The folder that was opened must be the one that was looked at (same device and inode), or it
  is left alone. The check for `/` is on that identity too, so another name for it does not help.
- `link/` is refused, because the system would follow it.

The operand itself is an ordinary path: the folders in the middle of `a/b/c` may be links, as
for any command.

`main` waits in `wait_for_exit`, which reads standard input. That belongs to `rm`'s questions,
so before the program starts `io` moves it to another descriptor and puts `/dev/null` in its
place. A question reads one line, byte by byte, and leaves the rest.

## Differences from GNU `rm`

- Names in messages are printed as they are, in plain quotes. GNU escapes quotes and control
  characters in them.
- Every folder between the operand and the file being removed stays open, so a tree about 10,000
  folders deep, or deeper than the hard limit on open files, cannot be removed.
- `/` is refused inside an operand too (a bind mount, say), and for `-d`.
- `rm -f link/` is an error. GNU ignores it silently.
- For a name like `-foo`, GNU suggests `rm ./-foo` if the file exists. Here `--help` says so.
- A question is answered by a line that starts with `y` or `Y`, in any locale. Messages are in
  English only.
