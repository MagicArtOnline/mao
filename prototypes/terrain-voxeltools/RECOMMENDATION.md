# Terrain representation: recommendation (not a decision)

Status: **recommendation only**. Per AGENTS.md nothing here is an approved decision; no engine, language or
terrain choice is recorded. Evidence: [README.md](README.md) (what was run) and the official sources below.

## What is documented vs what we tested

| Claim | Source | Tested here |
|---|---|---|
| Licence MIT (Copyright 2016-2024 Marc Gilleron) | GitHub licence metadata; `LICENSE.md` bundled in the release zip | read, not legal advice |
| Two editions: custom-engine **module** (primary) and **GDExtension** (newer, "less testing") | [Getting Voxel Tools](https://voxel-tools.readthedocs.io/en/latest/getting_the_module/) | n/a |
| GDExtension release `v1.7x` (2026-08-20), "for Godot 4.5+", `compatibility_minimum = 4.4.1`; release notes: "hasn't gone through much testing" | [release v1.7x](https://github.com/Zylann/godot_voxel/releases/tag/v1.7x) | **loads and runs on official Godot 4.8 Standard and 4.8 .NET** (4.8 is newer than anything the docs name) |
| Prebuilt module build `v1.7` is **Godot 4.7.2** custom build (no 4.8, no mono) | [release v1.7](https://github.com/Zylann/godot_voxel/releases/tag/v1.7) | not downloaded |
| Mono module builds "no longer work out of the box"; you must generate the SDK yourself | getting_the_module, "C# support" | not tried |
| Extension from C#: no typed API, only `Call/Get/Set/ClassDB.Instantiate` | same section | **confirmed**: 2/2 C# smoke checks pass that way |
| Server-authoritative multiplayer via `VoxelTerrainMultiplayerSynchronizer`; page calls it "very experimental" | [multiplayer](https://voxel-tools.readthedocs.io/en/latest/multiplayer/) | class exists in the extension; behaviour not tested |
| Docs disclaimer: "hobbyist experiments ... by no means a fits-all solution" | [index](https://voxel-tools.readthedocs.io/en/latest/) | n/a |
| Zip integrity | GitHub asset digest (no project-published checksum) | sha256 `600737...a2d8` matched; `setup.sh` re-verifies |

## Criteria (from plan/PLATFORM-AND-ENGINE.md and the terrain README)

| Criterion | Keep hand-made chunks | Voxel Tools (GDExtension 1.7x) |
|---|---|---|
| Editable, 3D (tunnels under a roof) | Yes at 2,048 cells; synchronous full-chunk rebuild (18 ms for 4 cells) will not scale to a real world | Yes; `VoxelTool.set_voxel`, async meshing, 0.0 ms call cost. Streaming, LOD, smooth (Transvoxel) and blocky meshers exist |
| Collision | Trimesh per chunk, works | Works headless across a block seam (tested) |
| Persistence | Tiny deltas against a named baseline (188 B), with validation we wrote | Whole-block SQLite (20 KB at this size); no delta/baseline concept, so a version-stable "edits only" save needs our own layer |
| .NET | Pure GDScript now; core could be C# | Loads in .NET editor, but C# only through reflection (strings, no types); core can stay in C# and wrap a thin GDScript/Call adapter |
| Maintenance burden, small team | We own every bug and all future features | Mostly owned by one maintainer; extension flagged lightly tested; Godot upgrades can outrun it (4.8 worked today, not guaranteed later) |
| Licence | Ours | MIT, compatible with any later choice |
| Multiplayer/authority later | Our model is small and easy to make authoritative, but we write sync | Documented server-authoritative synchroniser, experimental |
| Binary/footprint | none | 54 MB zip, Linux/Win/macOS/mobile libs; about +12 MB RSS in this run |

## Recommendation

1. **Do not adopt Voxel Tools yet, and do not extend the hand-made mesher into a production engine.** Choose
   the representation after the open items below; the evidence only shows that Voxel Tools can reproduce the
   spike's behaviour and is cheap to try, not that it fits the game.
2. **If a real-world terrain prototype is next, use Voxel Tools GDExtension behind a small `Terrain` interface**
   (`is_solid`, `edit`, `ray`, `save/load deltas`) owned by us, so the plugin, the hand-made chunks or a
   third option are swappable. This is the only choice that keeps the project's .NET direction intact without
   a custom engine build.
3. **Third option worth a look:** heightmap/chunk base with tunnels and spell craters as bounded edit volumes
   (SDF or box edits stored as our own delta list), meshed by the Voxel Tools smooth mesher only where edits
   exist. It keeps our delta save format, and uses the plugin for what is hard (meshing, streaming, LOD).
   Not tested.
4. **Rejected for now:** building the module for Godot 4.8 + mono. Documented as the plugin author's own
   pain point (self-generated NuGet SDK), and the GDExtension already runs on 4.8 .NET.

## Not proven (needed before choosing)

- GPU/render cost, memory and meshing time at a real view distance; the smooth mesher; LOD edits. All
  numbers here are headless, 2,048 cells, one run per scenario.
- Exported builds (templates, Windows target) and the editor workflow; only headless Linux was run.
- Multiplayer behaviour; concurrent edits; undo/rollback of a spell's terrain change.
- Save format stability across plugin versions; delta-only persistence on top of the stream.
- Whether the plugin keeps pace with Godot releases (v1.7x names 4.5+, not 4.8) and C#-from-extension
  progress; the `is_area_editable`/`bounds` behaviour noted in README.

## Addendum 2026-12-27 (after D140): evidence from the port, facts only

No decision is recorded here beyond [D140](https://github.com/MagicArtOnline/mao-plan/blob/main/plan/decisions/D140-APPROVED.md).

- An engine-independent port exists ([terrain-core-dotnet](../terrain-core-dotnet/README.md)); the same 74-step
  scenario produced identical normalized traces on the C# delta model, the hand-made sandbox (via a thin adapter) and
  the Voxel Tools backend, and the third-option variant. The 15 hand-made refusals carry no reason (restore returns a bool).
- With our delta list as the only save, the plugin needs no stream: save 106 bytes for 4 edits and 418 bytes for 26,
  against 20,480 bytes of SQLite; the plugin's voxels matched the list after every scenario step.
- The third option (item 3 above) was built for the small site and works there: base box collision from our data, plugin
  meshing/collision only in blocks that hold edits (fresh site: no plugin terrain object at all). Costs seen: about
  97 ms for the first edit of a region, plugin bounds snap to 16-voxel blocks, a region cannot yet go back to base-only.
- Still not proven: everything under "Not proven" above (GPU, large worlds, LOD, export, multiplayer, plugin-version
  stability of the generator/blocks), plus smooth/SDF edit volumes for the third option and a real heightmap base.
