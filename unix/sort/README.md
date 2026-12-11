# unix/sort

`sort`, rewritten from scratch in Silica. It orders lines as GNU `sort` does in the C locale, by
their bytes, and prints GNU's messages:

| Option | Meaning |
| ------ | ------- |
| `-n`, `-g`, `-h` | Compare numbers: plain, with exponents (`1e3`), with suffixes (`2K`, `1G`) |
| `-M`, `-V` | Compare months (`JAN`), versions (`file2` before `file10`) |
| `--sort=WORD` | The same, by name: `numeric`, `general-numeric`, `human-numeric`, `month`, `version` |
| `-f`, `-d`, `-i`, `-b` | Ignore case; all but blanks, letters and digits; unprintable bytes; leading blanks |
| `-r` | Reverse the order |
| `-k F[.C][OPTS][,F[.C][OPTS]]` | Sort by a key, from a field and character to another; several may be given |
| `-t BYTE` | The byte between fields (`\0` for NUL), in place of blanks |
| `-s` | Leave lines whose keys are equal in the order they came |
| `-u` | Print only the first of lines that are equal |
| `-c`, `-C` | Check that the input is sorted, and say where it is not, or (`-C`) do not |
| `-m` | Merge files that are sorted already |
| `-z` | Lines end in NUL, not newline |
| `-S`, `-T`, `--parallel`, `--batch-size`, `--compress-program` | Accepted and ignored: they only tune GNU's |
| `--help`, `--version` | Print help or the version |

All have GNU's long names, which may be shortened (`--rev`). Options may follow the files, and
`--` ends them. With no file, or for `-`, it reads standard input. The exit status is 0 when all
is well, 1 when `-c` or `-C` finds lines out of order, and 2 when something went wrong.

## Run it

The program reads and writes through
[`extension-io`](https://github.com/Silica-Language-and-Compiler/extension-io), which
the first build installs into `ext/` (see [`silica.bom`](silica.bom)). From the `silica-examples` root:

```console
$ printf 'pear 10\nfig 9\napple 10\n' | silica run unix/sort -- -k2,2n -k1,1
fig 9
apple 10
pear 10
```

The program itself is `unix/sort/.silica-build/sort/sort`, which you can run directly.

## How it works

| File | What it does |
| ---- | ------------ |
| [`dangerous_sort.silica`](dangerous_sort.silica) | `main`, and the `sorter` actor that reads the files |
| [`sort_options.silica`](sort_options.silica) | The command line and the keys of `-k` |
| [`sort_lines.silica`](sort_lines.silica) | Sorting, merging, checking and writing lines |
| [`sort_compare.silica`](sort_compare.silica) | Finds the keys in a line and compares two lines |
| [`sort_number.silica`](sort_number.silica), [`sort_version.silica`](sort_version.silica) | The orders of `-n`, `-g` and `-h`, and of `-V` |
| [`sort_cells.silica`](sort_cells.silica) | The working memory, and what is where in it |
| [`sort_text.silica`](sort_text.silica) | Bytes and strings |
| [`silica.bom`](silica.bom) | The extension, which a build installs |
| [`ci.sh`](ci.sh) | Sorts files and checks output, messages and exit statuses |

The whole input is read into one string, which never changes. What is sorted is a list of line
numbers, in one mutable buffer that is made to measure: six `int64` cells a line. The merge sort
goes from runs of one line to runs of two, four and so on, between two copies of that list, and
skips pairs of runs that are in order already. `-m` uses the same merge on the files.

For each line the buffer also holds a number made from the first key: for text its first seven
bytes, for `-n` the value to three decimal places. Most comparisons need only those two numbers.
Only when they are equal, and say that there is more to the key, are the keys compared in full.

Numbers are never converted to floating point. They are compared digit by digit, so they may be
as long as you like, and `-g` has no rounding.

On an M-series Mac, 100,000 lines (2.4 MB) take about 0.3 seconds. 1,000,000 (24 MB) take 2.8
seconds and 130 MB of memory.

`main` waits in `wait_for_exit`, which reads standard input, and that is `sort`'s data. So
`extension-io` moves standard input to another descriptor before `main` starts.

## Differences from GNU `sort`

- The order is always that of the C locale, whatever `LC_ALL` says.
- There is no `-o`, as `extension-io` cannot open a file for writing yet. Redirect the output, but
  not to a file being sorted: the shell empties that first.
- There is no `-R`, `--random-source`, `--files0-from` or `--debug`.
- The input must fit in memory: there are no temporary files.
- `-c` reads all of its input, even when the first lines are out of order.
- `-g` compares the exact decimal values, where GNU rounds them to a `long double`, so two that GNU
  finds equal may differ. It does not read hexadecimal numbers.
- The old `+1 -2` way to give a key is not understood.
- Names in messages are printed as they are, and messages are in English only.
