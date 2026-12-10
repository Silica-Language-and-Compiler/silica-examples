# unix/pwd

`pwd`, rewritten from scratch in Silica. It prints the name of the current folder, with every
option of GNU `pwd`, which covers those of POSIX, BSD and macOS too:

| Option | Meaning |
| ------ | ------- |
| `-L`, `--logical` | Print `$PWD` when it is a good name for the current folder, even if it goes through symbolic links |
| `-P`, `--physical` | Print the name without symbolic links |
| `--help`, `--version` | Print help or the version |

Of `-L` and `-P` the last one wins. Long options may be shortened (`--log`). Arguments that are
not options are ignored with a warning, as GNU does. The exit status is 0 when the name was
printed, and 1 when it could not be found or the command line was wrong.

With neither option, systems differ. POSIX, macOS and the `pwd` built into every shell use `-L`;
GNU's program uses `-P`, unless `POSIXLY_CORRECT` is set. This one does as GNU does, like the
other examples in [`unix`](..).

## Run it

The program asks the system through the [`path`](https://github.com/Silica-Language-and-Compiler/extension-path)
and [`process`](https://github.com/Silica-Language-and-Compiler/extension-process) extensions,
which the first build installs into `ext/` (see [`silica.bom`](silica.bom)). From the `silica-examples` root:

```console
$ silica run unix/pwd
/home/you/silica-examples
```

The program itself is `unix/pwd/.silica-build/pwd/pwd`, which you can run directly.

## How it works

| File | What it does |
| ---- | ------------ |
| [`dangerous_pwd.silica`](dangerous_pwd.silica) | `main`, and the `finder` actor that works out the name |
| [`pwd_options.silica`](pwd_options.silica) | The command line |
| [`pwd_logical.silica`](pwd_logical.silica) | Whether `$PWD` looks right |
| [`silica.bom`](silica.bom) | The extensions, which a build installs |
| [`ci.sh`](ci.sh) | Runs `pwd` through links, with good and bad values of `$PWD` |

Silica has neither the current folder nor environment variables. The `path` extension's worker
gives the current folder's name and which file a path names, and the `process` extension's
gives `$PWD` and `$POSIXLY_CORRECT`. The C wrappers are the extensions'; this example has no C of
its own. `dangerous_pwd` has that name because Silica requires it of a module that uses a
`dangerous_*` module.

`$PWD` is only a hint, left by whoever started the program. `-L` believes it when it is an
absolute path with no `.` or `..` in it, and it names the same file as `.`: the same device and
inode. Otherwise `-L` prints what `-P` does.

`main` does not use `wait_for_exit`, because that reads standard input, which belongs to the
script that runs `pwd`. Instead it calls the `outcome` actor until the exit status is there.

## Differences from GNU `pwd`

- The message when the current folder cannot be found (it was removed, say) is worded
  differently.
- A failure to write the output, to a full disk say, is not reported.
