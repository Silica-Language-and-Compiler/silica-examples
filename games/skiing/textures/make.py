#!/usr/bin/env python3
"""Makes textures.rgba, the one file of pictures the skiing game loads, from CC0 materials.

    $ python3 games/skiing/textures/make.py

It downloads seven pictures of three materials (needs curl and Pillow), shrinks each to 512 x 512
and packs them into seven layers of RGBA, 4 bytes a pixel, row after row, layer after layer:
the layout of a `texture2d_array` that `gpu@write_texture` or a kernel can fill at once.

    layer  r g b               a
    0      snow colour         snow roughness
    1      snow normal x y, ao snow height
    2      fine snow normal x y, ao (1)   fine snow height
    3      rock colour         rock roughness
    4      rock normal x y, ao (1)        rock height
    5      bark colour         bark roughness
    6      bark normal x y, ao (1)        bark height

Normals are OpenGL's (+y up the picture); the kernel makes z from x and y.
"""
import io, os, subprocess, sys
from PIL import Image

SIDE = 512
HERE = os.path.dirname(os.path.abspath(__file__))
AMBIENT = "https://ambientcg.com/get?file={0}_1K-JPG.zip"
HAVEN = "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/{0}/{0}_{1}_1k.jpg"

def fetch(url):
    return subprocess.run(["curl", "-sfL", url], check=True, capture_output=True).stdout

def from_zip(asset, part):
    import zipfile
    z = zipfile.ZipFile(io.BytesIO(fetch(AMBIENT.format(asset))))
    return Image.open(io.BytesIO(z.read(f"{asset}_1K-JPG_{part}.jpg")))

def from_haven(asset, part):
    return Image.open(io.BytesIO(fetch(HAVEN.format(asset, part))))

def gray(im):
    return im.convert("L").resize((SIDE, SIDE), Image.LANCZOS)

def rgb(im):
    return im.convert("RGB").resize((SIDE, SIDE), Image.LANCZOS)

def layer(color, alpha):
    r, g, b = color.split()
    return Image.merge("RGBA", (r, g, b, alpha))

def normal_layer(normal, ao, height):
    x, y, _ = rgb(normal).split()
    return Image.merge("RGBA", (x, y, ao, height))

def white():
    return Image.new("L", (SIDE, SIDE), 255)

def main():
    snow = lambda p: from_zip("Snow010A", p)
    fine = lambda p: from_zip("Snow005", p)
    layers = [
        layer(rgb(snow("Color")), gray(snow("Roughness"))),
        normal_layer(snow("NormalGL"), gray(snow("AmbientOcclusion")), gray(snow("Displacement"))),
        normal_layer(fine("NormalGL"), white(), gray(fine("Displacement"))),
        layer(rgb(from_haven("rock_face", "diff")), gray(from_haven("rock_face", "rough"))),
        normal_layer(from_haven("rock_face", "nor_gl"), white(), gray(from_haven("rock_face", "disp"))),
        layer(rgb(from_haven("pine_bark", "diff")), gray(from_haven("pine_bark", "rough"))),
        normal_layer(from_haven("pine_bark", "nor_gl"), white(), gray(from_haven("pine_bark", "disp"))),
    ]
    with open(os.path.join(HERE, "textures.rgba"), "wb") as out:
        for im in layers:
            out.write(im.tobytes())
    print(f"{len(layers)} layers of {SIDE} x {SIDE} in textures.rgba")

if __name__ == "__main__":
    sys.exit(main())
