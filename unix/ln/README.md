# unix/ln

`ln`, rewritten from scratch in Silica. It takes the options of GNU `ln` and prints GNU's messages:

| Option | Meaning |
| ------ | ------- |
| `-s`, `--symbolic` | Make symbolic links instead of hard links |
| `-f`, `-i` | Replace what is in the way, or ask first; the last one given wins |
| `-r`, `--relative` | With `-s`, work out the path from the link's folder to the target |
| `-n`, `--no-dereference` | Do not follow `LINK_NAME` when it is a symbolic link to a folder |
| `-L`, `-P` | Hard link what a symbolic link leads to, or the link itself (the default) |
| `-t DIR`, `-T` | Put the links into `DIR`; or never treat `LINK_NAME` as a folder to put them into |
| `-b`, `--backup[=CONTROL]`, `-S SUFFIX` | Keep what would be replaced as `name~` or `name.~1~`. `VERSION_CONTROL` and `SIMPLE_BACKUP_SUFFIX` work too |
| `-v`, `--verbose` | Print a line for each link |
| `-d`, `-F`, `--directory` | Let the system decide about hard links to folders; it refuses |
| `--help`, `--version` | Print help or the version |

The operands take GNU's four forms: `TARGET LINK_NAME`, `TARGET`, `TARGET... DIR`, and
`-t DIR TARGET...`.

The exit status is 0 when every link was made, or you said no, and 1 when one could not be or the
command line was wrong.

## Run it

The program reaches the operating system through four extensions, which the first build
installs into `ext/` (see [`silica.bom`](silica.bom)). From the `silica-examples` root:

```console
$ mkdir -p a/b && touch a/f
$ silica run unix/ln -- -srv a/f a/b/link
'a/b/link' -> '../f'
```

The program itself is `unix/ln/.silica-build/ln/ln`, which you can run directly.

## How it works

| File | What it does |
| ---- | ------------ |
| [`dangerous_ln.silica`](dangerous_ln.silica) | `main` and the actors |
| [`ln_options.silica`](ln_options.silica) | The command line |
| [`ln_link.silica`](ln_link.silica) | The operands, what may be replaced, backups, and the link |
| [`ln_relative.silica`](ln_relative.silica) | The path that `-r` puts in a link |
| [`ln_sys.silica`](ln_sys.silica) | The extensions' operations as plain functions |
| [`ln_text.silica`](ln_text.silica) | Strings, paths and numbers |
| [`silica.bom`](silica.bom) | The extensions, which a build installs |
| [`ci.sh`](ci.sh) | Makes links and checks where they lead |

The example has no C of its own. It uses the FFI worker of each extension:

| Extension | For |
| --------- | --- |
| [`path`](https://github.com/Silica-Language-and-Compiler/extension-path) | What a path is, what a link says, and what is in a folder |
| [`fs`](https://github.com/Silica-Language-and-Compiler/extension-fs) | Links, renames and deletions |
| [`io`](https://github.com/Silica-Language-and-Compiler/extension-io) | The question of `-i`, and keeping `wait_for_exit` off standard input |
| [`process`](https://github.com/Silica-Language-and-Compiler/extension-process) | `VERSION_CONTROL`, `SIMPLE_BACKUP_SUFFIX` and the process id |

How a request to a worker becomes a function call is explained in [`mv`](../mv/README.md#how-it-works).

## Replacing a file

With `-f`, the new link is made under a spare name (`.ln-<process>-<number>.tmp`) beside the old
file and then renamed over it, so the name is never missing, and a link that cannot be made
leaves the old file alone.

`ln` refuses to replace a file by a link to itself, which would lose it. Two paths are the same
file when they have the same device and inode and, if the file has several hard links, the same
name in the same folder.

## Differences from GNU `ln`

These four are refused, where GNU goes ahead and can lose a file:

- `ln -f link file`, where `link` is a symbolic link to `file`, which is to be replaced by that link.
- `ln -b f~ f`, where the backup of `f` would overwrite the source `f~`.
- `ln -sf readme README` on a file system that ignores case, even if the file has other hard links.
- `ln -rsf d/f other/f`, where both are one file: GNU looks for the relative path in the
  wrong folder.

And:

- `-P` is the default on every system. GNU's default depends on the system.
- Names in messages are printed as they are, in plain quotes, and messages are in English only.
