# render-bench

A small Windows program that shows one scene in the proposed look (stylised realism, no outlines) and measures what each
rendering feature costs on a real graphics card. It exists so the renderer choice rests on measurements.

Standalone Godot 4.8 project in GDScript. It shares no code with `game/`, holds no simulation, and decides nothing about
terrain representation or engine. Every mesh and texture is made in code; there are no downloaded assets.

## Use it (Windows)

Unzip, double-click `MAO-Render-Bench.exe`, wait. Measuring starts by itself after 15 seconds and is planned to take under
3 minutes. Esc stops it. `Start-Vulkan.bat` does the same; `Start-D3D12.bat` runs the same test on Direct3D 12.
Results go to `results/` next to the program, or to the Godot user folder if that is not writable; the screen shows where.

Free look: WASD and mouse, Q/E down/up, Shift faster, `1`-`0` toggle features, `G` grass, `P` preset, `T` morning/dusk,
`M` magic, `X` dig, `H` help, Esc menu.

## What it measures

- Fixed 1920x1080 picture, vsync off, full screen, the same camera flight for every setup (1.2 s settle, 4.6 s measured).
- A warm-up shows every setup once, so shader compilation is not timed. `pipeline_compilations` in the JSON should be 0.
- Base, then base plus one of: SDFGI (full and half resolution), volumetric fog, SSAO, SSIL, contact shadows, soft shadows,
  SSR, glow, grass 0 / 50 / 200 %, TAA, FSR2 quality, 1500 particles with 4 lights.
- Low, medium and high presets, high with FSR2, high in the morning, and base again to reveal heat or clock drift.
- Digging one terrain chunk with SDFGI on: worst frame for the edit alone and with SDFGI switched off and on.
- Per setup: average, 95th and 99th percentile frame time, Godot's viewport GPU and CPU times, draw calls, primitives,
  video memory. Per run: adapter, driver, renderer, resolution.

If Godot falls back to OpenGL the program says so, measures nothing and writes a file with status `fallback_to_opengl`.
A software driver or an unexpected driver is also reported. No network use; the files hold no user name, PC name or path,
and saving is refused if one is found in the text.

Limits: features are measured one at a time, so costs do not simply add up. The contact-shadow project setting is always on
and toggled per light, so base may carry a small fixed cost. Grass density is an even thinning, not a level-of-detail system.

## Build and check

```sh
labs/render-bench/build-windows.sh                       # zip and sha256 in labs/render-bench/dist/
GODOT=godot labs/render-bench/selftest.sh                # no graphics needed; exit 0 = passed
GODOT=godot labs/render-bench/render-check.sh /tmp/out   # full run on software Vulkan (xvfb + Mesa); its timings mean nothing
```

Exit codes with `-- --run`: 0 saved, 2 stopped early, 3 fell back to OpenGL, 4 results not saved. Options: top of `src/main.gd`.

**Not tested on Windows.** The build, launchers and Direct3D 12 option follow the Godot 4.8 documentation. The pinned export
templates do not include the optional Agility SDK libraries, so Direct3D 12 relies on the runtime that ships with Windows.
The shader baker is off (it does not work in a headless export), so the first start compiles shaders and may be slow.
