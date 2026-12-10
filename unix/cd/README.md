# unix/cd

`cd`, rewritten from scratch in Silica. It does what bash's `cd` does, with the same messages
and exit statuses, in bash and in zsh.

**A program cannot change the folder of the shell that starts it.** Each process has a current
folder of its own, which is why `cd` is built into every shell. So this `cd` comes in two parts:

- The Silica program does the thinking. It works out the folder, goes there itself to prove that
  it can be done, and prints the path.
- A short shell function, [`cd.sh`](cd.sh), runs the program and moves the shell to that path
  with `builtin cd`.

## Run it

It needs two extensions, so install them into `ext/` first. From the `silica-examples` root, in
bash or zsh:

```console
$ bash unix/cd/ci-setup.sh      # silica install path and process, into unix/cd/ext
$ silica build unix/cd
$ . unix/cd/cd.sh
$ cd unix/ls
$ cd -
/home/you/silica-examples
$ unset -f cd            # the shell's own cd again
```

Sourcing `cd.sh` changes only the shell you do it in. Run by itself, the program just prints
the folder: `silica run unix/cd -- ../x`.

| Operand or option | Meaning |
| ----------------- | ------- |
| none | Go to `$HOME` |
| `-` | Go back to `$OLDPWD`, and print it |
| `-L` | `..` takes away the last name in the path, even if that is a symbolic link (the default, unless `set -P` is on in bash) |
| `-P` | Follow the folders as they really are, and leave no symbolic link in `$PWD` |
| `-e` | With `-P`, exit status 1 if the folder cannot be told afterwards |
| `--` | End the options |

A relative folder is looked for in each folder of `$CDPATH` first, and printed if found there.
The exit status is 0, 1 when it failed, or 2 when an option was wrong.

## How it works

| File | What it does |
| ---- | ------------ |
| [`dangerous_cd.silica`](dangerous_cd.silica) | `main`, and the `mover` actor that finds the folder step by step |
| [`cd_options.silica`](cd_options.silica) | The command line |
| [`cd_path.silica`](cd_path.silica) | Canonical paths, and `$CDPATH` |
| [`cd.sh`](cd.sh) | The shell function |
| [`ci-setup.sh`](ci-setup.sh) | Installs the extensions |
| [`ci.sh`](ci.sh) | Runs the same commands with bash's `cd` and with this one, and compares |

Silica cannot read the environment, change folder or look at the file system by itself, so two
extensions do it, each with an FFI worker actor. There is no C in this example:

| Extension | What `cd` asks it |
| --------- | ----------------- |
| [`process`](https://github.com/Silica-Language-and-Compiler/extension-process) | `:env`, `:chdir` and `:cwd` |
| [`path`](https://github.com/Silica-Language-and-Compiler/extension-path) | `:stat_follow`: is `$PWD` really the current folder, and is a path a folder? |

The current folder belongs to the whole program, so a `:chdir` moves both workers. The `mover`
waits for each answer before it asks the next question, so neither is ever asked too early.

The module is named `dangerous_cd` because Silica requires that of a module that uses an FFI
worker.

The function has to tell the path from anything else, and keep every byte of it: a folder's name
may even end in a newline, which `$( )` would remove. So `cd.sh` passes `--shell`, and the
program then prints a letter, the path, and an `x`. The letter is `p` when the shell should print
the folder (after `cd -` or a `$CDPATH` find) and `q` when not. Errors go to standard error.

With `-L`, `a/link/..` is `a`, whatever `link` points to, but only if `a/link` is really a
folder; `cd_path` lists those checks. If one fails, the system is given the path unchanged, as
bash does.

`main` does not use `wait_for_exit`, because that reads standard input, which belongs to the
shell. Instead it calls the `outcome` actor until the exit status is there.

## Differences from bash's `cd`

- It starts a program, so it takes a few milliseconds.
- Messages start with `cd: `, without `bash: line 1: ` before it.
- `cd -P` prints the folder it went to, after `cd -` or a `$CDPATH` find. Old versions of bash
  print the path before its links are resolved.
- In a folder that has been removed, `cd .` is an error. Going anywhere else works.
- The bash options `cdspell` and `cdable_vars`, and `-@`, are not supported; nor are zsh's
  `cd old new`, `cd +1` and `cd -1`. `cd --help` is shorter. `pushd` and `popd` keep using the
  shell's own `cd`.
