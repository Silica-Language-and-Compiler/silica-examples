# gpu/linear-regression

Learns a linear model from a million rows on a Mac's GPU, by gradient descent. It needs a Mac with
Apple silicon. From the `silica-examples` root:

```console
$ silica run gpu/linear-regression
device: Apple M4
rows:   1000000
steps:  5
  loss: 0.1315949
steps:  10
  loss: 0.0842363
...
steps:  40
  loss: 0.0834021
weight a:  2.4999761
weight b:  -1.2504127
weight c:  0.7494110
intercept: 4.0006060
GPU time:  66 ms
```

The data is made with `y = 2.5 a - 1.25 b + 0.75 c + 4`, give or take up to a half, so those are the
weights to find. The loss is the mean squared error. It cannot go much below 1/12, about 0.0833,
which is that of the noise alone.

## How it works

| File | What it does |
| ---- | ------------ |
| [`dangerous_linear_regression.silica`](dangerous_linear_regression.silica) | `main`, and the `trainer` actor, which sends each request when the reply to the last has come |
| [`training.silica`](training.silica) | The data's kernel, and the training steps as commands for the GPU |
| [`silica.bom`](silica.bom) | The extension, which a build installs |
| [`platforms`](platforms) | Tells CI to run this example on macOS only |
| [`ci.sh`](ci.sh) | Checks the weights and the loss |

Silica has no GPU support of its own. [`extension-gpu`](https://github.com/Silica-Language-and-Compiler/extension-gpu)
adds it, with an FFI worker actor over Metal, so this example has no C of its own. Its main module is
named `dangerous_linear_regression` because Silica requires that of a module that uses a `dangerous_*`
one. `training` only writes commands down, so it needs no such name.

1. The trainer makes eight buffers and compiles a kernel, written in Metal Shading Language, that
   makes the data: one thread for each row.
2. One training step is four commands, all ready-made in the extension: `matmul` gives the model's
   guesses, `zip(:sub, ...)` how far off they are, a second `matmul`, with the data turned on its
   side, the gradient, and `axpy` moves the weights.
3. Five steps, and a `dot` that adds up the squares for the loss, are joined with `concat` into one
   run, so the GPU goes through them without waiting for the program. Nothing but the loss (4 bytes) comes back after a run, and the weights (16 bytes) at
   the end.

[`ml-linear-regression`](../../ml-linear-regression/) fits a line on the CPU, from a file.

## Change it

- **Your own data:** make the `x` and `y` buffers with `gpu@load_file`, from files of `float32`
  numbers, and drop the kernel. `x` is row after row, with a 1 at the end of each.
- **Other sizes:** `rows` and `columns` are in `training.silica`. The learning rate in `one_step`, the
  1000000.0 in `tell_loss` and the buffers read at the end follow from them.
