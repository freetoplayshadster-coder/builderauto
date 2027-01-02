# builderauto

Blue Print Auto by MuZo: turns decals, images, text, meshes and models into block builds.

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/freetoplayshadster-coder/builderauto/main/BluePrintAuto.lua"))()
```

You need the Build, Shape and Paint tools. Delete is needed for Undo and for fixing blocks that grew too far.

1. Pick what to build:
   - **ID**: a decal, image, mesh or model ID, a link to a picture on the web, or a build code from a friend
   - **Text**: write words, pick a color. Knows Turkish and most other Latin letters, and signs like ♥ ★ ₺ €
   - **Shapes**: ball, heart, stairs and more in the size and color you choose, plus ready-made builds: house, castle, snowman, mushroom, rocket, gift, smiley, sword, car, boat, cake, lighthouse, bridge, cat, robot, plane, flower, crown, throne, pumpkin, duck, skull, tank, ice cream, and a maze that's new every time
   - **Decals**: choose Decals, Meshes or Models and type something in the search bar to find them in the Creator Store, or click one of your own. Meshes and models are built in 3D
   - **Saves**: things you built before
2. A preview appears with the number of blocks and a time estimate. Move it with the buttons under Auto Build.
3. **Auto Build** builds it. Stop and Auto Build again continues where it left off.

| Button | What it does |
|---|---|
| Size | 16 to 128, or type your own (8 to 128) |
| Direction | Flat on the ground, or Up like a wall |
| Speed | Safe, Normal (up to 400 actions per second, starts at half of that and only speeds up while nothing gets lost), Fast (600), Turbo (1000, some games may kick you for that), or Old (how the first version built, to compare) |
| Detail | Fewer colors means fewer blocks and a faster build. Full = exact colors |
| BG | Remove cuts out a plain background |
| Thick | Pictures and text 1, 2, 4 or 8 studs thick. Relief = bright parts of a picture stick out further, like a 3D landscape |
| Board | A colored board behind text |
| Frame | A colored edge around a picture |
| Letters | Normal, bold, outlined, or both |
| Style | Changes the colors: Vivid, Bright, Dark, Gray, Sepia, Invert |
| Left, Right, Away, Near, Up, Down, Rotate | Move the preview one stud, or turn it |
| Colors | For text and shapes (ready-made builds too: white keeps their own colors): click one, type a code like `#ff8800`, or **My picture** to put the last imported picture on it |
| Mirror | Flips the preview left to right |
| x1 | Repeats the build 2, 3, 5 or 10 times in a row |
| Saves > Copy the build next to me | Saves the closest build on the server, yours or a friend's: everything that touches the block nearest to you |
| Guard | Against griefers. After building, keeps watching until you press Stop: puts back what gets deleted, repaints what gets painted, and deletes what others add in, against or right above your build. Blocks that were there before you built are left alone. Needs the Delete tool. Turn it off when a friend wants to build with you |
| Undo | Deletes your last build. Only touches blocks this script placed |
| More > Find the fastest speed | Builds the same small thing at every speed, deletes it again and keeps the fastest. Stand on an empty flat spot |
| More > Language | English or Turkish. Follows your Roblox language until you change it |
| More > Sound, Go back, Chat | Sound when a build is finished, return to where you started, chat messages (see below) |
| Right Shift | Hides or shows the menu |

**Saves**: "Save everything I built" writes all your blocks on this server to a file. Click its name later to place it in front of you, or **Spot** to put it exactly where it stood. Your executor must be able to save files.

The build you started last is always in the list as **Last build**. If you get kicked or the game crashes, run the script again, go to Saves and press Spot next to it, then Auto Build: it continues with what is missing.

**Share** copies a build as a text code. A friend pastes it in the ID box and presses Import. Long codes can also go on a page like Pastebin: paste the link to the raw text instead.

**Delete everything I built** removes all your blocks on this server, also the ones you placed by hand. It asks first.

**Pictures**: when Roblox doesn't let scripts read a decal, its public preview picture is used instead. Links to JPG, WebP or GIF pictures are converted by the free website wsrv.nl, so that site sees the link you typed. PNG links are read directly.

The first build on a game can take a few extra seconds, because the script measures how fast the game lets you use each tool. It remembers that for a day.

After every build a speed report is copied to your clipboard and printed in the F9 console. If a build is slow, that report shows why.

On phones and tablets the menu is smaller and scrolls. Import, Auto Build, Stop and the messages always stay in view. Drag the title to move it, press **-** to fold it away.

While it's building, the script also keeps Roblox from kicking you for being idle.

**Chat**: say `glitch` and your own name (`glitch me` works too) to stop and go back to where you started. The start of your username or display name is enough, from 3 letters. Only you can do that. When somebody uses an admin command on you, like `;clearinv yourname`, the script answers "Aye mate! Why you clearinv me!". It also knows glitch, kill, jail, freeze, fling, mute, slap, explode and about 15 more, and it notices when all your tools are suddenly gone. At most one answer every 10 seconds, and More > Chat switches it all off. Write your own answer in the box under it: `%user%` becomes the player who did it, `%command%` what they did. Empty = the normal answer.

**Tools taken away while building**: you are put back where you started and the build waits up to 15 minutes. Get your tools back and it goes on by itself.

## Tests

With [Lune](https://github.com/lune-org/lune), from this folder:

```bash
lune run tests/ui
lune run tests/servers
lune run tests/bench
lune run tests/monkey
```

They run the real script on a simulated game, so they can't prove how fast the real server is.
