# games/billiards

Eight-ball pool for two players at one Mac, in a native window, ray-traced on the GPU at 60 frames
a second. Silica moves the balls and keeps the rules; a Metal kernel draws every frame: the felt,
the cushions, the pockets, the balls with their numbers turning as they roll, the cue, soft
shadows and reflections. It needs a Mac with Apple silicon, and a desktop session to show its
window in. From the `silica-examples` root:

```console
$ silica run games/billiards
```

![A pool table seen from behind the cue ball after the break, the cue lined up on the cue ball, with the status line under it](picture.jpg)

The camera sits low behind the cue ball and looks along the aim, as a player bends over a shot.
When the balls roll it rises over the table and follows them, and when they stop it comes back
down behind the cue ball. Under the picture, the status line says whose turn it is, who has the
solids and who the stripes, how many balls each has left, and what the rules said about the last
shot; the line under it shows the keys, and the frames a second.

## How to play

| To | Do |
| -- | -- |
| Aim | Drag sideways anywhere on the table, or hold ← or →, which turn slowly at first and faster the longer they are held |
| Aim finely | The same with Shift held: about six times slower |
| Shoot | Drag downward to pull the cue back (the further, the harder, up to 9 m/s, a real break; a bar at the right shows the power), and let go. Or hold Space to charge the shot (full in about a second and a quarter) and let go of it |
| Take a shot back | Drag back up to where the drag began, or press Escape, before letting go |
| Zoom | Scroll, or ↑ and ↓ |
| See the whole table | T, for the view from above; T again to go back. You can aim and shoot from it too |
| Start again | R: a new rack and a new game |

A drag decides what it is after its first few points: mostly sideways is aiming, mostly downward
is a shot, so one drag never does both. The two players take turns at the same mouse. The rules
are eight-ball, a little simplified: the first ball pocketed while the table is open gives that
player its group; a scratch, hitting nothing, or hitting the other group first is a foul, and the
other player then shoots, with the cue ball back on the head spot (there is no placing it by
hand); the 8 wins the game once a player's group is cleared, and loses it before. Closing the
window or Cmd-Q ends the program.

## The self-test

A game waits for players, so CI runs it with `--self-test` instead:

```console
$ silica run games/billiards -- --self-test /tmp/billiards.png
self-test: the window is up, and the GPU draws the table: 960 x 540 pixels a frame
self-test: R racked a new game: 16 balls on the table, Player 1 to break
self-test: a drag of 10 points sideways with Shift turned the aim by 0.0080 radians
self-test: a drag of 220 points downward pulled the cue back: power 100%
self-test: letting go broke the rack: the cue ball rolls at 9.0 m/s
self-test: the balls came to rest after 9.0 s; pocketed: 9; the cue ball hit first: 1
self-test: the rules say: Player 1 has the stripes
self-test: T: the top view of the whole table
self-test: T again: back behind the cue ball
self-test: 653 frames ray-traced and drawn; 538 while the balls rolled: 59.4 frames a second
self-test: a frame takes 16.69 ms from the GPU run to the canvas: 4.15 ms on the GPU, 15.92 ms until its picture is back
self-test: a tick (physics, camera, sending) takes 0.04 ms
self-test: snapshot of the window in /tmp/billiards.png
self-test: passed
```

The window opens and plays the break by itself in about 13 seconds, then the program exits with
2. A program cannot move the real mouse or press real keys, so the self-test hands the game's
event handler the events a player's mouse and keys would send (R, a Shift-drag, a drag down and
the release, T twice), and from there everything is what a player gets: the same code shoots,
the timer drives the physics and the frames, and the frames really are ray-traced and drawn.
The picture above is its snapshot. The times are those of an M4; the physics is the same on
every Mac, so the break ends the same way. Without a file name the snapshot goes to
`/tmp/silica-billiards-self-test.png`. On a Mac where no one is logged in it prints
`self-test: skipped, there is no window server` and exits with 2.

## How it works

| File | What it does |
| ---- | ------------ |
| [`dangerous_billiards.silica`](dangerous_billiards.silica) | `main`: starts the gui and GPU workers and the game, asks for the window and the kernel |
| [`game.silica`](game.silica) | The `game` actor: every event and every reply comes to it; the mouse and keys, the shot, the frames |
| [`camera.silica`](camera.silica) | Where the eye is and looks, and how it glides; the 16 numbers of a frame; sine, cosine and the conversions Silica lacks |
| [`hud.silica`](hud.silica) | The window as `gui` commands, the status line and the power bar |
| [`physics.silica`](physics.silica) | How the balls roll, collide, bounce off the cushions and fall into the pockets |
| [`rules.silica`](rules.silica) | Eight-ball: turns, groups, fouls and the winner |
| [`kernels.silica`](kernels.silica) | The ray tracer, as Metal source, and the size of the picture |
| [`picture.jpg`](picture.jpg) | The self-test's snapshot, for this README |
| [`silica.bom`](silica.bom) | The extensions, which a build installs |
| [`platforms`](platforms) | Tells CI to run this example on macOS only |
| [`ci.sh`](ci.sh) | Runs the self-test, and checks its lines, that frames kept coming while the balls rolled, and the snapshot |

Two extensions do what Silica has no built-in way to do, each with FFI workers over a little C, so
this example has no C of its own:

- [`extension-gui`](https://github.com/Silica-Language-and-Compiler/extension-gui): the window,
  the canvas, the mouse, the keys and the timer, through AppKit. Its C takes over the main
  thread, which AppKit must have, and runs the Silica program on another.
- [`extension-gpu`](https://github.com/Silica-Language-and-Compiler/extension-gpu): Metal. It
  needs no particular thread, so its worker runs on a thread of its own beside the gui's, and the
  two extensions live in one program without knowing of each other.

### The actors

```text
gui events worker ──(:gui_reply) an event──▶ game ──wait_event──▶ gui events worker
the frame timer, every 16 ms ──:timer──▶ game          physics, camera, maybe a frame
game ──run (render), then read──▶ GPU worker ──(:gpu_reply)──▶ game    the picture
game ──apply (draw the canvas)──▶ gui worker ──(:gui_reply)──▶ game    the frame is shown
```

1. `main` starts three FFI workers: the gui's two (one runs commands, the other only waits for
   events, so waiting for the player never holds up a command) and the GPU's. It starts the
   game, and asks for the window (`hud@interface`: a canvas the size of the picture, two labels,
   a repeating timer of 16 ms) and for `kernels@source()` to be compiled.
2. The game asks for one event at a time with `gui@wait_event`. When the window is up and the
   kernel and a buffer for the picture are made, frames can begin.
3. On each **tick** of the timer: an arrow key or Space held turns the aim or charges the shot;
   while the balls roll, `physics@step` runs once for each 1/60 s that has passed (at most 4, so a
   slow moment slows the balls instead of making them jump), and what each step pocketed and what
   the cue ball hit first are gathered for the whole shot. When `physics@moving` says they have
   stopped, `rules@after_shot` judges the shot, and a pocketed cue ball goes back with
   `physics@respot_cue`. Then the eye glides a step toward where it should be.
4. A **frame** is sent when nothing is on its way and the picture would differ from the last one:
   the balls moved, or one of the frame's numbers (eye, aim, power, cue, guide) changed. One
   `gpu@run` dispatches `render` over every pixel, with the frame and `physics@render_floats` as
   two small `bind_bytes`; a `gpu@read` queued right behind it brings the 2 MB picture back. Its
   reply becomes one `gui@draw` of the canvas: a `gui@pixels` op, and the power bar or the
   winner's banner over it.
5. At most **one frame is on its way**, from the run to the drawn canvas. A tick that finds one
   on its way sends nothing: frames are dropped, never queued, so the picture never lags behind
   the game. When a frame is drawn and something has changed since, the next is sent at once
   instead of at the next tick. While nothing moves, nothing is drawn at all.
6. The status line and the keys line are sent only when their words change.

The eye has three places to be. Aiming, it is behind the cue ball, low, looking at a point ahead
of it along the aim. Rolling, it is high behind the middle of the shot. From the top, it is over
the middle of the table. Each tick it moves a part of the way toward the place it should be:
half the way when it is close, so aiming feels direct, and a small part when it is far, so a
change of view is a smooth flight rather than a cut.

### Two things the compiler asks for today

The float code here keeps to two rules that the current compiler needs, as `physics.silica`
does: a float literal is never the first thing in an argument (it is taken as a `float32`), and
the last `float64` bound in a block is never one that only the call ending the block uses (it
arrives in the wrong register). `silica build` then gives no `FMOV D.., X..` in the assembly except
for `float64_of_bits`, which is the check.

## Change it

- **The feel of the controls:** `aim_per_point` (radians a point of drag), the 200 points of a
  full pull in `pull_drag`, and the arrow keys' speeds and the Space charge in `steered`, all in
  `game.silica`.
- **The camera:** `aiming`, `rolling` and `overhead` in `camera.silica` say where the eye goes
  for each; `glide` how fast it gets there.
- **The size of the picture:** `width` and `height` in `kernels.silica`. The window follows.
- **Harder shots:** the 9.0 m/s of a full pull is in `shoot`.
- **Ball in hand:** after a foul `rules` sets `ball_in_hand`; let the player drag the cue ball
  behind the head string before shooting, with a new kind of drag in `dragged`.
