# gpu/housing-prices

A small neural network that learns house prices on a Mac's GPU, from real data: the
[California Housing Prices](https://www.kaggle.com/datasets/camnugent/california-housing-prices)
dataset on Kaggle. It needs a Mac with Apple silicon. From the `silica-examples`
root (or `silica run .` inside this folder):

```console
$ silica run gpu/housing-prices
device:    Apple M4
districts: 16347 to train on
           4086 to test on
epoch 250: off by $54502 in training, $55888 in the test
epoch 500: off by $51823 in training, $53905 in the test
...
epoch 2000: off by $47890 in training, $51372 in the test
guess $219328, price $218100
guess $321458, price $275000
guess $446699, price $454300
guess $242234, price $201200
guess $95252, price $92300
always saying the mean price is off by $115162
the network is off by $51372
GPU time: 1008 ms
```

"Off by" is the root of the mean squared error. The test districts are never trained on. On the same
split a linear model, fitted with NumPy, is off by $65,630.

## The data

[`housing.csv`](housing.csv) is the file from Kaggle, unchanged (version 1, SHA-256 `8a3727f4…685e`).
Its license there is [CC0: Public Domain](https://creativecommons.org/publicdomain/zero/1.0/). Each
of its 20,640 rows is a district of California in the census of 1990: where it is, the age of its
houses, its rooms, bedrooms, people and households, its median income, how near the ocean it is, and
the median price of a house, which is what the network learns to tell.

- 207 districts do not say how many bedrooms they have, and are skipped.
- Every fifth of the others is for the test.
- Prices stop at $500,001 in the data, so the network cannot learn what dearer houses cost.
- These are prices of 1990. The network is an example, not a way to value a house.

## How it works

| File | What it does |
| ---- | ------------ |
| [`dangerous_housing_prices.silica`](dangerous_housing_prices.silica) | `main`, and the `trainer` actor, which sends each request when the reply to the last has come |
| [`csv.silica`](csv.silica) | Reads the CSV and splits it |
| [`network.silica`](network.silica) | The network and its training, as kernels and commands for the GPU |
| [`housing.csv`](housing.csv) | The data |
| [`silica.bom`](silica.bom) | The extension, which a build installs |
| [`platforms`](platforms) | Tells CI to run this example on macOS only |
| [`ci.sh`](ci.sh) | Checks the split and how good the network gets |

The GPU is reached through [`extension-gpu`](https://github.com/Silica-Language-and-Compiler/extension-gpu).

1. `gpu@load_file` loads the CSV, `gpu@read` gives it to Silica as a string, and `csv` turns each
   district into ten whole numbers.
2. On the GPU, kernels turn those into 14 inputs: five say how near the ocean the district is, the
   counts become logarithms, and the eight plain numbers are scaled to mean 0 and deviation 1. The
   scale comes from the training districts only.
3. The network is `relu(x × w1) × w2`, with 64 hidden units: 960 weights.
4. An epoch goes over all the training districts. `matmul`, `map(:relu)` and `zip(:sub)` give the
   guesses and how far off they are. Three more `matmul`s, one of them with `x` turned on its side, carry
   that back to the two gradients, with `map(:sign)` as the slope of `relu`. A kernel of the example's own then moves
   the weights, with [Adam](https://arxiv.org/abs/1412.6980).
5. 250 epochs, and the score after them, are one run. What comes back is 52 bytes.

Every run starts from the same weights, so a run on the same Mac gives the same numbers.

## Change it

`width` and the kernels are in `network.silica`: `adam` has the learning rate, and `last_epoch` is in
`dangerous_housing_prices.silica`.
