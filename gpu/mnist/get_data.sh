#!/usr/bin/env bash
# Downloads the MNIST digits (11 MB, 55 MB unpacked) into __ignore__data/ beside this script, which
# git ignores: the images are not part of this repository. What is there already is kept.
#
#   $ gpu/mnist/get_data.sh
#
# Each file must have the SHA-256 below, whichever of the two mirrors it comes from.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

mirrors=(
  https://ossci-datasets.s3.amazonaws.com/mnist
  https://storage.googleapis.com/cvdf-datasets/mnist
)
data=__ignore__data
mkdir -p "$data"
part="$data/download.part"
trap 'rm -f "$part" "$part.gz"' EXIT

right() { [ -f "$1" ] && [ "$(shasum -a 256 "$1" | cut -d' ' -f1)" = "$2" ]; }

fetch() { # fetch <file> <its SHA-256, unpacked>
  local mirror
  if right "$data/$1" "$2"; then echo "have $1"; return; fi
  for mirror in "${mirrors[@]}"; do
    echo "getting $1 from $mirror"
    curl -fsSL --retry 2 --max-time 120 -o "$part.gz" "$mirror/$1.gz" || continue
    gunzip -c "$part.gz" > "$part" || continue
    if right "$part" "$2"; then mv "$part" "$data/$1"; return; fi
    echo "that is not the file wanted" >&2
  done
  echo "could not get $1" >&2
  exit 1
}

fetch train-images-idx3-ubyte ba891046e6505d7aadcbbe25680a0738ad16aec93bde7f9b65e87a2fc25776db
fetch train-labels-idx1-ubyte 65a50cbbf4e906d70832878ad85ccda5333a97f0f4c3dd2ef09a8a9eef7101c5
fetch t10k-images-idx3-ubyte 0fa7898d509279e482958e8ce81c8e77db3f2f8254e26661ceb7762c4d494ce7
fetch t10k-labels-idx1-ubyte ff7bcfd416de33731a308c3f266cc351222c34898ecbeaf847f06e48f7ec33f2
