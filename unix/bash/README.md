# unix/bash

A shell, written from scratch in Silica. It reads what `bash` reads: commands, pipelines,
`if`, `while`, `for`, `case`, functions, here documents, `$( )`, `$(( ))`, `${x%.*}`, `*.txt`.

**The commands it runs are the other examples.** `ls` is [`unix/ls`](../ls/), `grep` is
[`unix/grep`](../grep/), `echo` is [`unix/echo`](../echo/), and `cd` asks
[`unix/cd`](../cd/) where to go. A command that has no folder here (`sed`, `git`) is looked for
in `$PATH`, as usual.

```console
$ silica run unix/bash
bash-silica$ type ls
ls is /home/you/silica-examples/unix/ls/.silica-build/ls/ls
bash-silica$ for f in unix/*/README.md; do wc -l "$f"; done | sort -n | tail -2
 127 unix/grep/README.md
 131 unix/sort/README.md
bash-silica$ cd unix/ls && pwd
/home/you/silica-examples/unix/ls
```

## Run it

Build the commands it is to find first (any that is not built is taken from `$PATH`). From the
`silica-examples` root:

```console
$ for d in unix/*/; do silica build "$d"; done
$ silica run unix/bash                        # type commands; Ctrl-D or `exit` ends it
$ silica run unix/bash -- script.sh a b       # a script, with its arguments
$ silica run unix/bash -- -c 'ls | wc -l'     # one line
$ echo 'echo $((6 * 7))' | silica run unix/bash
```

The program itself is `unix/bash/.silica-build/bash/bash`. It takes `-c`, `-s`, `-i` and the
letters of `set` (`-e`, `-u`, `-x`, `-f`, `-a`), and `--version`. It reads no start-up files.

It needs three extensions, which the build installs into `ext/` (see [`silica.bom`](silica.bom)):
[`process`](https://github.com/Silica-Language-and-Compiler/extension-process) **0.2.0 or
later**, [`io`](https://github.com/Silica-Language-and-Compiler/extension-io) and
[`path`](https://github.com/Silica-Language-and-Compiler/extension-path).

## What is here

| | |
| --- | --- |
| Commands | simple commands with `NAME=value` in front; `\|` and `\|&`; `&&`, `\|\|`, `!`; `;` and `&`; `( )` and `{ }` |
| Compound commands | `if`/`elif`/`else`, `while`, `until`, `for x in`, `for ((;;))`, `case` with `;;` `;&` `;;&`, `[[ ]]`, `(( ))`, functions with `local` |
| Redirections | `<` `>` `>>` `>\|` `<>` `2>` `2>&1` `&>` `&>>` `n>&m` `n>&-`, here documents `<<` `<<-`, here strings `<<<` |
| Quoting | `'…'`, `"…"`, `\`, `$'…'` |
| Expansion | `~`, `$x`, `${x}`, `${x:-w}` `${x:=w}` `${x:?w}` `${x:+w}`, `${#x}`, `${x#p}` `${x##p}` `${x%p}` `${x%%p}`, `${x/p/w}` `${x//p/w}`, `${x:n:m}`, `${x^^}` `${x,,}`, `${!x}`, `$(…)` and backquotes, `$((…))` with all of C's operators, `{a,b}` and `{1..9}`, splitting by `$IFS`, and `*` `?` `[a-z]` `[[:alpha:]]` |
| Parameters | `$1` … `$@` `$*` `$#` `$?` `$$` `$!` `$0` `$-`, `$LINENO`, `$PWD` `$OLDPWD` `$OPTIND` `$OPTARG` `$REPLY` |
| Builtins | `:` `true` `false` `cd` `exit` `return` `break` `continue` `export` `readonly` `local` `declare` `unset` `set` `shift` `eval` `source` `.` `read` `printf` `test` `[` `let` `wait` `exec` `command` `type` `trap` (for `EXIT`) `getopts` `hash` |
| Options | `set -e`, `-u`, `-x`, `-f`, `-a`, `-o pipefail` |

Exit statuses are bash's: that of the last command, 127 for a command that is not found, 126
for one that may not be run, 128 + the signal's number for one that a signal ended, 2 for a
syntax error.

## How it works

| File | What it does |
| ---- | ------------ |
| [`dangerous_bash.silica`](dangerous_bash.silica) | `main`, the actor that is the shell, what it asks the system when it starts, and the reading of commands from a terminal |
| [`bash_parse.silica`](bash_parse.silica) | From text to a syntax tree |
| [`bash_cmd.silica`](bash_cmd.silica) | Runs trees: lists, loops, functions, redirections, pipelines, programs |
| [`bash_exp.silica`](bash_exp.silica) | Expands the words of a command |
| [`bash_builtin.silica`](bash_builtin.silica) | The builtins |
| [`bash_word.silica`](bash_word.silica), [`bash_match.silica`](bash_match.silica), [`bash_arith.silica`](bash_arith.silica), [`bash_cond.silica`](bash_cond.silica), [`bash_printf.silica`](bash_printf.silica) | The pure parts: splitting and `${ }`, patterns, arithmetic, `test`, `printf` |
| [`bash_vars.silica`](bash_vars.silica), [`bash_text.silica`](bash_text.silica), [`bash_ask.silica`](bash_ask.silica) | The variables and the machine's state; strings and lists; requests to the extensions |
| [`silica.bom`](silica.bom) | The extensions, which a build installs |
| [`ci.sh`](ci.sh) | Runs pieces of script in the system's bash and in this one, and compares |

### A machine, not a recursion

Silica cannot start a program, open a file or read the environment by itself. The FFI workers
of the extensions do, and a worker answers with a message, later. So `run(command)` cannot
simply call down to "start `ls` and give me its status": between asking and the answer, the
actor has to return.

The shell is therefore a machine with an explicit stack, in one actor. A **frame** is a list
of strings whose first item names the function that runs it. The machine takes the top frame
off and runs it; the frame does a little work and pushes frames: often itself again, in its
next phase, with others above it to run first. A frame that needs the system sends one request
and marks the machine as waiting; the answer arrives as the actor's next message, and the
machine goes on with the frame that is then on top. Only one request is ever out, so things
happen in the order of the script.

While `while read line; do ls "$line"; done < list` runs, the stack holds a frame for the
redirection, one for the loop, and at times one for the simple command, one that expands its
words, one that finds `ls`, one that waits for it. `break` and `exit` are a note in the state,
"leaving", which each frame sees as it comes to the top: a loop stops the note, a redirection
closes its file and passes it on.

Silica has no recursive types to write a syntax tree in, and no closures to keep a
continuation in. Both the trees and the frames are **packed lists**: strings of
`<length>:<bytes>` items, which may be packed lists themselves. The whole state of the shell
is three lists of strings (variables, stack, the last answer) and two flags.

### Programs, pipes and subshells

| Needed for | From the extensions |
| ---------- | ------------------- |
| Starting a program with its arguments, environment and descriptors, and waiting for it | `process`: `:spawn`, `:wait` |
| Pipelines, redirections, here documents, `$( )` | `process`: `:pipe`, `:open`, `:dup`, `:close`, `:temp` |
| Reading a script or `read` a line at a time, leaving the rest for the next program | `process`: `:read_until` |
| The environment, the current folder, where the program is, Ctrl-C | `process`: `:environ`, `:chdir`, `:cwd`, `:exe`, `:signal` |
| Writing, and reading files | `io`: `:write`, `:open`, `:read` |
| `*.txt`, `test -f`, finding a command | `path`: `:list`, `:stat`, `:stat_follow` |

There is no `fork`. What bash does in a copy of itself, this shell does in itself:

- **A subshell** `( … )` runs in the same actor. Variables are immutable lists, so the shell
  keeps the old list and takes it back afterwards, and goes back to the folder it was in.
- **`$( … )`** is a subshell whose standard output is a temporary file, which is read when it
  ends. A file, not a pipe: a pipe would fill up with nobody reading it.
- **A pipeline** starts all its programs first, joined by pipes, so they run together. The
  parts that the shell runs itself (a loop, a function, a builtin) then run one at a time, each
  as a subshell; between two of those the link is a temporary file.
- **`&`** starts a program without waiting. A loop or function in the background is run by a
  second copy of the shell, started with the text of the command and the variables and
  functions it needs.
- The shell never changes its own descriptors 0, 1 and 2. It keeps a table, "the script's
  descriptor 1 is my descriptor 12", which redirections change and `:spawn` is given.

The module is named `dangerous_bash` because Silica requires that of a module that uses an FFI
worker. There is no C in this example.

## Differences from bash

- `echo`, `pwd`, `ls` and the rest are the programs beside it, so they behave as GNU's do (see
  each one's README), and starting one takes a few milliseconds. `type echo` gives a path.
- No arrays, no `[[ x =~ regex ]]`, no `<( )`, no `select`, `coproc` or `time`, no aliases, no
  `~user`, no `$RANDOM` or `$SECONDS`.
- No job control: no `fg`, `bg`, `jobs` or Ctrl-Z. `&`, `wait` and `$!` work.
- `trap` runs only the `EXIT` trap; traps for signals are accepted and never run.
- At a terminal there is no line editing or history beyond what the terminal does itself, and
  no start-up file is read. The prompt takes `\u \h \w \W \$ \n` in `$PS1`.
- In a pipeline, a part that the shell runs itself and that does not end the pipeline writes
  everything before the next part reads: `while true; do echo y; done | head -1` does not end.
  With a program on the left it does: `yes | head -1`.
- A background loop or function sees the variables and functions, but not open descriptors
  above 2, nor traps.
- Messages for errors are bash's where the checks compare them, and close elsewhere.
