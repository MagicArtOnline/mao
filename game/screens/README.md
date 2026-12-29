# The game screen

One full-screen frame over the standing world, for what the player is and has: `game_screen.gd`. Opened with a section's own key or from
the Esc menu; Q and E or the shoulder buttons turn the section; Esc, or the section's key again, leads out. The shell (`shell/shell.gd`,
`open_screen`) stops the world, holds the mouse free and takes the frame down again.

## Adding a section

1. A page: a script in a folder of its own here that extends `res://screens/page.gd`. Build the controls in `build()` (called once, in the
   tree, with `tokens` and `world` set), bring values up to date in `shown()` (called every time the section is turned to), set `first`
   to the control the keyboard and the gamepad start on.
2. A key: an action in `scripts/controls.gd` (scope `lab`), a row in `ui/help_panel.gd` and one in `PLAY.md`. Tests hold these together.
3. Words: `"screen_<id>"` and everything else the page says in `scripts/workbench_text.gd`. An icon in `ui/icons.gd`.
4. A row in `pages.gd`, in the place where the section should stand.

Nothing in the frame, the shell or the lab has to change.

## What a page can count on

- **Size.** The page fills its place: about 1190 x 560 units at 1280x720, at most 1360 wide on wide windows, and 712 x 290 in the smallest
  window or with large text. Use containers, and a `ScrollContainer` with `follow_focus` where it may get tight.
- **The world stands still** and `Engine.time_scale` is 0. Move things with `tween()`, and with `real_delta()` in `_process`. Shader `TIME`
  stands still too.
- **Esc** first calls `end_own()`: close a card of your own there and return true.
- **Hints** for the line at the bottom come from `hints()`; emit `hints_changed` when they change. The way out is always there.
- **Doing something in the world:** emit `left_for` with a `Callable`; the frame closes, the world goes on, then it is called.
- **Changing something** the save keeps: set `world.unsaved = true`.
- **Lettering** (`screen_theme.gd`): `HeadingLabel`, `SubheadLabel`, `FigureLabel` (one large number), `ValueLabel`, `QuoteLabel`, and from
  the menus `CapsLabel`, `BodyLabel`, `HintLabel`. Lists use `RowButton` with `toggle_mode`; the one main action `PrimaryButton`.

Rules: show only what exists; no box where a line or a gap does; colour never alone; nothing moves longer than 200 ms in answer to a key.
