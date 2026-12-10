# unix/chmod

`chmod`, rewritten from scratch in Silica. It takes every option of GNU `chmod` and prints
GNU's messages:

| Option | Meaning |
| ------ | ------- |
| `-R`, `--recursive` | Change folders and everything in them |
| `-H`, `-L`, `-P` | With `-R`, which links to folders to go into: operands (the default), all, or none |
| `-v`, `--verbose` | Print a line for each file |
| `-c`, `--changes` | Print a line for each file whose mode changed |
| `-f`, `--silent`, `--quiet` | Leave out most error messages |
| `--reference=RFILE` | Use the mode of `RFILE` |
| `-h`, `--no-dereference` | Change a symbolic link itself, where the system can |
| `--dereference` | Change what a symbolic link leads to, also inside `-R` |
| `--preserve-root`, `--no-preserve-root` | Whether to refuse `-R` on `/` (the default is not to, as in GNU) |
| `--help`, `--version` | Print help or the version |

A mode is octal (`755`) or symbolic (`u=rwx,g+s,o-w`, `a+X`, `g=u`, `=750`), and may look like
an option (`-w`). Then, as in GNU `chmod`, it is an error if the umask kept it from doing all it
says: `t: new permissions are r--rw-rw-, not r--r--r--`. Short options combine (`-Rc`), long ones
may be shortened (`--rec`), options may follow the files, and `--` ends them. The exit status is
0 when every file was done, else 1.

## Run it

The system calls come from four extensions, so install them into `ext/` first. From the
`silica-examples` root:

```console
$ bash unix/chmod/ci-setup.sh       # silica install fs, path, process and io
$ touch notes
$ silica run unix/chmod -- -v 600 notes
mode of 'notes' changed from 0644 (rw-r--r--) to 0600 (rw-------)
```

The program itself is `unix/chmod/.silica-build/chmod/chmod`, which you can run directly.

## How it works

| File | What it does |
| ---- | ------------ |
| [`dangerous_chmod.silica`](dangerous_chmod.silica) | `main`, and the `changer` actor that walks the files |
| [`chmod_options.silica`](chmod_options.silica) | The command line |
| [`chmod_mode.silica`](chmod_mode.silica) | Modes: from text, and back to text |
| [`ci-setup.sh`](ci-setup.sh), [`ci.sh`](ci.sh) | Install the extensions; then change modes in a scratch folder and check them, the messages and the exit statuses |

This example has no C of its own. Each extension runs its C wrapper in an FFI worker:

| Extension | What it does here |
| --------- | ----------------- |
| `path` | Says what a file is (`:stat_both`) and what is in a folder (`:list_kinds`) |
| `fs` | Changes a mode (`:chmod`) |
| `process` | Knows the umask |
| `io` | Keeps `wait_for_exit` off standard input |

The `changer` asks one worker one thing at a time: what is this file, change its mode, and with
`-R`, what is in it. A folder is changed before what is in it. For `-R` it keeps one frame for
each folder it is inside: the names as the one string `path` answered, and the position in it.
An actor's state is copied with every message, and a string copies much faster than a list of
thousands of names.

`main` waits in `wait_for_exit`, which reads standard input, and that belongs to the shell's
loop: `while read -r f; do chmod +x "$f"; done < list` would lose its list. `use dangerous_io`
is enough to prevent it: that extension moves standard input aside before `main` starts.

## Differences from GNU `chmod`

- Names in messages are printed as they are, in plain quotes. GNU escapes quotes and control
  characters in them.
- `-R` goes through a folder's names in byte order. GNU takes them as the folder has them.
- `-R` without `-h` never changes a link itself, also on systems such as macOS that could.
- A path longer than the system's limit (`PATH_MAX`) is an error, also inside `-R`.
- Messages are in English only.
