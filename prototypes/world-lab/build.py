"""Materialize one Godot lab from existing source modules, without checked-in duplicates."""
from argparse import ArgumentParser
from pathlib import Path
from shutil import copy2

ROOT = Path(__file__).resolve().parent
PROTOTYPES = ROOT.parent

def build(mode: str) -> Path:
    dest = ROOT / ".build" / mode
    sources = {
        "core/magic_model.gd": PROTOTYPES / "magic-sandbox/core/magic_model.gd",
        "game/lab.gd": PROTOTYPES / "magic-sandbox/game/lab.gd",
        "core/terrain_model.gd": PROTOTYPES / "terrain-sandbox/core/terrain_model.gd",
        "game/chunk_view.gd": PROTOTYPES / "terrain-sandbox/game/chunk_view.gd",
        "core/site_work.gd": ROOT / "core/site_work.gd",
        "game/world.gd": ROOT / "game/world.gd",
        "game/world.tscn": ROOT / "game/world.tscn",
        "tests/test_world.gd": ROOT / "tests/test_world.gd",
    }
    if mode == "dotnet":
        sources.update({
            "core/backend.gd": ROOT / "dotnet/backend.gd",
            "MagicBridge.cs": ROOT / "dotnet/MagicBridge.cs",
            "MAO.WorldLab.csproj": ROOT / "dotnet/MAO.WorldLab.csproj",
        })
    for path, source in sources.items():
        target = dest / path
        target.parent.mkdir(parents=True, exist_ok=True)
        copy2(source, target)
    if mode == "standard":
        (dest / "core/backend.gd").write_text('extends "res://core/magic_model.gd"\nfunc backend_name() -> String:\n\treturn "GDScript"\n', encoding="utf-8")
    config = (ROOT / "project.template.godot").read_text(encoding="utf-8")
    config += '\n[mao]\nbackend/name="' + ("CSharp" if mode == "dotnet" else "GDScript") + '"\n'
    if mode == "dotnet":
        config += '\n[dotnet]\nproject/assembly_name="MAO.WorldLab"\n'
    (dest / "project.godot").write_text(config, encoding="utf-8")
    return dest

if __name__ == "__main__":
    parser = ArgumentParser()
    parser.add_argument("--mode", choices=["standard", "dotnet"], default="standard")
    args = parser.parse_args()
    print(build(args.mode))
