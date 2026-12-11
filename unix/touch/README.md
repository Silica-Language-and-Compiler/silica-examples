# unix/touch

`touch`, rewritten from scratch in Silica: it sets the times of files, and makes those that are
not there. It takes every option of GNU `touch` and prints GNU's messages:

| Option | Meaning |
| ------ | ------- |
| `-a`, `--time=access` (or `atime`, `use`) | Change only the access time |
| `-m`, `--time=modify` (or `mtime`) | Change only the modification time |
| `-c`, `--no-create` | Make no files |
| `-h`, `--no-dereference` | Change a symbolic link itself. Makes no files |
| `-d STRING`, `--date=STRING` | Use this date instead of now (see below) |
| `-t [[CC]YY]MMDDhhmm[.ss]` | Use this local time instead of now |
| `-r FILE`, `--reference=FILE` | Use the times of `FILE` instead of now. With `-d`, what `-d` is relative to |
| `-f` | Nothing |
| `--help`, `--version` | Print help or the version |

The file `-` is whatever standard output goes to. Short options combine (`-cm`), long ones may be
shortened (`--ref`), options may follow the files, and `--` ends them. The exit status is 0 when
every file was touched, else 1.

## Dates

`-d` understands these, in small or capital letters, and refuses anything else:

| Part | Forms |
| ---- | ----- |
| Seconds from 1970 | `@1700000000`, `@-1.5`, on its own |
| Date | `2026-01-31`, `2026/01/31`, `20260131` |
| Time of day | `9:30`, `09:30:15`, `09:30:15.25`, after the date with a space or a `T` |
| Time zone | After the time: `Z`, `UTC`, `GMT`, `+05`, `+0530`, `-05:00`. Without one, local time |
| Relative | `now`, `today`, `tomorrow`, `yesterday`, `2 hours ago`, `+1 day`, `-90sec`, `next month`, `last week` |

A relative unit is `second`, `minute`, `hour`, `day`, `week`, `fortnight`, `month` or `year`,
with an `s` or not; `sec` and `min` will do too. Days, weeks, months and years go by the calendar, so
`2026-03-07 12:00 +1 day` is noon the next day even when the clocks change that night. A date
with no time of day is its midnight.

## Run it

The system calls come from three extensions, which the first build installs into `ext/`
(see [`silica.bom`](silica.bom)). From the `silica-examples` root:

```console
$ silica run unix/touch -- -d '2026-01-31 09:30' notes
$ ls -l notes
-rw-r--r--  1 sam  staff  0 Jan 31  2026 notes
```

The program itself is `unix/touch/.silica-build/touch/touch`, which you can run directly.

## How it works

| File | What it does |
| ---- | ------------ |
| [`dangerous_touch.silica`](dangerous_touch.silica) | `main`, and the `toucher` actor that works out the times and touches one file after another |
| [`touch_options.silica`](touch_options.silica) | The command line |
| [`touch_date.silica`](touch_date.silica) | Reading `-t` and `-d`, and the calendar |
| [`silica.bom`](silica.bom) | The extensions, which a build installs |
| [`ci.sh`](ci.sh) | Touches files in a scratch folder and checks their times, the messages and the exit statuses |

This example has no C of its own. Each extension runs its C wrapper in an FFI worker:

| Extension | What it does here |
| --------- | ----------------- |
| `fs` (v0.2.0 or later) | `:touch`: makes a file and sets its times |
| `path` | The times of `-r`'s file (`:stat`) and the local time zone (`:utc_offsets`) |
| `io` | Keeps `wait_for_exit` off standard input |

The current time is left to the system (`UTIME_NOW`), because then anyone who may write to a
file may touch it. Other times can only be set by its owner.

**Local time.** `path` can tell the time zone's offset at a given time, but `-t` and `-d` need
the opposite: the time, from what the clock shows. The `toucher` asks for the offsets a day
before and a day after, which gives two times it may be, and then asks for the offsets at those
two. The one at which the clock does show that is the time. In the hour that clocks skip in
spring neither does, and the date is refused, as by GNU; of an hour that comes twice, it takes
the first.

## Differences from GNU `touch`

- `-d` has no names of months and weekdays, no `1/31/2026`, no `am` and `pm`, no time zones by
  name but UTC, and no `noon`, `first` or `third`.
- A signed number before a unit is always that many units: in `10:00 +1 day`, GNU takes `+1` for a
  time zone.
- Relative times, such as `1 hour ago`, are counted from now in milliseconds, not nanoseconds.
- Times must be between 1677 and 2262.
- A file that is there is not opened first. GNU does that, and so may touch a device's driver.
- Names in messages are printed as they are, in plain quotes, and messages are in English only.
