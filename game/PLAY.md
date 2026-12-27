# Play the MAO World Lab (Windows)

A small technical lab, not a game: a platform with stones and an editable ridge where
you cast two test spells (heat, push) and try two temporary terrain tools. See
[the game README](README.md) for what it is and what it is not.

## Download

1. Open the repository's **Actions** tab, pick the latest successful **Build lab**
   run on `main` and download the artifact `MAO-Lab-windows-x64`
   (kept 14 days); it contains `MAO-Lab-<commit>-windows-x64.zip`. Tagged releases named `lab-*` carry the same zip under **Releases**.
2. Unzip it anywhere (not inside a protected folder). Keep the folder together: the exe,
   `MAO-Lab.pck` and the `data_MAO.WorldLab_windows_x86_64` folder must stay side by side.

## Run

Double-click `MAO-Lab.exe`. Windows 10/11 x64, an OpenGL 3.3-capable GPU (the project uses
the Compatibility renderer). No .NET install is needed: the runtime is in the data folder.
The exe is **unsigned**, so SmartScreen may warn ("Windows protected your PC"): choose
*More info*, then *Run anyway* if you trust the source of the zip.
The HUD should show **[CSharp]**; if the magic model cannot load, the lab fails visibly
instead of falling back.

## Controls

| Key | Action |
|---|---|
| WASD / mouse | Move, look (click the window first to capture the mouse) |
| 1 / 2 / 3 | Heat / push / heat then push |
| Q / E | Toggle heat / push in the recipe; insertion order is execution order |
| 4 / 5 | Experimental excavate / fill tools |
| LMB / RMB | Execute selected action / read target |
| F5 / F9 | Save / load the integrated world |
| R | Reset the world (the existing save is kept) |
| Esc | Release the cursor |

Walk toward the stones on the platform and aim within reach. Behind them is the editable
ridge: approach its exposed side, press 4 and click to carve a block, press 5 to put
retained material back into an empty cell. Heat, push, excavate and fill all draw from
one mana pool. Costs and tools are temporary engineering placeholders.

## What to expect

Stones you can heat and shove, a ridge you can dig into, one shared mana bar, one save
slot (F5/F9) stored under `%APPDATA%\Godot\app_userdata\` in a folder named after the project ("MAO _ World Lab").
Loading returns you to the safe platform.

## Not verified

This build was produced on Linux in CI and **has never been run on Windows by the agent
that made it**; no display or GPU was available. The Linux headless test suite (24/24
integrated tests) passed for the code, but the Windows export, rendering, input feel,
mouse capture and performance are untested. Expect rough edges.

## Known limits

No production spell graph, no infinite terrain, no multiplayer, no sound. Terrain is the
temporary Godot/GDScript layer. Unsigned exe; the zip is about 100 MB because it bundles
the Godot engine and the .NET runtime.

## Report a problem

Open an issue in the repository. Include the zip name (it contains the commit),
your Windows version and GPU, what you pressed, and the log file from
`%APPDATA%\Godot\app_userdata\MAO _ World Lab\logs\godot.log`. Do not attach personal files.
