#!/usr/bin/env python3
"""Architecture check: the dependency rule of docs/ARCHITECTURE.md, as code.

  python3 scripts/checks/architecture.py        # exit 1 and one line per violation

Rules (comments are ignored in C#; paths are relative to the repo root):
  R1  core/ (libraries AND their checks) must not reference Godot or another engine namespace.
  R2  core/MAO.Core and core/MAO.Terrain (the libraries) must not use System.IO, the wall clock
      (DateTime/DateTimeOffset Now/UtcNow/Today, Stopwatch, Environment.TickCount) or an unseeded Random.
      The *.Checks projects are test hosts and may read files.
  R3  No <PackageReference> in any core/**/*.csproj (core stays dependency-free), and no
      <ProjectReference> that leaves core/.
  R4  Nothing outside labs/ and tools/ may depend on labs/: csproj/cs/gd/py/sh/yml/json/godot/tscn
      files there must not reach into labs/ (Markdown may link to it; a workflow's path filter
      `- 'labs/**'` and YAML comments do not count).
"""
import pathlib, re, sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
SELF = pathlib.Path(__file__).resolve()
SKIP_DIRS = {'bin', 'obj', '.git', '.godot', '.mono', '__pycache__', 'addons', '.vs'}
LIBRARIES = ('core/MAO.Core/', 'core/MAO.Terrain/')

ENGINE = re.compile(r'\busing\s+(?:static\s+)?(?:Godot|GodotSharp|UnityEngine|Unity\.|Stride|FlaxEngine)\b'
                    r'|\b(?:Godot|UnityEngine)\.[A-Z]')
SYSTEM_IO = re.compile(r'\bSystem\.IO\b|\busing\s+System\.IO\b|\b(?:File|Directory|FileStream|StreamReader|StreamWriter)\.')
CLOCK = re.compile(r'\bDateTime(?:Offset)?\.(?:Now|UtcNow|Today)\b|\bStopwatch\b|\bEnvironment\.TickCount\b')
RANDOM = re.compile(r'\bnew\s+(?:System\.)?Random\s*\(\s*\)|\bRandom\.Shared\b|\bGuid\.NewGuid\b')
PACKAGE = re.compile(r'<PackageReference\b')
PROJREF = re.compile(r'<ProjectReference\s+Include="([^"]+)"')
LABS = re.compile(r'(?:^|[^A-Za-z0-9_-])labs[/\\]')
# A CI path filter or a YAML comment only decides when the workflow runs; it is not a dependency.
FILTER_OR_COMMENT = re.compile(r"^\s*(?:#|-\s*'labs/\*\*')")


def files(base, suffixes):
    for p in sorted((ROOT / base).rglob('*')):
        if p.is_file() and p.suffix in suffixes and not (set(p.relative_to(ROOT).parts) & SKIP_DIRS):
            yield p


def strip_cs_comments(text):
    text = re.sub(r'/\*.*?\*/', lambda m: '\n' * m.group(0).count('\n'), text, flags=re.S)
    return re.sub(r'//[^\n]*', '', text)


def main():
    bad = []

    def fail(path, line, rule, msg):
        bad.append(f'{path.relative_to(ROOT)}:{line}: {rule} {msg}')

    for p in files('core', {'.cs'}):
        rel = p.relative_to(ROOT).as_posix()
        lib = rel.startswith(LIBRARIES)
        for n, line in enumerate(strip_cs_comments(p.read_text(encoding='utf-8')).splitlines(), 1):
            if ENGINE.search(line):
                fail(p, n, 'R1', 'engine namespace in core: ' + line.strip())
            if lib and SYSTEM_IO.search(line):
                fail(p, n, 'R2', 'System.IO in a core library: ' + line.strip())
            if lib and CLOCK.search(line):
                fail(p, n, 'R2', 'wall clock in a core library: ' + line.strip())
            if RANDOM.search(line):
                fail(p, n, 'R2', 'unseeded randomness in core: ' + line.strip())

    for p in files('core', {'.csproj', '.props', '.targets'}):
        text = p.read_text(encoding='utf-8')
        for m in PACKAGE.finditer(text):
            fail(p, text[:m.start()].count('\n') + 1, 'R3', 'PackageReference in core')
        for m in PROJREF.finditer(text):
            target = (p.parent / m.group(1).replace('\\', '/')).resolve()
            if not target.is_relative_to(ROOT / 'core'):
                fail(p, text[:m.start()].count('\n') + 1, 'R3', f'ProjectReference leaves core/: {m.group(1)}')

    exts = {'.csproj', '.cs', '.gd', '.py', '.sh', '.yml', '.yaml', '.json', '.godot', '.tscn', '.props', '.targets'}
    for top in sorted(ROOT.iterdir()):
        if top.name in SKIP_DIRS or top.name in ('labs', 'tools') or not top.is_dir():
            continue
        for p in files(top.name, exts):
            if p == SELF:
                continue
            for n, line in enumerate(p.read_text(encoding='utf-8', errors='replace').splitlines(), 1):
                if LABS.search(line) and not FILTER_OR_COMMENT.match(line):
                    fail(p, n, 'R4', 'depends on labs/: ' + line.strip()[:100])
    for p in ROOT.glob('*.*'):
        if p.is_file() and p.suffix in exts and p != SELF:
            for n, line in enumerate(p.read_text(encoding='utf-8', errors='replace').splitlines(), 1):
                if LABS.search(line) and not FILTER_OR_COMMENT.match(line):
                    fail(p, n, 'R4', 'depends on labs/: ' + line.strip()[:100])

    for b in bad:
        print(b)
    print(f'architecture: {len(bad)} violation(s)')
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
