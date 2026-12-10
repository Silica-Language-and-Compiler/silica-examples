# unix/grep

`grep`, rewritten from scratch in Silica, with its own regular-expression engine. It takes GNU
`grep`'s options and prints GNU's messages:

| Options | Meaning |
| ------- | ------- |
| `-G`, `-E`, `-F` | Basic patterns (the default), extended patterns, fixed strings |
| `-e`, `-f` | Patterns from the command line, or from a file |
| `-i`, `-w`, `-x`, `-v` | Ignore case, whole words, whole lines, lines that do not match |
| `-c`, `-l`, `-L`, `-o`, `-q`, `-m NUM` | Print counts, file names, only the matches or nothing; stop after `NUM` lines |
| `-n`, `-b`, `-H`, `-h`, `-T`, `-Z`, `--label`, `--color` | What goes in front of a line, and how it looks |
| `-A`, `-B`, `-C`, `-NUM`, `--group-separator` | Lines around a match |
| `-r`, `-R`, `-d`, `-D`, `--include`, `--exclude`, `--exclude-from`, `--exclude-dir` | Folders, and which files in them |
| `-a`, `-I`, `--binary-files`, `-z`, `-s` | Binary files, lines that end in NUL, no error messages |

The exit status is 0 when a line was selected, 1 when none was, and 2 when there was an error.

## Run it

The program reads files and folders through three extensions, so install them into `ext/` first.
From the `silica-examples` root:

```console
$ bash unix/grep/ci-setup.sh        # silica install path, io and process, into unix/grep/ext
$ silica run unix/grep -- -nE 'fn (span|scan)\(' unix/grep/grep_match.silica
```

The program itself is `unix/grep/.silica-build/grep/grep`, which you can run directly.

## Regular expressions

POSIX basic and extended patterns with GNU's extensions: `\+`, `\?` and `\|` in basic ones,
`\<`, `\>`, `\b`, `\B`, `\w`, `\W`, `\s`, `\S`, intervals, bracket expressions with ranges and
classes, and back-references. Matches are leftmost, and the longest there. Text and patterns are
UTF-8, so `.` and a bracket expression match a whole character.

The compiler ([`grep_regex.silica`](grep_regex.silica)) turns the patterns into a small program
that reads bytes. The matcher ([`grep_match.silica`](grep_match.silica)) runs it as a DFA that
it builds as the text needs it. Once a table entry is made, reading a byte is one look in the
table, however complicated the pattern, so selecting lines takes time in proportion to the text:
about 0.2 seconds for 8 MB. `-o` and `--color` then run the DFA from each place a match could
start.

A pattern with back-references is not regular. The DFA picks the lines that could match, and a
backtracker decides, which some patterns can make very slow.

## How it works

| File | What it does |
| ---- | ------------ |
| [`dangerous_grep.silica`](dangerous_grep.silica) | `main`, and the `finder` actor that goes through the files and folders |
| [`grep_options.silica`](grep_options.silica) | The command line |
| [`grep_lines.silica`](grep_lines.silica) | Selecting and printing lines |
| [`grep_regex.silica`](grep_regex.silica), [`grep_match.silica`](grep_match.silica) | The regular expressions |
| [`grep_cells.silica`](grep_cells.silica) | The matcher's working memory, and the map of it |
| [`grep_text.silica`](grep_text.silica) | Bytes, UTF-8 and numbers |
| [`grep_glob.silica`](grep_glob.silica) | `--include` and `--exclude` |
| [`ci-setup.sh`](ci-setup.sh) | Installs the extensions |
| [`ci.sh`](ci.sh) | Searches small files and checks output, messages and exit statuses |

`grep` has no C of its own. Three extensions, each with a worker actor, make the system calls:
[`io`](https://github.com/Silica-Language-and-Compiler/extension-io) opens and reads files,
[`path`](https://github.com/Silica-Language-and-Compiler/extension-path) lists folders, and
[`process`](https://github.com/Silica-Language-and-Compiler/extension-process) looks up `$TERM`
for `--color=auto`. The `finder` casts one of them a request and goes on when the answer comes
back; it has at most one file open, and closes it before the next item. A file comes
in pieces of at most 1 MiB; what is kept between two pieces is the start of a line that is not
complete, and the lines `-B` may want.

For each piece the matcher allocates a buffer in a region, compiles the patterns into it and
works there in place: the region is gone when the piece is done. A buffer is what makes this
fast, since Silica's other values never change.

`main` waits in `wait_for_exit`, which reads standard input. That is `grep`'s data, so before the
program starts `extension-io` moves it to another descriptor and puts `/dev/null` in its place.

## Differences from GNU `grep`

- No `-P`, no `GREP_COLORS`, and no warnings about stray backslashes.
- The locale is always UTF-8. Every character beyond ASCII counts as part of a word for `-w`,
  `\<`, `\>`, `\b` and `\B`; the named classes know the common scripts; and `-i` knows Latin,
  Greek and Cyrillic letters.
- The patterns together may have about 60,000 instructions, which is some 5,000 words of `-F -f`.
- With `-m` on standard input, the lines after the last one are not left for the next program.
- A failure to write the output is not reported.
