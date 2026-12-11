# unix/find

`find`, rewritten from scratch in Silica. It goes through folders and prints the files an
expression is true for. It is a subset of GNU `find` that only reads: it never changes a file or
runs a program.

| Part | What there is |
| ---- | ------------- |
| Links | `-P` (never follow, the default), `-H` (follow the starting points), `-L` (follow all) |
| Options | `-maxdepth N`, `-mindepth N`, `-depth`, `-xdev`, `-mount` |
| Names | `-name`, `-iname`, `-path`, `-wholename`, `-ipath` |
| What a file is | `-type f,d,l,p,s,b,c`, `-size [+-]N[bcwkMG]`, `-empty`, `-links`, `-inum`, `-samefile` |
| Times | `-mtime`, `-atime`, `-ctime` in days, `-mmin`, `-amin`, `-cmin` in minutes, `-newer` |
| Who may use it | `-perm MODE`, `-perm -MODE`, `-perm /MODE` (octal or symbolic), `-user`, `-group`, `-uid`, `-gid` |
| Actions | `-print`, `-print0`, `-prune`, `-quit`, and the tests `-true` and `-false` |
| Operators | `( )`, `!` and `-not`, `-a` and `-and` (or nothing), `-o` and `-or`, `,`, in this order of precedence |

The exit status is 0, or 1 when something could not be read or the command line was wrong.

## Run it

The program uses two extensions, which the first build installs into `ext/` (see
[`silica.bom`](silica.bom)). From the `silica-examples` root:

```console
$ silica run unix/find -- unix/cat unix/echo -name ext -prune -o -name '.?*' -prune -o -name '*.silica' -print
unix/cat/cat_format.silica
unix/cat/cat_options.silica
unix/cat/dangerous_cat.silica
unix/echo/main.silica
```

The program itself is `unix/find/.silica-build/find/find`, which you can run directly.

## How it works

| File | What it does |
| ---- | ------------ |
| [`dangerous_find.silica`](dangerous_find.silica) | `main`, and the `walker` actor that goes through the folders |
| [`find_options.silica`](find_options.silica) | The command line: words to tokens |
| [`find_parse.silica`](find_parse.silica) | The grammar of expressions: tokens to a program |
| [`find_tests.silica`](find_tests.silica) | Runs the program for a file |
| [`find_glob.silica`](find_glob.silica) | The patterns of `-name` and `-path` |
| [`find_mode.silica`](find_mode.silica) | The modes of `-perm` |
| [`find_text.silica`](find_text.silica) | Bytes and UTF-8 |
| [`silica.bom`](silica.bom) | The extensions, which a build installs |
| [`ci.sh`](ci.sh) | Searches small folders and checks output, messages and exit statuses |

`find` has no C of its own. The worker actor of the
[`path`](https://github.com/Silica-Language-and-Compiler/extension-path) extension lists folders
and looks at files. The `walker` casts it a request and goes on when the answer comes back.

**The expression** is parsed as a tree, but written out in the order it is evaluated, with skips
where `-a` and `-o` stop early: `-name x -o -type d` becomes *name x*, *if true skip 1*, *type d*.
Such a program is a plain list, which an actor can keep in its state.

**Looking at a file costs a system call**, so it is done only when a test needs it: the list of a
folder already has names and kinds. A test that needs more stops the program and says what it
needs; the walker finds it out and runs the program again. That is why actions only take effect
when the program comes to its end. `-name '*.c' -size +10k` looks at the `.c` files alone.

**Long lists** are kept by a second actor, the `shelf`. An actor's state is copied with every
message, so with the list of a folder of 30,000 files in it every step would be slow. The walker
gets 128 names at a time instead.

Under `-L` a folder that is the same as one it is in (same device and inode) is a loop: it is
reported and left out.

`main` waits in `wait_for_exit`, which reads standard input. That belongs to the caller, perhaps
a `while read` loop, so before the program starts the
[`io`](https://github.com/Silica-Language-and-Compiler/extension-io) extension moves it to
another descriptor and puts `/dev/null` in its place.

## Differences from GNU `find`

- Nothing that changes files, runs programs or formats output: no `-exec`, `-ok`, `-delete`,
  `-printf`, `-ls` or `-fprint`. Also no `-regex`, `-newerXY`, `-xtype`, `-lname`, `-daystart` and
  a few more. They are refused with a message.
- The files of a folder come in the byte order of their names. GNU takes them as the system
  gives them.
- Files are found by their whole paths, so nothing is seen below the longest path the system
  takes (1,024 bytes on macOS, 4,096 on Linux), where there is an error instead. A folder that is
  swapped for a link while `find` runs may be followed.
- `-user` and `-group` cannot tell that a name is unknown, which is an error in GNU `find`: no file
  is theirs. Names made of digits are always numbers.
- Times are whole numbers: no `-mtime 0.5`.
- A folder of so many files that their names take 64 MiB cannot be listed.
- Names are printed as they are, also to a terminal, and in messages in plain quotes. Patterns
  are always UTF-8, with `-iname` and the named classes knowing the letters of Latin, Greek and
  Cyrillic.
- There are no warnings, such as for `-maxdepth` after a test. Messages are in English only.
- A failure to write the output is not reported.
