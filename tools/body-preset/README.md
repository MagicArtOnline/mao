# Body preset

Writes one character of the character lab as a file the game loads without the lab: `game/body/presets/traveller.scn`.

```sh
tools/body-preset/bake.sh                      # traveller, from traveller.txt and origin/dev/character-lab
tools/body-preset/bake.sh NAME "10+hair:4" REF # another file, another character, another version of the lab
```

It takes the lab from git into a throwaway copy, builds it there, lets `Bake.cs` save the character and removes the copy. It never touches
`labs/`. `traveller.txt` is a preset number of the lab's `People.cs` with changed fields. The file keeps the record and the lab's version in the
metas `record` and `baked_from`.

`Bake.cs` puts each material's shader into the file whole and adds what the game needs: fading by dots when the camera is close, and less
ambient light in dug places. It fails when a shader does not compile.

Needs what `tools/screenshot` needs. It goes away when the lab is merged: see [game/body](../../game/body/README.md).
