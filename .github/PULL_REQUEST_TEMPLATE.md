## What and why

Refs #

## Checks

- [ ] `python3 tools/run_all.py` passes (say which of `--godot` parts you ran; mark the rest unverified)
- [ ] If a check was added or changed: `python3 scripts/counts.py` refreshed the counts in CLAUDE.md
- [ ] If a file under `contracts/` changed: the commit says why and which design text it follows
- [ ] If a persisted format changed: new version plus migration
- [ ] New Godot scripts come with their `.uid` files

## Hygiene

- [ ] No private design text copied from `mao-plan`, no secrets, personal data or machine-specific paths
- [ ] Commits use the GitHub noreply email
- [ ] No licence file added (none is chosen; that is the owner's decision)
