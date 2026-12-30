# builderauto

Blue Print Auto by MuZo: turns decals, images, text, meshes and models into block builds.

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/freetoplayshadster-coder/builderauto/main/BluePrintAuto.lua"))()
```

You need the Build, Shape and Paint tools. Delete is needed for Undo and for fixing blocks that grew too far.

1. Type an ID, write text, or pick one of your decals.
2. **Import** shows a preview with the number of blocks and a time estimate.
3. **Auto Build** builds it. Stop and Auto Build again continues where it left off.

| Button | What it does |
|---|---|
| Size | 16 to 128, or type your own (8 to 128) |
| Detail | Fewer colors means fewer blocks and a faster build. Full = exact colors |
| BG | Remove cuts out a plain background |
| Speed | Safe, Normal, Fast, or Old (how the first version built, to compare) |
| Undo | Deletes your last build. Only touches blocks this script placed |

After every build a speed report is copied to your clipboard and printed in the F9 console. If a build is slow, that report shows why.

## Tests

With [Lune](https://github.com/lune-org/lune), from this folder:

```bash
lune run tests/ui
lune run tests/servers
lune run tests/bench
```

They run the real script on a simulated game, so they can't prove how fast the real server is.
