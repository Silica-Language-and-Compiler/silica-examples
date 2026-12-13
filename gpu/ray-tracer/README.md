# gpu/ray-tracer

Draws a field of glass, metal and matte spheres on a Mac's GPU, by tracing 133 million rays. Four
actors each draw a strip of the picture, under a supervisor that starts one again when it crashes.
It needs a Mac with Apple silicon. From the `silica-examples` root (or `silica run .` inside this
folder):

```console
$ silica run gpu/ray-tracer
device:    Apple M4
spheres:   282
picture:   960 x 540, 256 rays a pixel
tiles:     4 actors under a supervisor, one strip each
restart:   tile_2 crashed; the supervisor started it again, and its job is sent again
rays:      64 of 256
rays:      128 of 256
rays:      192 of 256
rays:      256 of 256
light:     0.5647060 on average, from 0 to 1
saved:     gpu/ray-tracer/__ignore__picture.ppm
GPU time:  8971 ms
```

The `restart` line may come before or after the first `rays` line. Standard error gets the crash
report, which is meant to be there. The picture is a PPM file, which Preview opens. This is it:

![Spheres of glass, metal and matte colours on a grey plain, under a pale sky](picture.jpg)

Git ignores the saved picture. Every run draws the same one: on the same Mac, the same to the byte.

## How it works

| File | What it does |
| ---- | ------------ |
| [`dangerous_ray_tracer.silica`](dangerous_ray_tracer.silica) | `main`, the actors and the supervisor |
| [`kernels.silica`](kernels.silica) | The tracer, as Metal source, and the sizes the other modules share |
| [`scene.silica`](scene.silica) | Where the spheres are, what they are made of, and the camera |
| [`picture.jpg`](picture.jpg) | The picture, for this README |
| [`silica.bom`](silica.bom) | The extension, which a build installs |
| [`platforms`](platforms) | Tells CI to run this example on macOS only |
| [`ci.sh`](ci.sh) | Checks the crash and the restart, and the picture |

The GPU is reached through [`extension-gpu`](https://github.com/Silica-Language-and-Compiler/extension-gpu).

### The actors

```text
director ──cast──▶ tile_0 .. tile_3     a job: the next 8 passes over the tile's strip
tile_k   ──run───▶ GPU worker ──reply──▶ tile_k
tile_k   ──cast──▶ director             the job is done
studio (supervisor) ──report──▶ sink ──cast──▶ director    a tile crashed, and was started again
```

1. The **director** compiles the kernels and makes the buffers: the spheres, a sum of colours for
   each pixel, the picture and the light of each pixel. Then it gives each tile its first job.
2. Each **tile** is a strip of 135 rows. A job is everything the tile needs: the handles and which
   passes to make. Its eight passes go to the GPU as one run, and the reply comes back to the tile,
   not the director. A tile keeps nothing but which strip it is, so a new one can take over at once.
3. The tiles are the children of **`Studio`**, a supervisor: one for one, each restarted on its own
   under the same name, at most three times in a minute.
4. **tile_2 has a bug on purpose.** It cannot take the first try of its second job, and divides by
   zero. Silica ends that actor alone. The FailureReporter writes the crash to standard error, the
   supervisor starts tile_2 again, and the supervisor's **sink** tells the director, which sends the
   job again. The crash comes before anything is sent to the GPU, so no work is lost or made twice,
   and the picture is the same as without it. Set `crash_once` to `false` to leave it out.
5. When every strip has its 256 rays, the director runs `finish`, which turns the sums into the
   bytes of the picture, and `reduce(:sum)` adds up the light. A 15-byte header was written at the
   start of that buffer first, so `save_file` writes the whole file straight from the GPU. Nothing
   but 4 bytes comes back to Silica.

There is one GPU worker, and it takes runs one at a time, so the four tiles share the GPU but do not
make it faster. What they bring is that a strip is a unit of work that can fail and be redone by
itself.

### The tracer

It is the one of Peter Shirley's [Ray Tracing in One Weekend](https://raytracing.github.io/books/RayTracingInOneWeekend.html),
in Metal, with a thread for each pixel:

- A ray starts at a random point of the lens, which makes the depth of field: what is 10 away is sharp.
- At each sphere it hits, it is scattered: in a random direction from matte, mirrored from metal,
  more or less blurred by its `fuzz`, and through glass or off it, as Schlick's approximation says.
  The big glass sphere has a hollow sphere inside it, of negative radius, which makes it a bubble.
- After 10 bounces a ray is black. A ray that misses everything takes the colour of the sky, white
  below and blue above, which is the only light.
- Random numbers come from a hash (PCG) of the pixel, the pass and the sample, so nothing is
  kept between passes but the sums.

Every ray is tested against all 282 spheres. That makes it simple, and slow: twice the spheres take
twice the time.

## Change it

- **The scene:** `scene.silica`. The field of small spheres comes from a seeded generator: change
  the seed for another field. The camera is at the end.
- **Quality and time:** `passes` and `samples_per_pass` are in `kernels.silica`, and
  `passes_per_job` in `dangerous_ray_tracer.silica` (`passes` must be a multiple of it).
  `max_depth` is the most bounces.
- **The size:** `width`, `height`, `strip_rows` and `header` in `kernels.silica` go together, and so
  does the 518400.0, the number of pixels, in `say_light`.
- **The crash:** `crash_once` and `crash_strip` in `dangerous_ray_tracer.silica`.
