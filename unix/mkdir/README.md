# unix/mkdir

`mkdir`, rewritten from scratch in Silica. It takes every option of GNU `mkdir`, which covers
those of POSIX, BSD and macOS too, and prints GNU's messages:

| Option | Meaning |
| ------ | ------- |
| `-m MODE`, `--mode=MODE` | Give the folder this mode, octal (`750`) or symbolic (`u=rwx,g+s,o-w`), whatever the umask |
| `-p`, `--parents` | Make missing parents too, and accept a folder that is already there |
| `-v`, `--verbose` | Print a line for each folder made |
| `-Z`, `--context[=CTX]` | Accepted and ignored, as GNU `mkdir` does without SELinux |
| `--help`, `--version` | Print help or the version |

Short options combine (`-pvm700`), long ones may be shortened (`--par`), options may follow the
folders, and `--` ends them. The exit status is 0 when every folder was made, and 1 when one
could not be or the command line was wrong.

## Run it

The program makes its system calls through two extensions,
[`fs`](https://github.com/Silica-Language-and-Compiler/extension-fs) and
[`process`](https://github.com/Silica-Language-and-Compiler/extension-process), so install them
into `ext/` first. From the `silica-examples` root:

```console
$ bash unix/mkdir/ci-setup.sh       # silica install fs and process, into unix/mkdir/ext
$ silica run unix/mkdir -- -pv a/b/c
mkdir: created directory 'a'
mkdir: created directory 'a/b'
mkdir: created directory 'a/b/c'
```

The program itself is `unix/mkdir/.silica-build/mkdir/mkdir`, which you can run directly.

## How it works

| File | What it does |
| ---- | ------------ |
| [`dangerous_mkdir.silica`](dangerous_mkdir.silica) | `main`, and the `maker` actor that makes one folder after another |
| [`mkdir_options.silica`](mkdir_options.silica) | The command line |
| [`mkdir_mode.silica`](mkdir_mode.silica) | `-m` modes |
| [`mkdir_path.silica`](mkdir_path.silica) | The folders to make, in order, with the parents `-p` adds |
| [`ci-setup.sh`](ci-setup.sh), [`ci.sh`](ci.sh) | Install the extensions; then make folders and check modes, messages and exit statuses |

Silica cannot make a folder by itself, so the extensions' FFI workers do it: `fs` runs `mkdir`
and `chmod`, and `process` reads the umask. Their C comes with them, and the `silica` CLI builds
it; this example has none. `main`'s module is named `dangerous_mkdir` because Silica requires
that of any module that uses a `dangerous_*` module.

The `maker` casts a worker one request and goes on when its answer comes back. With `-m`, a
folder is made with no more than the mode's own permissions, so it is never open wider than
asked, and then `chmod` sets the bits `mkdir` cannot, such as the sticky bit.

`main` does not use `wait_for_exit`, because that reads standard input: in
`while read -r d; do mkdir "$d"; done < list` it would take the rest of the list. Instead it
calls the `outcome` actor until the exit status is there.

## Differences from GNU `mkdir`

- Names in messages are printed as they are, in plain quotes. GNU escapes quotes and control
  characters in them.
- With `-p`, a path longer than the system's limit (`PATH_MAX`) is an error. GNU makes it piece
  by piece.
- `-Z` sets no SELinux or SMACK context.
- Messages are in English only.
