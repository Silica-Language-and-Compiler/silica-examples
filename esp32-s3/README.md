# ESP32-S3 examples

Programs for the ESP32-S3 board with no operating system. Pin numbers and the tested board (a BYU-I eBadge v4.0) are described in the compiler repository's [board pack](https://github.com/Silica-Language-and-Compiler/silica/tree/main/compiler/src/emitter/ESP32-S3_raw/board), whose README also lists what each program checks and its expected result.

| Folders | Hold |
| ------- | ---- |
| `silica_16_*` to `silica_37_*` | Silica programs that drive the board through device workers: UART, USB console, GPIO, buttons, LEDs, buzzer, display and accelerometer |
| `asm_*` | Bring-up programs in hand-written Xtensa assembly, which check the runtime and the board without the compiler |

The programs in [`general/`](../general/) named `silica_*` also run on the board.

## Run one

The build and run tools, the runtime and the device drivers are in the compiler repository, so clone it beside this one:

```console
$ git clone https://github.com/Silica-Language-and-Compiler/silica.git
$ git clone https://github.com/Silica-Language-and-Compiler/silica-examples.git
$ silica/compiler/src/emitter/ESP32-S3_raw/board/tools/run_app.sh silica_21_device_led_row
```

`run_app.sh` takes a folder name from this repository, or a path to a folder. If this repository is not beside `silica`, set `SILICA_EXAMPLES_DIR` to its path. Add `--build-only` to build the image without a board. `run_app.sh --help` lists the options and the tools it needs (the ESP32-S3 cross compiler, Espressif's Xtensa toolchain, and Python with esptool).

A folder's `extra_sources.txt` lists the library modules the program is compiled with, one path per line, relative to `silica/compiler/`. Its `expected.scout`, when present, holds the expected output and exit status.
