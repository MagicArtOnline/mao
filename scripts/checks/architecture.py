#!/usr/bin/env python3
"""Architecture check: the dependency rule of docs/ARCHITECTURE.md, as code.

  python3 scripts/checks/architecture.py            # exit 1 and one line per violation
  python3 scripts/checks/architecture.py --selftest # prove each rule fires on each core project (CI runs it)

Rules (comments are ignored in C#; paths are relative to the repo root):
  R1  core/ (libraries AND their checks) must not reference Godot or another engine namespace.
  R2  core/MAO.Core, core/MAO.Terrain, core/MAO.SourceLedger, core/MAO.WorldGen and core/MAO.Character (the libraries) must not use
      System.IO (but `using System.IO.Compression;`, bytes in memory, is fine), the wall clock
      (DateTime/DateTimeOffset Now/UtcNow/Today, Stopwatch, Environment.TickCount) or an unseeded Random.
      The *.Checks projects are test hosts and may read files.
  R3  No <PackageReference> in any core/**/*.csproj (core stays dependency-free), and no
      <ProjectReference> that leaves core/.
  R4  Nothing outside labs/ and tools/ may depend on labs/: csproj/cs/gd/py/sh/yml/json/godot/tscn
      files there must not reach into labs/ (Markdown may link to it; a workflow's path filter
      `- 'labs/**'` and YAML comments do not count).
  R5  core/MAO.SourceLedger, core/MAO.WorldGen and core/MAO.Character depend on nothing: no <ProjectReference> at all
      (not even to another core project).
"""
import pathlib, re, shutil, sys, tempfile

ROOT = pathlib.Path(__file__).resolve().parents[2]
SELF = pathlib.Path(__file__).resolve()
SKIP_DIRS = {'bin', 'obj', '.git', '.godot', '.mono', '__pycache__', 'addons', '.vs'}
LIBRARIES = ('core/MAO.Core/', 'core/MAO.Terrain/', 'core/MAO.SourceLedger/', 'core/MAO.WorldGen/', 'core/MAO.Character/')
NO_DEPENDENCY = ('core/MAO.SourceLedger/', 'core/MAO.WorldGen/', 'core/MAO.Character/')

ENGINE = re.compile(r'\busing\s+(?:static\s+)?(?:Godot|GodotSharp|UnityEngine|Unity\.|Stride|FlaxEngine)\b'
                    r'|\b(?:Godot|UnityEngine)\.[A-Z]')
# System.IO.Compression alone is allowed: it packs bytes in memory (a share code, baked data) and opens no file.
SYSTEM_IO = re.compile(r'\bSystem\.IO\b(?!\.Compression\s*;)|\b(?:File|Directory|FileStream|StreamReader|StreamWriter)\.')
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


def scan(root):
    """All violations under root (a repository root, or a copy of its core/)."""
    global ROOT
    ROOT = root
    bad = []

    def fail(path, line, rule, msg):
        bad.append(f'{path.relative_to(ROOT).as_posix()}:{line}: {rule} {msg}')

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
        rel = p.relative_to(ROOT).as_posix()
        for m in PROJREF.finditer(text):
            if rel.startswith(NO_DEPENDENCY):
                fail(p, text[:m.start()].count('\n') + 1, 'R5', f'ProjectReference in a project that depends on nothing: {m.group(1)}')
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

    return bad


# One violating file per rule, written into each core project of a throw-away copy; every one must be reported.
SELFTEST_CASES = (
    ('R1', 'Selftest.cs', 'using Godot;\nclass Selftest {}\n'),
    ('R2', 'Selftest.cs', 'class Selftest { string Read() => System.IO.File.ReadAllText("x"); }\n'),
    ('R2', 'Selftest.cs', 'class Selftest { long Now() => System.DateTime.UtcNow.Ticks; }\n'),
    ('R2', 'Selftest.cs', 'class Selftest { int R() => new System.Random().Next(); }\n'),
    ('R3', 'Selftest.csproj', '<Project><ItemGroup><PackageReference Include="Foo" Version="1" /></ItemGroup></Project>\n'),
    ('R3', 'Selftest.csproj', '<Project><ItemGroup><ProjectReference Include="../../../elsewhere/Foo.csproj" /></ItemGroup></Project>\n'),
    ('R4', 'selftest.json', '{"path": "labs/anything"}\n'),
)
SELFTEST_PROJECTS = ('MAO.Core', 'MAO.Terrain', 'MAO.SourceLedger', 'MAO.WorldGen', 'MAO.Character')


def selftest():
    """Rules must fire for every library, not only for the one they were written for."""
    real = ROOT
    problems = []
    tmp = pathlib.Path(tempfile.mkdtemp(prefix='mao-arch-selftest-')).resolve()  # resolved: Windows temp dirs have 8.3 short names
    try:
        shutil.copytree(real / 'core', tmp / 'core', ignore=shutil.ignore_patterns(*SKIP_DIRS))
        clean = scan(tmp)
        if clean:
            problems.append('the unmodified copy of core/ already reports violations: ' + clean[0])
        for project in SELFTEST_PROJECTS:
            for rule, name, content in SELFTEST_CASES:
                target = tmp / 'core' / project / name
                target.write_text(content, encoding='utf-8')
                try:
                    hit = [b for b in scan(tmp) if b.startswith(f'core/{project}/{name}:') and f': {rule} ' in b]
                finally:
                    target.unlink()
                if not hit:
                    problems.append(f'{rule} did not fire for core/{project}/{name}: {content.strip()[:60]}')
        # These depend on nothing: a reference to a sibling core project is a violation (R5).
        for alone in NO_DEPENDENCY:
            target = tmp / alone / 'Selftest.csproj'
            target.write_text('<Project><ItemGroup><ProjectReference Include="../MAO.Core/MAO.Core.csproj" /></ItemGroup></Project>\n')
            try:
                if not [b for b in scan(tmp) if ': R5 ' in b]:
                    problems.append(f'R5 did not fire for a ProjectReference from {alone} to core/MAO.Core')
            finally:
                target.unlink()
        if scan(tmp):
            problems.append('the copy is not clean again after the selftest cleaned up')
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    for q in problems:
        print('selftest: ' + q)
    total = len(SELFTEST_PROJECTS) * len(SELFTEST_CASES) + len(NO_DEPENDENCY)
    print(f'architecture selftest: {total - len(problems)}/{total} planted violations caught' if not problems
          else f'architecture selftest: {len(problems)} problem(s)')
    return 1 if problems else 0


def main():
    global ROOT
    ROOT = pathlib.Path(__file__).resolve().parents[2]
    if '--selftest' in sys.argv[1:]:
        return selftest()
    bad = scan(ROOT)
    for b in bad:
        print(b)
    print(f'architecture: {len(bad)} violation(s)')
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
