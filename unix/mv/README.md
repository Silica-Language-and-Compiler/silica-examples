# unix/mv

`mv`, rewritten from scratch in Silica. It takes the options of GNU `mv` and prints GNU's messages:

| Option | Meaning |
| ------ | ------- |
| `-f`, `-i`, `-n` | Overwrite without asking, ask first, or never overwrite; the last one given wins |
| `-u`, `--update[=WHEN]` | Overwrite only files that are older (`older`, what `-u` means), or `all`, `none`, or `none-fail` |
| `-v`, `--verbose` | Print a line for each file moved |
| `-t DIR`, `-T` | Move everything into `DIR`; or never treat the target as a folder to move into |
| `-b`, `--backup[=CONTROL]`, `-S SUFFIX` | Keep what would be overwritten as `name~` or `name.~1~`. `VERSION_CONTROL` and `SIMPLE_BACKUP_SUFFIX` work too |
| `--strip-trailing-slashes` | Take the slashes off the ends of the operands |
| `--no-copy` | Fail rather than copy to another file system |
| `--debug`, `-Z`, `--context` | Accepted; `--debug` is `-v`, and the others do nothing |
| `--help`, `--version` | Print help or the version |

The exit status is 0 when every file was moved, or skipped by `-i`, `-n` or `-u`, and 1 when one
could not be or the command line was wrong.

## Run it

The program reaches the operating system through four extensions, so install them into `ext/`
first. From the `silica-examples` root:

```console
$ bash unix/mv/ci-setup.sh          # silica install fs, path, process and io, into unix/mv/ext
$ touch a b && mkdir d
$ silica run unix/mv -- -v a b d
renamed 'a' -> 'd/a'
renamed 'b' -> 'd/b'
```

The program itself is `unix/mv/.silica-build/mv/mv`, which you can run directly.

## Between file systems

A file moved to another file system has to be copied and then deleted. `mv` never deletes
anything before its copy is complete:

1. It copies the file, or the folder with everything in it, to a new name (`.mv-<number>.tmp`)
   beside the target. Mode, times, owner, links, extended attributes and ACLs go along.
2. It renames that copy to the target, which until then is untouched.
3. It deletes the source, name by name, and only the names it copied: a file that turned up in
   the folder meanwhile stays.

If anything fails in 1 or 2, such as a full disk or one unreadable file, the copy is deleted, and
source and target are as they were. If `mv` is killed then, a `.mv-<number>.tmp` stays behind.

## How it works

| File | What it does |
| ---- | ------------ |
| [`dangerous_mv.silica`](dangerous_mv.silica) | `main` and the actors |
| [`mv_options.silica`](mv_options.silica) | The command line |
| [`mv_move.silica`](mv_move.silica) | Whether a file may be moved, backups, and the move |
| [`mv_copy.silica`](mv_copy.silica) | The move between file systems |
| [`mv_sys.silica`](mv_sys.silica) | The extensions' operations as plain functions |
| [`mv_text.silica`](mv_text.silica) | Strings, paths and numbers |
| [`ci-setup.sh`](ci-setup.sh) | Installs the extensions |
| [`ci.sh`](ci.sh) | Moves files about and checks where they end up |

The example has no C of its own. It uses the FFI worker of each extension:

| Extension | For |
| --------- | --- |
| [`path`](https://github.com/Silica-Language-and-Compiler/extension-path) | What a path is, and what is in a folder |
| [`fs`](https://github.com/Silica-Language-and-Compiler/extension-fs) | Everything that changes the file system: renames, copies, deletions |
| [`io`](https://github.com/Silica-Language-and-Compiler/extension-io) | Prompts, and standard input (below) |
| [`process`](https://github.com/Silica-Language-and-Compiler/extension-process) | `VERSION_CONTROL` and `SIMPLE_BACKUP_SUFFIX` |

An FFI worker can only be cast to, and answers with a cast, which would break up a program of
many small requests into as many message handlers. So `mv_sys` casts one request and then calls
the `box` actor until the `postbox` actor, which all four workers answer, has put the answer
there. With one request on its way at a time, it does not matter that nothing orders the
workers. An answer that takes longer, to a prompt or a large copy, is waited for in naps of
50 ms. Silica has no sleep, so a nap is a `call_with_timeout` to an actor that is busy.

`main` waits in `wait_for_exit`, which reads standard input. That input belongs to the prompts,
or to the loop in `while read -r f; do mv "$f" d; done < list`, so `extension-io` moves it to
another descriptor before the program starts.

Two names for one file need care. Moving a file onto a hard link of itself just deletes the first
name, as in GNU `mv`. On a file system that ignores case, `mv readme README` renames.

## Differences from GNU `mv`

- Between file systems, the target is replaced only by a complete copy, and a folder is moved
  whole or not at all. GNU deletes the target first, and leaves what it had copied.
- There is no `--exchange`, and no SELinux context.
- A symbolic link is never moved onto the file it points at, even if that has other hard links.
- Names in messages are printed as they are, in plain quotes, and messages are in English only.
