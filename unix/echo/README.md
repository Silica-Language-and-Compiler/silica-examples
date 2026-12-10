# unix/echo

`echo`, rewritten from scratch in Silica, with the options and escapes of GNU `echo`:

| Option | Meaning |
| ------ | ------- |
| `-n` | Leave out the newline at the end |
| `-e` | Expand the escapes below |
| `-E` | Do not (the default) |
| `--help`, `--version` | Print help or the version, when it is the only argument |

The letters combine (`-ne`), and the last of `-e` and `-E` wins. Anything else, `--` and `-x`
included, is text, and so is everything after the first text.

| Escape | Meaning |
| ------ | ------- |
| `\\` `\a` `\b` `\e` `\f` `\n` `\r` `\t` `\v` | Backslash, bell, backspace, escape, form feed, newline, carriage return, tab, vertical tab |
| `\c` | End the output here |
| `\0NNN`, `\NNN` | The byte with this octal value (up to three digits; `\NNN` starts with 1 to 7) |
| `\xHH` | The byte with this hexadecimal value (one or two digits) |

Any other backslash is printed as it is.

## Run it

There is nothing to install first. From the `silica-examples` root:

```console
$ silica run unix/echo -- -e 'one\ttwo\x21'
one	two!
```

The program itself is `unix/echo/.silica-build/echo/echo`, which you can run directly.

## How it works

[`main.silica`](main.silica) is the whole program. Unlike [`unix/ls`](../ls/) and
[`unix/mkdir`](../mkdir/) it asks nothing of the operating system but its arguments and
standard output, so it needs no C, and its name does not start with `dangerous_`.

An actor does the work, because a long argument list recurses deeply: `main` runs on the
operating system's stack (8 MB on most Linux systems), while an actor's grows as it needs to.

The output is gathered as a list of byte values, made into one string with `bytes_of`, and
printed with one `print`. Silica strings hold any byte, so `\0` prints a real NUL.

[`ci.sh`](ci.sh) compares the output byte for byte with bash's own `echo`, and checks the
escapes one by one.

## Differences from other `echo`s

- GNU `echo` behaves differently when `POSIXLY_CORRECT` is set. Silica cannot read environment
  variables, so this one does not.
- GNU `echo` exits 1 when it cannot write its output. Silica's `print` does not report that,
  so this one exits 0.
- bash's `echo` does not expand `\NNN` without the 0, and prints `--help` and `--version`.
- macOS's `/bin/echo` knows only `-n` alone and a `\c` at the end (even without `-e`). It
  prints `-e`, `-E` and groups like `-nn` as text.
