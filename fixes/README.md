# Fixes to libraries

Files of the libraries the engine is built with that needed a fix, kept here instead of changing the library itself (which is
installed for the whole computer and shared with other projects). Each folder is named after the library and the version its file
came from, and `Project.xml` adds it to the build right after the library, so the file here is the one that gets used.

**When a library is updated, its folder here has to go** (and its line in `Project.xml`): the file would otherwise replace the new
version's with the old one. Every change is marked with `VORTEX ENGINE` on the file.

Small changes don't need a copy of the file: they're made on the library's own when the game is built, by
[`backend.macro.LibraryHooks`](../source/backend/macro/LibraryHooks.hx). See [the end of this page](#made-when-the-game-is-built).

## haxe-4.3.7

`haxe/atomic/AtomicInt.hx`, a number several threads can change at the same time (`AtomicBool` is made of it). It's part of Haxe, not of
a library. On C++ it kept the address of the number and nothing else (`cpp.Pointer.ofArray([value])`), and the garbage collector doesn't
follow those: the memory was given to something else while the number was still in use, and each write went over what was there now. The
only thing in the game with these numbers is the video player of hxvlc 2.3.5, which writes a zero every frame while a video is open, so
half of some other address became zero and the game closed without any error, at any moment (5 of 15 tries of a song that opens three
videos at its start). Now the array itself is kept.

It has to go when Haxe is updated to a version with this fixed: look for `cpp.Pointer.ofArray` in `std/cpp/_std/haxe/atomic/AtomicInt.hx`.

## hxcpp-4.3.2

The CPPIA host can link a compiled class to a parent exported by an active module. Member names, return types and interface slots are resolved using the module that owns them. The Haxe build macro applies the patch to a copy of the official sources under the target's object directory. The cross-module changes come from [the live-class change used by V-Slice](https://github.com/FunkinCrew/hxcpp/commit/f9b231384757).

The host publishes classes after linking succeeds. Older SDK calls to sound loading, playback and play-state transitions receive their missing trailing defaults. Compiled field reads and writes can resolve getters and setters on the V-Slice facade. Group views use named access for `group`, `members` and `length` because their native layout can differ from Flixel's.

Compiled object comparisons use the same character identity for native sprites in groups and the SDK objects returned by character getters. This applies to both the interpreter and JIT.

When a compiled call to `funkin.Paths.image` needs a string, the interpreter and JIT use `imagePath` to return the file path. Calls that expect a graphic still use the original loader. Normal builds skip the full class dumps for named field lookups. Link errors still go to the script log.

On a Mac, its zlib (1.2.11) turns `fdopen` into `NULL`, taking every Mac for the old Mac OS, and the current Xcode stops at its own `stdio.h`. There is no file for this one: `source/Main.hx` gives zlib the option `-Dfdopen=fdopen` on that system, which leaves the function alone. It can go when hxcpp comes with zlib 1.3.1 or newer.

## hxvlc-2.3.5

`hxvlc/openfl/Video.hx`, the video player, and `hxvlc/impl/output/VideoOutput.hx`, where LibVLC leaves its pictures. Three changes.

The first: **the audio goes to OpenAL in pieces of a single size.** LibVLC hands the
audio over in pieces of whatever size the format uses, and the library gives each one to OpenAL as it comes, on buffers that are
used over and over. AAC (`.mp4`) always has the same size, so a buffer never changes size. Vorbis (the `.mkv` cutscenes of V-Slice:
Ugh, Guns and Stress) has a different one each time, so the buffers were made again at another size while OpenAL's mixer played the
ones next to them, and the game closed without any error (inside `lime.ndll`). Now the pieces are put together into ones of 2048
samples before being handed over (`AL_CHUNK_FRAMES`), and a stop or a jump in the video drops the piece that was being put together.
What it costs: the audio is up to 1/20 of a second later.

With hxvlc 2.0.1 it closed the game in the middle of the Stress cutscene on 11 of 15 plays. 2.3.5 fixed the other two problems
2.0.1 had there (the stack the garbage collector was told about, and buffers that nothing held while they played), and closed the
game when a video started right after another one on the same player (2 of 14 tries of Stress, Guns and Ugh in a row; with this change, none of 24).

The second: **the graphics card turns the pictures into RGB.** LibVLC did it with the processor, on every picture, and the result
(3.7 MB for 1280x720, 8.3 MB for 1920x1080) was sent to the graphics card. Now it hands the usual videos over the way they're stored
(I420: 1.4 and 3.1 MB), and `backend/VideoPlanes.hx` draws them on the same texture as always, with the numbers LibVLC uses, so the
colors are the same. Videos stored in other ways (4:4:4, full range...) and graphics cards that can't do it go the old way. The game
also doesn't stand still anymore while LibVLC writes a picture: it takes it on the next frame. `Video.alive` and `shown` are for
`backend/VideoCover.hx`, which doesn't draw what a video covers. On Android, the "Hardware Videos" option has the phone's video chip
read the videos.

The third: **a video stopped while it's starting doesn't freeze the game.** When LibVLC tells the size of a video, the library asked it
back which video track was playing, and that answer waits for the player to be free. `stop()` and `dispose()` keep it until LibVLC's
threads are done, the one asking included, so each one waited for the other forever. The track is now found without asking.

The libVLC of 2.3.5 is aligned for phones with 16 KB memory pages (Android 15 and newer), which
`art/buildScripts/build_android.ps1` checks.

## flxanimate-768740a

`flxanimate/animate/FlxLayer.hx`, a layer of a texture atlas' symbol (the library is installed from git, at commit `768740a`).
When a layer was destroyed, it looked for the images of its filter in Flixel's list of images with `findKeyForBitmap()`, which goes
through every image the game has loaded, and did it even for layers without a filter (almost all of them), where there's nothing to
look for. A character's atlases have hundreds of layers, and a big mod has hundreds of images loaded: taking Boyfriend's atlases off
took 70 ms on a computer, at each change of a mod that changes the stage in the middle of a song.

One change: it only looks when the layer has those images.

`flxanimate/animate/FlxElement.hx` reads Adobe's 16 named matrix fields in row-major order. This avoids sorting field names for every element while loading an atlas. Other field layouts still use the library's numeric ordering.

Each symbol keeps its own transformation point. A weak point would return to Flixel's pool as soon as the animation copied it, allowing unrelated objects to change the pivot of a scaled atlas.

Fewer small objects for each part of an atlas. The garbage collector's full pass takes longer the more objects there are, and the LE SSERAFIM singers' lip sync atlases have 41 thousand parts: the game stopped for 125 ms at each pass, now 55.
- `FlxElement.hx`: the matrix and the color are made the first time they're used. The point and rectangle that every `FlxObject` makes are given back, and `update()` does nothing (an element is never updated as an object). Names that repeat (symbol, instance and bitmap names) are kept once.
- `SymbolParameters.hx` and `interfaces/IFilterable.hx`: the bitmap and filter matrices are made the first time they're used.
- `FlxLayer.hx`: the filter matrix goes through the same property as above.
- `FlxKeyFrame.hx`: the list of callbacks is made the first time one is added, and two matrices it never used are gone.

Filters and colors of symbols are drawn by `flxanimate.PsychFlxAnimate` on the graphics card. Two small changes for it:
- `SymbolParameters.hx`: `_shownAt`, when the picture of a symbol's filters was last drawn, for the oldest ones to be let go first.
- `FlxElement.hx`: a symbol that isn't kept as a picture isn't marked to be drawn again.

`FlxElement.hx` and `FlxKeyFrame.hx` also read the filters that the "Better Texture Atlas" exporter writes (`FlxElement.readFilters()`): a list, each filter with its name in it. The library only knew one field for each filter and saw none in the list.

## openfl-9.5.3

`openfl/display/Shader.hx`, where every shader is compiled. Phones compile shaders by the rules of GLSL ES 1.00, which are stricter
than a computer's (NVIDIA's above all, which most mods were made on), and a shader that didn't compile left what had it invisible:
the characters on V-Slice's Erect stages (their drop shadow uses `fwidth`), and most shaders of some mods.

One change: when a shader doesn't compile, it's tried again written by those rules (`shaders.GLSLCompat`, in the game's own code),
first with the small changes only, then with all of them. What compiles the first time is never changed, and if it doesn't compile
the second time either, the first error is the one given, as before. Measured with Khronos' `glslangValidator` on 141 shaders of mods
and of the game: 28 didn't compile by GLSL ES's rules and 19 of them do with it (and one of the game's own, `pixel.frag`, was fixed by hand). Of the
other 8, two are pieces the game completes before using them, five have errors a strict computer finds too, and one uses arrays
the way only newer GLSL does.

Another one: what every shader with the same code shares is worked out once (`shaders.ShaderCode`). OpenFL searched the whole code for
its uniforms, put it together again to look its program up, and asked the driver where each uniform is, for each shader made. On
runtime shaders it also tried to set each uniform as a variable of the shader's class, and C++ threw an error for each one that isn't
there. A script that makes its shader again on every frame paid for all of that on every frame: 175 microseconds each on a computer,
about 20 now. Each shader still has its own parameters, values and images. The list of codes keeps the 64 used last, only on the
game's own thread. `FlxRuntimeShader`'s copy of that search is left out of the build by `hxc.FlxSpriteMacro.buildRuntimeShader`.

`openfl/display/DisplayObjectRenderer.hx`, where a picture with filters (shaders over a whole camera, `setFilters`) is drawn before
the filters go over it. The game draws it at half the screen's size on phones (`backend.FilterResolution`, the "Shader Resolution"
option), with OpenFL's own `cacheAsBitmapMatrix`. One change, marked `VORTEX ENGINE`: where that picture starts was added to its place
on the screen in its own pixels, which are the screen's only when both have the same size. At half, a camera was shown half the
screen to the right and down. That's only for the size the option sets (`FilterMatrix`): when a script sets `cacheAsBitmapMatrix`, the place is OpenFL's own,
because V-Slice mods move the camera to make up for it.

## Made when the game is built

`source/backend/macro/LibraryHooks.hx` changes the functions below on the library's own code. There's nothing to take out when the library
is updated. If the part it changes isn't there anymore, or is there more than once, the build stops with an error that says which one:
either the library was fixed (take the change out of `LibraryHooks`) or it's written another way (write the change again for it).

**flixel** (6.1.2)
* `FlxPointer.overlaps()`, what the mouse and the touches check sprites with: a sprite that asked for a hitbox in its shape
  (`backend.DynamicHitbox.useDynamicHitbox()`) is only touched where it's seen.
* `FlxPointer.screenX` and `screenY`, which flixel 6 keeps only as names that are always 0, give what they gave on flixel 5, because Psych
  mods' scripts read them.
* `FlxSprite.drawFrameComplex()` and `FlxText.drawComplex()`: what covers the game's 1280x720 covers the window with the Widescreen option
  (`backend.ScreenCover`), and the corners of a camera that is turned, pushed or shaking (`backend.RotatedCameras`).
* `FlxSprite.isOnScreen()`: what a script keeps right outside of the screen stays hidden while the camera is turned.
* `FlxSprite.draw()`: a sprite whose alpha can't change a pixel (0.00001, how mods and Psych load an image before it's needed) is drawn
  only the first times, until its alpha goes up (`backend.FaintSprites`, which has the rules).

**linc_luajit** (git, commit `1906c4a`), `Convert`, what turns values into Lua's and back
* A value Lua can't have (an object of the game) pushed nothing, so what came after used whatever was there before it: the values of a
  call got mixed up, a list with one inside stopped the script, and some of them closed the game. It pushes `nil`, and still returns false.
* A Lua function given to the game was taken from the top of the stack, which is another value when it isn't the last one. It's copied
  there first.
* A structure with itself inside never ended: it stops after 16 levels. And `{[0] = 1}` has nowhere to go in a list.

**OpenFL** (9.5.3)
* `OpenGLRenderer.__setBlendMode()`: `SUBTRACT` takes only the colors away. OpenFL's took the opacity too, so an opaque picture drawn with
  it left that part of the screen see-through: it was black, and what was there showed up again under anything drawn over it (the long
  notes, the pause menu's dark background).
* `GlowFilter` and `DropShadowFilter`, drawn without the graphics card (a text's own filters): OpenFL gives their `strength` to lime, which
  did nothing with it until 8.4 and now multiplies the glow by it. V-Slice's own lime doesn't use it either, so its glows and its mods'
  were made by how they look without it (the names of Freeplay ask for 210: a solid border with it). The strength isn't given.
