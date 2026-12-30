# What the traveller is made from

| What | Maker | Licence | From |
|---|---|---|---|
| Base body mesh, adult male shapes, joint places and skin weights | The MakeHuman team (MPFB2) | CC0 1.0 (LICENSE.md, part C: core assets) | https://github.com/makehumancommunity/mpfb2/tree/30c159e4632ce72a6c0c6ec9650987cf432608cc, 2026-12-20 |

Of it the game shows only the hands; the body serves for measures, joints and weights and is not in any file of the game. The scripts read no file about children or private parts (`FORBIDDEN` in [source.py](source.py)). Head, hair, eyes,
clothes and all shading are made by the scripts here; the one picture, `cloth_folds.png`, is drawn by `patches.py` from the folds and seams told in `outfit.py`.

SHA-256 of the files that are read, below `src/mpfb/data/`:

```
8e761e6624b8f54536409135d1636da63b32486a90d4897f84e121d144f6fb4c  3dobjs/base.obj
b324ddb4b707721c19630bfadb87c3e3b38eed3b6e4590bb3cead43ea918f799  rigs/standard/rig.game_engine.json
9f4a773e74ce5ba08415b4f30070338e9f75bae5971b5075b10cd6b9caa58473  rigs/standard/weights.game_engine.json
8cb1417bc55ae5ec8aa99f90734e81ed5fbb556511ff6a2c00e0534b70911444  mesh_metadata/basemesh_vertex_groups.json
```

The shape targets are named in [form.py](form.py); `source.py` refuses any other commit of the source.
