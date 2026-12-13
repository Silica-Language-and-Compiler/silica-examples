# gui/text-editor

A small text editor for the Mac, in a native window: open a file, edit it, save it. It needs a Mac
with Apple silicon, and a desktop session to show its window in. From the `silica-examples` root:

```console
$ silica run gui/text-editor                  # an untitled document
$ silica run gui/text-editor -- notes.txt     # that file; a new one if it does not exist yet
```

The window is a text area with a status line under it: the line and character counts, "Edited"
while there are unsaved changes, and what just happened ("Saved notes.txt"). The title is the
file's name, with "— Edited" after it as in any Mac application.

| Menu | Item | Keys |
| ---- | ---- | ---- |
| File | New | Cmd-N |
| File | Open… | Cmd-O |
| File | Save | Cmd-S |
| File | Save As… | Cmd-Shift-S |
| Edit | Undo, Redo, Cut, Copy, Paste, Select All | the usual |
| Window | Minimize, Close | Cmd-M, Cmd-W |

Edit, Window and the application menu (with Quit, Cmd-Q) come with the extension.

**Unsaved changes are never lost without asking.** New, Open, Quit and closing the window all ask
first, with a sheet on the window: Save, Don't Save or Cancel. Save on a document that has no
file yet shows the Save panel first. Closing the window is a little different: AppKit has already
taken the window away when the program hears of it, so the question comes as an alert of its own.
Cancel there brings the window back, with the text as it was. Without changes, closing the window
or quitting ends the program at once, with exit status 2 (`:ok`).

## The self-test

A text editor waits for a person, so CI runs it with `--self-test` instead:

```console
$ silica run gui/text-editor -- --self-test /tmp/note.txt
self-test: put text in the text area: 3 lines, 69 characters
self-test: the Save panel is up; gui@choose chooses /tmp/note.txt
self-test: saved /tmp/note.txt (72 bytes) through the editor's own save
self-test: File > New (clicked with gui@click) emptied the text area
self-test: the Open panel is up; gui@choose chooses /tmp/note.txt
self-test: opened it again; gui@get says the text area holds the same text, byte for byte
self-test: the window's title is note.txt
self-test: the status line reads: Opened note.txt · 3 lines, 69 characters
self-test: the alert asks to save the changes; gui@answer presses Cancel
self-test: an edit, File > New, Cancel: the edit is still in the text area
self-test: the alert asks to save the changes; gui@answer presses Don't Save
self-test: File > New, Don't Save: the text area is empty
self-test: the alert asks to save the changes; gui@answer presses Cancel
self-test: an edit, the window closed, Cancel: the window is back, with the edit in it
self-test: snapshot of the window in /tmp/note.txt.png
self-test: the alert asks to save the changes; gui@answer presses Don't Save
self-test: the window closed, Don't Save: the editor ends
self-test: passed
```

The window opens and does all this by itself in a few seconds, then the program exits with 2.
It goes through the same code, menus and dialogs as a person would. It clicks File > Save As…,
New and Open… with `gui@click`. The Save and Open panels and the "save changes?" alert really
come up; `gui@choose` picks the file in a panel and `gui@answer` presses an alert's button, so the
editor gets the same `:chosen` and `:answered` events a person's choice sends. Typing and closing
the window need a person, so for those the self-test sets the text (or closes the window with
`gui@close`) and hands the editor the `:changed` (or `:closed`) event they would send. Closing
the window and pressing Cancel brings it back with the edit; the last Don't Save ends the
program, as it would for a person. Quit (Cmd-Q) is not tested: its `:quit` cannot be clicked.
Without a file name it uses `/tmp/silica-text-editor-self-test.txt`. On a Mac where no one is
logged in it prints `self-test: skipped, there is no window server` and exits with 2.

## How it works

| File | What it does |
| ---- | ------------ |
| [`dangerous_text_editor.silica`](dangerous_text_editor.silica) | `main`: starts the four FFI workers, reads the command line, starts the editor and asks for the window |
| [`editor.silica`](editor.silica) | The `editor` actor: every event and every reply comes to it, and it keeps the document's state |
| [`editor_ui.silica`](editor_ui.silica) | What it shows: the window, the File menu and the alert as `gui` commands, the ids, and the title and status line |
| [`silica.bom`](silica.bom) | The extensions, which a build installs |
| [`platforms`](platforms) | Tells CI to run this example on macOS only: the window is AppKit's |
| [`ci.sh`](ci.sh) | Runs the self-test, and checks its output line by line, the saved file byte for byte, and the snapshot |

Silica has no windows and no files of its own. Three extensions add them, each with an FFI worker
actor over a little C, so this example has no C of its own:

- [`extension-gui`](https://github.com/Silica-Language-and-Compiler/extension-gui): the window,
  the menu, the alert and the panels, through AppKit. Its C takes over the main thread, which
  AppKit must have, and runs the Silica program on another.
- [`extension-io`](https://github.com/Silica-Language-and-Compiler/extension-io): opening a file
  to read it, reading, writing to a descriptor and closing it.
- [`extension-process`](https://github.com/Silica-Language-and-Compiler/extension-process): opening
  a file for writing (`io` only opens files to read them).

The main module is named `dangerous_text_editor` because Silica requires that of a module that
uses a `dangerous_*` one. `editor` and `editor_ui` only use the pure halves, so they need no such
name.

1. `main` builds the whole interface in one request: `gui@menu_bar` with a File menu, and a
   `gui@window` holding a `column` of a `text_area`, a `separator` and a `label`. The program picks
   every id itself (1 the window, 2 the text area, 3 the status line, 31 to 34 the menu items),
   so nothing has to come back before it can refer to them.
2. The editor asks for one event at a time with `gui@wait_event`, which goes to its own worker
   (`:dangerous_gui_events`), so commands never wait behind it. Each reply comes back as
   `(:gui_reply, raw)`, is re-created, decoded, handled, and the next event is asked for.
3. Each keystroke sends `:changed` with the whole text. The editor keeps it, marks the document
   modified, and updates the status line, and the title the first time.
4. **Open** shows `gui@open_panel`, and its `:chosen` event names the file. `io`'s `:open` reads
   up to 1 MiB ahead, `:read` the rest, `:close` ends it, and `gui@set_text` puts the text in the
   text area. A file AppKit cannot show (one with a NUL byte) is refused with a message.
5. **Save** asks the text area for its text with `gui@get`, opens the file with `process`'s `:open`
   (`wct`: write, create, truncate), writes it with `io`'s `:write`, and closes it. Only when the
   close succeeds is the document saved. Once the window is closed it cannot be asked, so the text
   from the last `:changed` event is saved instead.
6. A question (the alert, a panel) is answered by an event like any other: `:answered` with the
   button's index, `:chosen` with the path. While one is up, or a file is being read or written,
   the File menu beeps instead of starting something else. What to do afterwards (New, Open, quit)
   waits in the state's `after`.

## Change it

- **Safer saves:** write to a file beside the real one, then put it in its place with
  [`extension-fs`](https://github.com/Silica-Language-and-Compiler/extension-fs)'s `:rename`, so a
  full disk never leaves half a file.
- **Only text files:** give `gui@open_panel` a list of extensions, such as
  `gui@items(["txt", "md"])` from a helper, instead of `""`.
- **A bigger font:** add `gui@set_font(editor_ui@area_id(), 15, false)` to `editor_ui@window`.
- **Find:** add a `search_field` above the text area, and on `:submitted` show where the text is
  in the status line.
- **Read only:** add a View menu with a Read Only item that sends `gui@set_editable` for the text
  area, and keep the setting in the state.
