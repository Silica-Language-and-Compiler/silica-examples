# games/skiing

Downhill skiing on a mountain with no end, in a native window, ray-marched on the GPU at 60 frames
a second, with photographed snow, rock and bark. A groomed piste winds down a valley between pine
forests and snowy ridges; down its first 2 km a course of red and blue gates waits for a time, and
every 400 m a kicker throws you into the air. Nothing of the mountain is stored: the height of the
snow and what grows on each 8 m of it are worked out from whole numbers, by Silica for the skier
to run into and by a Metal kernel for every ray of every frame, and the two agree. It needs a Mac
with Apple silicon, and a desktop session to show its window in. From the `silica-examples` root:

```console
$ silica run games/skiing
```

![A skier in a red jacket seen from behind on a groomed piste at midday, a red gate flag to the right, pine forest on both sides and snowy mountains down the valley; the clock at the top left, the speed at the bottom right](picture.jpg)

You stand at the top in the morning sun. Press W to push off, and the clock starts. Pass between
the two poles of each gate; a gate missed costs 3 s, added at the finish arch 2 km down. After that
the mountain goes on, with its forests, its rocks and its kickers, for as long as you like. Under
the picture, the status line says how far down you are, the gates passed and missed, your falls,
your longest flight, the light and the view; the line under it shows the keys, and the frames a
second.

## How to play

| To | Do |
| -- | -- |
| Push off, and go faster | W tucks you into a crouch: less air holds you back, but you turn less |
| Turn | A and D carve left and right; the faster you go, the wider the turn, and a turn costs a little speed |
| Slow down, stop | S brakes hard |
| Jump | Space, on the snow. Off a kicker you fly by yourself |
| Spin | A and D in the air. Land facing the way you fly, or you fall; each whole turn landed is named |
| Look around | Drag: sideways turns the view about you, up and down raises and lowers it. Moving on, it swings back behind you |
| Zoom | Scroll |
| Change the view | V: behind, low and close, from high behind, through the goggles |
| Change the light | T: morning, midday, evening, snowfall, and round again |
| Start again | R: back to the top, with a new clock |

The arrow keys work as W, A, S and D do. A pine or a rock in your way throws you: you slide to a
stop on your side and are back on your feet in the middle of the piste 2.2 s later, which costs
time but not the run. So does a landing too hard (coming down more than 11 m/s faster than the
slope falls away) or the wrong way round. Low branches reach out further than high ones, and you
can jump a small rock. Closing the window or Cmd-Q ends the program.

## The self-test

A game waits for a player, so CI runs it with `--self-test` instead:

```console
$ silica run games/skiing -- --self-test /tmp/skiing.png
self-test: the window is up, and the GPU draws the slope, with its textures: 800 x 450 pixels a frame
self-test: the GPU and Silica work out the same mountain: 4096 cells alike, with 1712 pines and 157 rocks, heights to the centimetre
self-test: tucked from the top, after 5 s a skier does 42 km/h, 29 m down
self-test: off the kicker at 72 km/h: 1.4 s in the air, down 29 m past the lip, on their feet
self-test: straight at a pine at 36 km/h: a fall, 9.0 m on
self-test: W: the skier pushes off and tucks
self-test: after 6.6 s it does 54 km/h, 51 m down the slope
self-test: 415 frames drawn while it ran: 62.5 frames a second
self-test: A carves it 21 degrees to the left; S brakes
self-test: it stops 22.3 m on; D turns it back down the slope, W, and then Space
self-test: Space: a jump of 0.8 s, and down on its feet; T: the light turns to midday; W again
self-test: 919 frames ray-marched and drawn
self-test: a frame takes 23.55 ms from the GPU run to the canvas: 11.45 ms on the GPU, 22.96 ms until its picture is back
self-test: a tick (skier, camera, sending) takes 0.13 ms
self-test: snapshot of the window in /tmp/skiing.png
self-test: passed
```

The window opens and plays by itself for about 20 seconds, then the program exits with 2. A
program cannot press real keys, so the self-test hands the game's event handler the events a
player's keys would send, and from there everything is what a player gets: the same code skis, the
timer steps the world, and the frames really are ray-marched and drawn. The picture above is its
snapshot. Each step waits for what the skier does (turned 20 degrees, standing still, facing
down the slope again), not for a number of ticks, so a slow machine, whose ticks come late, runs
the same test. While it runs, the keys and the mouse of whoever sits at the Mac are let be.

Its second line is the check that matters most: a kernel, `probe`, writes what the GPU makes of the
64 by 64 cells around the skier (what stands on each, and the height of the snow at its corner),
and the test compares each with what `slope.silica` says. The next three are runs worked out apart
from the game, through `skier@step` alone: a tucked skier let go at the top, a skier taking the
kicker at 700 m at 72 km/h, and a skier sent straight at the first pine past the edge of the
piste. The times are those of an M4. Without a file name the snapshot goes to
`/tmp/silica-skiing-self-test.png`. On a Mac where no one is logged in it prints
`self-test: skipped, there is no window server` and exits with 2.

## How it works

| File | What it does |
| ---- | ------------ |
| [`dangerous_skiing.silica`](dangerous_skiing.silica) | `main`: starts the gui and GPU workers and the game, asks for the window, the kernels and the textures |
| [`game.silica`](game.silica) | The `game` actor: every event and every reply comes to it; the keys, the ticks, the frames, the self-test |
| [`slope.silica`](slope.silica) | The mountain from whole numbers: the height of the snow, the winding piste, what stands on each cell, the gates and the kickers |
| [`skier.silica`](skier.silica) | How the skier carves, tucks, brakes, flies, lands and falls, and what they run into |
| [`run.silica`](run.silica) | The clock, the gates, the falls, the jumps, and what is said of them |
| [`camera.silica`](camera.silica) | Where the eye is for each of the four views |
| [`frame.silica`](frame.silica) | The numbers each frame is drawn from: the eye, the skier, the trail and the gates |
| [`hud.silica`](hud.silica) | The window as `gui` commands, the status line, the clock, the speed and the messages |
| [`maths.silica`](maths.silica) | Square root, sine, cosine, smoothstep and the conversions Silica lacks |
| [`kernels.silica`](kernels.silica) | The renderer, as Metal source, and the size of the picture |
| [`textures/textures.rgba`](textures/) | The snow, rock and bark pictures, seven layers of 512 x 512 |
| [`textures/make.py`](textures/make.py) | Makes `textures.rgba` again from the photographs it downloads |
| [`picture.jpg`](picture.jpg) | The self-test's snapshot, for this README |
| [`silica.bom`](silica.bom) | The extensions, which a build installs |
| [`platforms`](platforms) | Tells CI to run this example on macOS only |
| [`ci.sh`](ci.sh) | Runs the self-test, and checks its lines, that frames kept coming, and the snapshot |

Two extensions do what Silica has no built-in way to do, each with FFI workers over a little C, so
this example has no C of its own:
[`extension-gui`](https://github.com/Silica-Language-and-Compiler/extension-gui) for the window,
the canvas, the mouse, the keys and the timer, and
[`extension-gpu`](https://github.com/Silica-Language-and-Compiler/extension-gpu) for Metal.

### A mountain from whole numbers

The ground falls 0.3 m for every metre down the valley. The middle of the piste wanders from side
to side by noise on lattices of 512 m and 128 m along the valley; the piste is 60 m wide, and beyond
it the snow rises into banks, rough with bumps, and from 120 m out into ridges of gradient noise
300 m high, bent by more noise so that they do not line up. Gentle rollers run across everything.
Every 400 m a kicker crosses the middle of the piste: a ramp of 14 m up to a lip 2 m high.

The ground is cut into cells of 8 m. `slope@object` turns a cell's two numbers into a number of 24
bits with sums and products that keep their low 32 bits, as a `uint` does on the GPU, and decides
from it, and from how far the cell is from the middle of the piste, whether a pine or a rock stands
there, where in the cell, and how big. Pines grow thickly from 6 m past the edge of the piste, thin
out high on the mountain and stop; on the piste a few stand near its edges, never within 12 m of
the middle, where the gates are. That distance is worked out in whole millimetres
(`centre_mm`), so that the GPU cannot decide otherwise by a rounding. The heights are floats, and
agree to the centimetre.

A float32 cannot hold a place 50 km down the mountain to the millimetre, so Silica keeps places as
`float64` and gives the GPU each frame in metres from an origin, a multiple of 512 m near the skier.
The GPU's noise works out its lattice from whole numbers about that origin, as Silica does from
the place itself.

### The pictures

The snow is [Snow010A](https://ambientcg.com/view?id=Snow010A) (colour, relief, roughness and
shading) with [Snow005](https://ambientcg.com/view?id=Snow005) for its fine grain, from ambientCG;
the rock is [Rock Face](https://polyhaven.com/a/rock_face) and the bark
[Pine Bark](https://polyhaven.com/a/pine_bark), from Poly Haven. All four are CC0: free to use for
anything, with no need to say where they came from, which is said here all the same. `make.py`
downloads them, shrinks each to 512 by 512 and packs them, two layers to a material (colour and
roughness; the relief's x and y, its shading and its height), into the one file the game loads.
The GPU worker loads the file into a buffer, `unpack` writes it into a texture array, and its mip
levels are made from it, so that snow far away is not a shimmer of pixels.

The snow takes its colour and its relief from two sizes of the texture at once, turned against
each other so that neither repeats, with the corduroy a groomer leaves down the piste in lanes of
4 m, lumps a metre or two across, and the skier's own tracks: the last 64 metres of them, two
grooves a ski apart. Sunlight wraps a little into the shade, as it does into snow, the shade is the
blue of the sky, and close by, facets of ice catch the sun and glint. Steep ground shows its rock,
under drifts that lie where it is less steep. The pines are tiers of drooping branches round a
trunk of bark, with snow lying on them in clumps, and cast soft shadows; so does the skier. The
sky has a sun and clouds; the farther things are, the more of the haze they take; the snowfall has
flakes. A last pass, FXAA, smooths the edges.

### The frames

```text
gui events worker ──(:gui_reply) an event──▶ game ──wait_event──▶ gui events worker
the frame timer, every 16 ms ──:timer──▶ game          the words, a frame if none is out
game ──submit frame N+1, read frame N──▶ GPU worker ──(:gpu_reply) its picture──▶ game
game ──apply (draw the canvas)──▶ gui worker ──(:gui_reply)──▶ game    shown: move the world, next frame
```

1. `main` starts three FFI workers: the gui's two (one runs commands, the other only waits for
   events) and the GPU's. It starts the game, and asks for the window, for `kernels@source()` to
   be compiled, and for the textures.
2. Right before a frame is sent, **the world is moved on**, in steps of 1/120 s at most so that
   nothing fast passes through a tree: `skier@step` moves the skier by the keys that are down,
   `run@after` takes note of gates, falls and landings, and the trail grows. Then the eye glides
   toward where `camera@target` wants it. Frames do not come evenly, yet a display shows them a
   steady 16.7 ms apart, so the world is moved by their pace (the mean of the last few, plus a
   sixteenth of whatever it has fallen behind the clock), not by the time each really took.
3. A **frame** is one `gpu@submit` of two dispatches: `render`, which marches a ray for every pixel
   over the ground, walks it through the cells of 8 m for the pines and rocks, tries the gates and
   the skier, and shades what it met into a picture texture; and `fxaa`, which smooths that into a
   picture buffer. Silica's numbers go with it in four `bind_bytes`: the frame (24 floats), the
   skier (16), the trail (64 points) and the gates near the skier (16).
4. Bringing a picture back from the GPU takes about as long as drawing it, so the two **overlap**:
   there are two picture buffers, and while the picture of frame N is read from one, frame N+1 is
   drawn into the other. When a picture arrives it becomes one `gui@draw` of the canvas, with the
   clock, the messages and the speed over it; when that is shown, the next frame goes. The timer's
   tick, every 16 ms, sends a frame only when none is out, and keeps the words up to date.
5. Marching a ray means trying the height of the snow many times over, and each try is a dozen
   noises. So when the skier crosses into another stretch of 512 m, a kernel, `bake`, writes the
   ground about the new origin into a texture of 2048 by 2048 heights, 2 m apart, in the same run
   as the next frame, and the march reads that instead. The kicker's lip is sharper than the
   heights are close, so it is left out of them and added back as it is. Where the ray stops, the
   snow's slope is worked out from the noise itself.

## Change it

- **Another mountain:** the seeds are the third arguments of `scramble` in `slope.silica` and of
  `hash3` in `kernels.silica`; change both alike. So are the widths, the 0.3 of the slope, and how
  thickly the pines grow. The self-test says at once when the two no longer agree.
- **The feel of the skis:** `skiing` in `skier.silica`: the drag tucked and upright, how sharply
  the skis turn at speed, the brake, and how hard a landing may be.
- **Bigger jumps:** `kicker` in both: the 2 m lip and the 14 m ramp. Gates keep clear of kickers by
  `gate_on`.
- **The light:** `air_of` in `kernels.silica` holds the sun and the sky of each light.
- **Other snow, rock or bark:** another material's pictures in `textures/make.py`; run it, and the
  game loads the new `textures.rgba`.
- **The size of the picture:** `width` and `height` in `kernels.silica`, and `W` and `H` in its
  Metal. The window follows. A bigger picture takes longer to come back from the GPU than to draw.
