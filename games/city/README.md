# games/city

A city to roam with no goal at all: on foot, at the wheel of a car or in a helicopter, in a
native window, ray-cast on the GPU at up to 60 frames a second. The city has no edge. Nothing of it is
stored: what stands on each 20 m of ground is worked out from two whole numbers, by Silica for
the player and the traffic to bump into, and by a Metal kernel for every ray of every frame, and
the two agree. It needs a Mac with Apple silicon, and a desktop session to show its window in.
From the `silica-examples` root:

```console
$ silica run games/city
```

![A helicopter seen from behind, 60 m over a city of blocks at midday: streets with traffic, towers in the haze, a small map in the corner and the speed at the bottom right](picture.jpg)

You start in a car on 6th Street at golden hour. There is nothing to win: drive off, get out and
walk, take off and land on a roof. Streets run east and west and are numbered, avenues run north
and south and are named for trees; every block in nine is a park, and the districts differ in
height, from the two floors of the Old Quarter to the 54 of the Spires. Thirty-two other cars
keep to their lanes, stop at red and queue behind each other, and behind you when you are in
their way. Run into one and it slides off with the speed you lose, spins if you caught a
corner, and after a while its driver straightens up and drives on. Under the picture, the status line says how you move and how fast, the nearest
crossing and its district, the way you face and the time of day; the line under it shows the
keys, and the frames a second.

## How to play

| To | Do |
| -- | -- |
| Drive | W pulls away (up to 158 km/h), S brakes and then reverses, A and D steer, Space is the handbrake |
| Walk | 1 gets you out; W walks and, held, runs; S steps back; A and D turn; Space jumps |
| Fly | 3 gives you a helicopter where you stand; W flies forward, S back, A and D turn, Space or E climbs, Q or C sinks. Let go and it hovers |
| Get back in the car | 2; from the air, you fall first |
| Look around | Drag: sideways turns the view about you, up and down raises and lowers it. When you move on, it swings back behind you |
| Zoom | Scroll |
| Change the view | V: behind, low and close, from high above, from your own eyes |
| Change the time of day | T: golden hour, midday, dusk, night, and round again |
| Hide the map | M |
| Start again | R: back to 6th Street, in the car |

The arrow keys work as W, A, S and D do. Walls stop you, and take your speed with them when you
run straight in; a glancing blow only slides you along. Tree trunks and the poles of the signals
do the same. A car you hit is another matter: the two of you share the blow as two bodies of one
weight do, so at speed you plough on with part of it and the car is sent sliding, into a wall
if one is there. On foot you are only pushed aside. On foot or in a car you fall to whatever is under you, so you can walk off a roof you
landed on. Closing the window or Cmd-Q ends the program.

## The self-test

A game waits for a player, so CI runs it with `--self-test` instead:

```console
$ silica run games/city -- --self-test /tmp/city.png
self-test: the window is up, and the GPU draws the city: 800 x 450 pixels a frame
self-test: the GPU and Silica work out the same city: 4096 cells alike, 1899 of them buildings
self-test: a car at 72 km/h into the back of a standing one: it goes on at 27 km/h, and the other slides off at 45
self-test: the pole of a signal stops a car 1.4 m from its middle
self-test: W: the car pulls away
self-test: after 3.5 s it does 72 km/h, 39 m down the street; Fir Ave & 6th St
self-test: 227 frames drawn while it drove: 63.9 frames a second
self-test: D for 0.3 s steered it 22 degrees to the right; Space brakes
self-test: the car stands still; T: the light turns to midday
self-test: 1 and W: on foot, 5.0 m in 1.5 s; 3, Space and W: the helicopter takes off
self-test: it is 60 m up, over Hazel Ave & 7th St, Old Quarter
self-test: 956 frames ray-cast and drawn
self-test: a frame takes 16.39 ms from the GPU run to the canvas: 6.56 ms on the GPU, 15.07 ms until its picture is back
self-test: a tick (player, traffic, camera, sending) takes 0.00 ms
self-test: snapshot of the window in /tmp/city.png
self-test: passed
```

The window opens and plays by itself for about 15 seconds, then the program exits with 2. A
program cannot press real keys, so the self-test hands the game's event handler the events a
player's keys would send, and from there everything is what a player gets: the same code drives,
the timer steps the world, and the frames really are ray-cast and drawn. The picture above is
its snapshot. Its third and fourth lines are two blows worked out apart from the game: a car into
the back of a standing one, and a car into a pole. Its second line is the check that matters most: a second kernel, `probe`, writes
what the GPU's plan says of the 64 by 64 cells around the player, and the test compares each
with what `city.silica` says. The times are those of an M4. Without a file name the snapshot
goes to `/tmp/silica-city-self-test.png`. On a Mac where no one is logged in it prints
`self-test: skipped, there is no window server` and exits with 2.

## How it works

| File | What it does |
| ---- | ------------ |
| [`dangerous_city.silica`](dangerous_city.silica) | `main`: starts the gui and GPU workers and the game, asks for the window and the kernels |
| [`game.silica`](game.silica) | The `game` actor: every event and every reply comes to it; the keys, the ticks, the frames, the self-test |
| [`city.silica`](city.silica) | The plan of the city from whole numbers, what a body bumps into and stands on, and the names of the streets |
| [`player.silica`](player.silica) | How the player moves on foot, in the car and in the helicopter |
| [`traffic.silica`](traffic.silica) | The other cars: lanes, signals, queues, and how a car that was hit slides, spins and gets back in lane |
| [`crash.silica`](crash.silica) | What a blow between the player and a car does to each |
| [`camera.silica`](camera.silica) | Where the eye is for each of the four views, and the numbers a frame is made from |
| [`hud.silica`](hud.silica) | The window as `gui` commands, the status line, the street sign and the speed |
| [`maths.silica`](maths.silica) | Square root, sine, cosine and the conversions Silica lacks |
| [`kernels.silica`](kernels.silica) | The ray caster, as Metal source, and the size of the picture |
| [`picture.jpg`](picture.jpg) | The self-test's snapshot, for this README |
| [`silica.bom`](silica.bom) | The extensions, which a build installs |
| [`platforms`](platforms) | Tells CI to run this example on macOS only |
| [`ci.sh`](ci.sh) | Runs the self-test, and checks its lines, that frames kept coming, and the snapshot |

Two extensions do what Silica has no built-in way to do, each with FFI workers over a little C, so
this example has no C of its own:
[`extension-gui`](https://github.com/Silica-Language-and-Compiler/extension-gui) for the window,
the canvas, the mouse, the keys and the timer, and
[`extension-gpu`](https://github.com/Silica-Language-and-Compiler/extension-gpu) for Metal.

### A city from two numbers

The ground is cut into cells of 20 m. Every fourth row of cells is a street and every fourth
column an avenue; the nine cells between are a block. `city@scramble` turns a cell's two numbers
and a seed into a number of 24 bits, with sums and products that keep their low 32 bits, and
everything else follows from such numbers: whether a block is a park, how tall a district builds,
whether a lot is a car park, how many floors its building has and how far it stands back, whether
it narrows to a tower, where a park's trees are.

The kernel's `lot_at` does the same sums in `uint`, which keeps the low 32 bits by itself. So
there are two descriptions of one city, 2,500 km² of it, and neither holds a single building in
memory. A ray walks the cells it crosses one after the other and tries only what stands on each;
the player is pushed out of the walls of the nine cells around them. Because both use whole
numbers only, they cannot drift apart by a rounding error, and the self-test proves they have not.

A place 40 km from the origin does not fit a `float32` to the millimetre, so Silica keeps places
as `float64` and gives the GPU each frame in metres from the corner of the player's own cell,
with the cell's two numbers beside them.

### The actors

```text
gui events worker ──(:gui_reply) an event──▶ game ──wait_event──▶ gui events worker
the frame timer, every 16 ms ──:timer──▶ game          the words, a frame if none is out
game ──run (render), then read──▶ GPU worker ──(:gpu_reply)──▶ game    the picture
game ──apply (draw the canvas)──▶ gui worker ──(:gui_reply)──▶ game    shown: move the world, next frame
```

1. `main` starts three FFI workers: the gui's two (one runs commands, the other only waits for
   events) and the GPU's. It starts the game, and asks for the window and for `kernels@source()`
   to be compiled.
2. Right before a frame is sent, **the world is moved on** (in steps of 1/60 s at most, so
   nothing fast passes through a wall): `player@step` moves the player by the keys that are
   down and settles them against the walls, `traffic@step` moves the 32 cars, `crash` trades
   blows where the two meet, and the light glides toward the time of day asked for. Then the
   eye glides toward where `camera@target` wants it, for as long.
   Frames do not come evenly (one is back after 14 ms, the next after 19), yet a display shows
   them a steady 16.7 ms apart. So the world is not moved by the time each frame really took,
   which would be seen to stutter, but by their pace: the mean of the last few, plus a
   sixteenth of whatever it has fallen behind the clock, so that it keeps time in the long run.
3. A **frame** is one `gpu@run` that dispatches `render` over every pixel, with two small
   `bind_bytes`: the frame (16 floats) and the things that move (8 floats each, the player and
   the cars). A `gpu@read` queued right behind it brings the picture back, and its reply becomes
   one `gui@draw` of the canvas, with the street sign and the speed over it.
4. At most **one frame is on its way**, and the next is sent the moment that one is drawn:
   frames are never queued, so the picture never lags behind the game. The timer's **tick**,
   every 16 ms, only sends a frame when none is out (the first one, or after a hitch), and
   keeps the words under the picture up to date.

The kernel draws buildings in six styles with a shop front along the ground floor, roads with
their lines and crossings, signals that show the phase the traffic obeys, parks, the sky with
its clouds and stars, and a shadow ray toward the sun for every point. At night the windows, the
street lamps and the headlights take over. Glass and paint mirror the sky. The map in the corner
is drawn by the kernel too, from the same `lot_at`.

### Two things the compiler asks for today

The float code here keeps to two rules that the current compiler needs: a float literal is never
the first thing in an argument (it is taken as a `float32`), and a block that works with floats
ends with a name it has bound, not with a call.

## Change it

- **Another city:** the seeds are the third argument of `scramble` in `city.silica` and of `hash3`
  in `kernels.silica`; change both alike. So are the one-in-nine of the parks and the floors of
  each district. The self-test says at once when the two no longer agree.
- **The feel of the car:** `car_pull` and `drive` in `player.silica`: the pull, the brakes, how
  far the wheels turn at speed.
- **More traffic:** the 32 in `traffic@fleet`, up to what the kernel's loop over the things can
  bear.
- **Harder blows:** in `crash.silica`, the 1.25 of `struck` is one plus the bounce; in
  `traffic.silica`, `rubbed` says how fast a slide ends. Cars that were hit do not yet hit
  each other: `crash` only ever looks at the player and one car.
- **The light:** `preset` in `kernels.silica` holds the sun and the sky of each time of day.
- **The size of the picture:** `width` and `height` in `kernels.silica`. The window follows. At
  800 by 450 a frame takes under the 16.7 ms a display shows it for; a bigger picture takes
  longer to come back from the GPU than to draw, and at 960 by 540 only 43 came a second.
- **People on the pavements:** a kind of thing the kernel can already draw (the player on foot);
  give them a list like the cars', and a `step`.
