# games/rubics

A 3×3×3 cube puzzle to paint and to learn. Colour the stickers of the picture as your own cube
looks, and the program teaches you to solve it: the beginner's layer-by-layer method in seven
stages, one move at a time, each turn shown on the cube and each step saying what it is for. It
needs a Mac with Apple silicon, and a desktop session to show its window in. From the
`silica-examples` root:

```console
$ silica run games/rubics
```

![The window part of the way through a lesson: the cube in perspective on the left, the same cube unfolded on the right with the seven colours to paint with and the eight moves of the step under it, and below them the stage, what it is after, what this step does and the next move in words](picture.jpg)

On the left is the cube, which you can drag to look around. On the right is the same cube
unfolded, where all six faces show at once: U is the top face, F the one towards you, then R, B,
L and D (right, back, left, down). Under the picture, four lines say where the lesson is: the
stage, what the stage is after, what this step does in the colours of your cube, and the next
move in words.

## How to play

| To | Do |
| -- | -- |
| Pick a colour | Click one of the seven swatches, or press 1 to 6 (0 is the grey of a sticker not known yet) |
| Paint | Click or drag over stickers of the unfolded cube, or click a sticker on the cube itself. Centres can be painted too |
| Look around the cube | Drag it. Reset view puts it back |
| Start from a clean cube | Solved cube, or Blank cube: grey but for the centres |
| Get a cube to practise on | Scramble: 24 turns |
| Turn a face yourself | U R F D L B, clockwise as you look at that face; with Shift, the other way. Y turns the whole cube |
| Start the lesson | Solve, or Return |
| Do the next move | Next, or → |
| Take a move back | Back, or ← |
| Let the lesson play by itself | Play, or Space; again to pause |
| Leave the lesson, to paint again | Escape |

Hold your cube with one face towards you and keep it that way while you paint and while you
follow the moves. The lesson never turns the cube over: the bottom layer is whatever colour your
bottom centre has. When a step says `y`, turn the whole cube as the picture does.

Solve first looks at the stickers. It says so if some are still grey, if a colour has more or
fewer than nine, if two centres are alike, or if a piece is painted that no cube has (an edge
with two stickers of one colour, say), and names the piece. A cube can also look right and still
be impossible to solve by turning: one edge flipped, one corner twisted, or two pieces swapped,
which happens when a cube is taken apart and put back, and when a sticker is painted wrong. The
method finds these on the way and says which it is.

## The method

| Stage | What it does | How |
| ----- | ------------ | --- |
| 1 | The cross on the bottom: four edges round the bottom centre, each meeting the centre of its side colour | No algorithm: the shortest run of turns for each edge, found by search |
| 2 | The bottom corners | The corner above its slot at the front-right, then `R U R'`, `F' U' F` or `R U2 R' U' R U R'`, by where its bottom colour faces |
| 3 | The middle layer | The edge over the centre of its colour, then `U R U' R' U' F' U F` or its mirror image |
| 4 | A cross on the top | `F R U R' U' F'`: dot, L, line, cross |
| 5 | The top edges, each to its side | `R U R' U R U2 R'` keeps the front edge and moves the other three round |
| 6 | The top corners, each to its place | `U R U' L' U R' U' L` keeps the front-right corner and moves the other three round |
| 7 | The top corners, twisted right | `R' D' R D` twice for each twisted corner, with only the top turned between them |

A lesson is about 150 moves. A person who knows the method does the same in a minute or two;
the fast methods, at 50 to 60 moves, need dozens of algorithms where this one needs a handful.

## The self-test

A game waits for a player, so CI runs it with `--self-test` instead:

```console
$ silica run games/rubics -- --self-test /tmp/rubics.png
self-test: the window is up, and the cube is drawn
self-test: 60 scrambled cubes solved by the method: 151 moves on average, 190 at most
self-test: on a blank cube, a click on the unfolded cube painted sticker 0 red, and a click on the cube itself sticker 20
self-test: Solve said: 46 stickers are still grey. Pick a colour and paint them, then press Solve.
self-test: with one edge painted the wrong way round, Solve said that an edge is flipped
self-test: 16 turns from the keyboard: R U' F D' L B' R U F' D L' B y R' U F
self-test: Return started the lesson: 43 steps, 170 moves
self-test: Space played it as far as stage 3; snapshot of the window in /tmp/rubics.png
self-test: the lesson played to its end, and the cube is solved
self-test: ← three times took three moves back
self-test: a click during the lesson painted nothing, and Escape left the lesson
self-test: 744 pictures drawn
self-test: passed
```

The window opens and plays by itself for about 20 seconds, then the program exits with 2. A
program cannot move the real mouse or press real keys, so the self-test hands the game's event
handler the events a player's mouse and keys would send, and from there everything is what a
player gets, only faster: a quarter turn takes 40 ms instead of 280. The real mouse and keys are
not listened to meanwhile, so a person at the Mac cannot disturb it. The 60 cubes are solved
without the window, and each plan is checked by turning the cube through it. The picture above
is its snapshot. Without a file name the snapshot goes to `/tmp/silica-rubics-self-test.png`. On
a Mac where no one is logged in it prints `self-test: skipped, there is no window server` and
exits with 2.

## How it works

| File | What it does |
| ---- | ------------ |
| [`dangerous_rubics.silica`](dangerous_rubics.silica) | `main`: starts the gui workers and the game, asks for the window |
| [`game.silica`](game.silica) | The `game` actor: every event and every reply comes to it; the mouse and keys, the lesson's place, the turn being shown, the pictures |
| [`cube.silica`](cube.silica) | The cube as 54 bytes, the 21 moves as tables, runs of moves and their notation |
| [`solver.silica`](solver.silica) | The method: a plan of steps for one cube, or why there is none |
| [`lessons.silica`](lessons.silica) | The words: what each stage and each step is for, and what is wrong with a cube |
| [`plan.silica`](plan.silica) | Reading a plan: its steps, their notes and their moves |
| [`view.silica`](view.silica) | The picture as drawing ops: the cube in perspective, the unfolded cube, the swatches, the step's moves; and which sticker a click is on |
| [`hud.silica`](hud.silica) | The window as `gui` commands, and the ids of its parts |
| [`picture.jpg`](picture.jpg) | The self-test's snapshot, for this README |
| [`silica.bom`](silica.bom) | The extension, which a build installs |
| [`platforms`](platforms) | Tells CI to run this example on macOS only |
| [`ci.sh`](ci.sh) | Runs the self-test, and checks its lines and the snapshot |

One extension does what Silica has no built-in way to do, with FFI workers over a little C, so
this example has no C of its own:
[`extension-gui`](https://github.com/Silica-Language-and-Compiler/extension-gui), for the window,
the canvas, the mouse, the keys and the timer, through AppKit.

### The cube

A cube is a string of 54 bytes, one for each sticker: `W R G Y O B`, or `.` for grey. A move is a
table of 54 bytes that says where each sticker's colour comes from, so turning is 54 look-ups,
and following one sticker through a move is one. The 21 tables (six faces by three turns, and
the whole cube three ways) were written out by a script from the geometry.

### The method

`solver@solve` gives a plan: text with a line for each step, holding its stage, its note and its
moves. The cross is the only search. For each of its four edges it looks for the shortest run of
turns that brings the edge home and leaves the earlier ones there, trying every run of one turn,
then of two, and so on. Only the stickers of those edges are followed through the turns, so a
whole cross costs a few thousand look-ups. After the cross come the rules a person learns: look
where the piece is, and pick the algorithm for that case. The solver tries the turn of the top,
or of the whole cube, that the rule asks for, checks on a copy of the cube that the rule's
condition then holds, and writes the step down with a note in the cube's own colours. A lesson
takes about 2 ms to work out.

An unsolvable cube needs no check of its own. The stages are bounded, and each of the three
faults stops a different one: a flipped edge leaves stage 4 with one or three edges showing the
top colour, a swap leaves stage 5 or 6 unfinished after the few rounds a real cube needs, and a
twisted corner leaves stage 7 with a corner that is still twisted when the others are done.

### The picture

The canvas takes filled polygons, so the cube is drawn as polygons: every sticker is four
corners turned by the view's two angles, moved into perspective and tested for which way it
faces. The numbers are all whole: a cube 6000 units across, angles in 4096ths of a turn, and a
sine from Bhaskara's formula, times 65536.

Nothing is sorted by depth. A cube is convex, so the stickers that face the eye never hide one
another. During a turn there are two convex boxes, the layer that turns and the rest, with the
cut between them; the eye is on one side of the cut, and the box on the other side is drawn
first.

### The actor

```text
gui events worker ──(:gui_reply) an event──▶ game ──wait_event──▶ gui events worker
the frame timer, every 16 ms ──:timer──▶ game          the turn moves on, maybe a picture
game ──apply (draw the canvas, set the words)──▶ gui worker ──(:gui_reply)──▶ game
```

1. `main` starts the gui's two FFI workers (one runs commands, the other only waits for events,
   so waiting for the player never holds up a command), starts the game, and asks for the window
   (`hud@interface`): a canvas, four labels, eight buttons and a repeating timer of 16 ms.
2. The game asks for one event at a time with `gui@wait_event`.
3. **Next** moves the lesson's place on at once and puts the move in a queue. On each **tick**
   the move at the head of the queue turns a little further, by the time that has really passed;
   when its time is up the cube takes the move and the next one starts. While several moves wait
   (a scramble, an impatient player) each takes 70 ms.
4. A **picture** is sent when the last one has been drawn and something has changed: a turn in
   progress, a drag of the view, a painted sticker. While nothing changes nothing is drawn.
5. Anything that needs the cube as it will be, painting or Solve, first finishes the queue in
   one go.
6. The four lines of words are sent only when they change.

## Change it

- **The pace:** `pace` in `first_state` in `game.silica` is the milliseconds of a quarter turn.
- **The words:** every sentence of the lesson is in `lessons.silica`.
- **The colours:** `paint` in `view.silica`; the cube's bytes stay the same.
- **A shorter lesson:** stage 7 twists a corner with `R' D' R D` twice or four times. Its mirror
  image, `D' R' D R` twice, would do the second case in half the moves: add it to `twist_here` in
  `solver.silica`, with a note.
- **The bottom colour:** the method solves the colour of the D centre first. To start with
  another, turn the whole cube before solving: add `x` and `z` turns to the tables in
  `cube.silica`.
