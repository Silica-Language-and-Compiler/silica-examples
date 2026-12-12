# gpu/mnist

A small neural network that learns to read handwritten digits on a Mac's GPU, from the 60,000 images
of [MNIST](https://en.wikipedia.org/wiki/MNIST_database). It needs a Mac with Apple silicon. From the
`silica-examples` root (or `./get_data.sh` and `silica run .` inside this folder):

```console
$ gpu/mnist/get_data.sh
$ silica run gpu/mnist
device: Apple M4
epoch 1: 92.28% right while learning, 95.20% in the test
epoch 2: 96.30% right while learning, 96.78% in the test
...
epoch 8: 98.94% right while learning, 97.67% in the test
```

Then it draws three digits of the test, and the first that it got wrong. This is the 2, cut out:

```text
         ++#@@+.
        #@@@@@@@
       #@@@@+#@@+
      .@@@    #@+
      .@@    +@@.
              @@@.
            +@@#
           .@@@.
           +@@+
          #@@#
          @@@
         #@@+
        .@@#
        #@@+
       +@@#
       @@@           +++
       @@@@@@@@#+#@@@@@@
       #@@@@@@@@@@@@@@#+
        ++++#@@@+++
guess 2, is 2
```

The 10,000 images of the test are never learned from. The same network written with NumPy gets 97.65%
of them right.

## The data

**The images are not in this repository.** [`get_data.sh`](get_data.sh) downloads them, 11 MB, into
`__ignore__data/`, which git ignores, and checks the SHA-256 of each file. It takes them from a copy
kept for PyTorch, or else from one kept by Google; the two are the same. Run it once.

MNIST was made by Yann LeCun, Corinna Cortes and Christopher J.C. Burges from NIST's collections of
handwriting. Each image is 28 × 28 pixels of grey, with a label from 0 to 9.

## How it works

| File | What it does |
| ---- | ------------ |
| [`get_data.sh`](get_data.sh) | Downloads the images |
| [`dangerous_mnist.silica`](dangerous_mnist.silica) | `main`, and the `trainer` actor, which sends each request when the reply to the last has come |
| [`network.silica`](network.silica) | The network and its training, as kernels and commands for the GPU |
| [`picture.silica`](picture.silica) | Draws digits as text |
| [`silica.bom`](silica.bom) | The extension, which a build installs |
| [`platforms`](platforms) | Tells CI to run this example on macOS only |
| [`ci.sh`](ci.sh) | Downloads the images, and checks how many digits are read right |

The GPU is reached through [`extension-gpu`](https://github.com/Silica-Language-and-Compiler/extension-gpu).

1. `gpu@load_file` takes each file straight to the GPU, less its header. Silica never sees the images,
   but for the four it draws.
2. The network is `relu(x × w1) × w2`: 784 pixels and a 1, 128 hidden units, and a score for each of
   the ten digits. That is 101,760 weights.
3. It learns from 100 digits at a time. The kernel `read_images` picks them, in an order that is mixed
   anew for each epoch, and makes numbers from 0 to 1 of their pixels.
4. The kernel `judge` turns the scores into chances (softmax) and those into how far off they are.
   `matmul`, `transpose`, `map(:sign)` and `zip(:mul)` carry that back to the gradients, and the
   kernel `adam` moves the weights, with [Adam](https://arxiv.org/abs/1412.6980).
5. 100 such batches are one run, and six runs are an epoch. After each epoch the network reads all the
   digits of the test at once. What comes back to Silica is 8 bytes: two counts of right guesses.

Every run starts from the same weights and mixes the digits the same way, so a run on the same Mac
gives the same numbers. [`gpu/housing-prices`](../housing-prices/) is a smaller network, which tells a
number instead of one of ten kinds.

## Change it

`width`, `batch_size` and the kernels are in `network.silica`: `adam` has the learning rate. `epochs`
is in `dangerous_mnist.silica`.
