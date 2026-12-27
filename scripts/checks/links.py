#!/usr/bin/env python3
"""Report broken relative links and anchors in the repo's Markdown files.

Same logic as the link check in the mao-plan CLAUDE.md, restricted to git-tracked
and new Markdown files (so a vendored addon or build output is never scanned).
The last line of a clean run is `0 broken`. Exit 1 when anything is broken.
"""
import pathlib, re, subprocess, sys, urllib.parse

ROOT = pathlib.Path(__file__).resolve().parents[2]


def anchors(text):
    headings = re.findall(r'^#{1,6}\s+(.+?)\s*$', text, re.M)
    slugs = {re.sub(r'[^\w\- ]', '', h.lower()).replace(' ', '-') for h in headings}
    return slugs | set(re.findall(r'<a id="([^"]+)"', text))


def markdown_files():
    out = subprocess.run(['git', 'ls-files', '--cached', '--others', '--exclude-standard', '*.md'],
                         cwd=ROOT, capture_output=True, text=True, check=True).stdout
    return [ROOT / p for p in out.splitlines() if (ROOT / p).exists()]


def main():
    bad = 0
    for doc in markdown_files():
        text = re.sub(r'```.*?```', '', doc.read_text(encoding='utf-8'), flags=re.S)
        for link in re.findall(r'\]\(([^)\s]+)\)', text):
            if re.match(r'\w+:', link):
                continue
            path, _, anchor = link.partition('#')
            target = doc.parent / urllib.parse.unquote(path) if path else doc
            if not target.exists() or (anchor and target.is_file() and
                                       urllib.parse.unquote(anchor) not in anchors(target.read_text(encoding='utf-8'))):
                print(f'{doc.relative_to(ROOT)}: {link}')
                bad += 1
    print(bad, 'broken')
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
