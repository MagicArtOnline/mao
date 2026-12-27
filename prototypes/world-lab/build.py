"""Materialize one Godot lab from existing source modules, without checked-in duplicates."""
from argparse import ArgumentParser
from pathlib import Path
from shutil import copy2

ROOT = Path(__file__).resolve().parent
PROTOTYPES = ROOT.parent

def build(mode: str) -> Path:
    dest = ROOT / ".build" / mode
    sources = {
        "game/lab.gd": PROTOTYPES / "magic-sandbox/game/lab.gd",
        "core/terrain_model.gd": PROTOTYPES / "terrain-sandbox/core/terrain_model.gd",
        "game/chunk_view.gd": PROTOTYPES / "terrain-sandbox/game/chunk_view.gd",
        "core/site_work.gd": ROOT / "core/site_work.gd",
        "game/world.gd": ROOT / "game/world.gd",
        "game/world.tscn": ROOT / "game/world.tscn",
        "tests/test_world.gd": ROOT / "tests/test_world.gd",
        "tests/test_graph_bridge.gd": ROOT / "tests/test_graph_bridge.gd",
    }
    # The magic model is always the C# MAO.Core behind a bridge. The temporary GDScript
    # model (prototypes/magic-sandbox/core/magic_model.gd) is no longer part of this project.
    sources.update({
        "core/magic_model.gd": ROOT / "dotnet/magic_model.gd",
        "MagicBridge.cs": ROOT / "dotnet/MagicBridge.cs",
        "MAO.WorldLab.csproj": ROOT / "dotnet/MAO.WorldLab.csproj",
    })
    for path, source in sources.items():
        target = dest / path
        target.parent.mkdir(parents=True, exist_ok=True)
        copy2(source, target)
    config = (ROOT / "project.template.godot").read_text(encoding="utf-8")
    config += '\n[mao]\nbackend/name="CSharp"\n'
    config += '\n[dotnet]\nproject/assembly_name="MAO.WorldLab"\n'
    (dest / "project.godot").write_text(config, encoding="utf-8")
    return dest

if __name__ == "__main__":
    parser = ArgumentParser()
    parser.add_argument("--mode", choices=["dotnet"], default="dotnet", help="only mode; kept so older commands still work")
    args = parser.parse_args()
    print(build(args.mode))
