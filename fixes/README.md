# Fixes to libraries

Files of the libraries the engine is built with that needed a fix, kept here instead of changing the library itself (which is
installed for the whole computer and shared with other projects). Each folder is named after the library and the version its file
came from, and `Project.xml` adds it to the build right after the library, so the file here is the one that gets used.

**When a library is updated, its folder here has to go** (and its line in `Project.xml`): the file would otherwise replace the new
version's with the old one. Every change is marked with `VORTEX ENGINE` on the file.

## hxvlc-2.0.1

`hxvlc/openfl/Video.hx`, the video player. The game closed in the middle of videos without any error: always on the same spot,
inside of OpenAL's mixer (`lime.ndll`), which is what plays the video's audio. It was the `.mkv` cutscenes of V-Slice (Ugh, Guns,
Stress) that did it, on most of the times they were played, while the `.mp4` ones were fine.

Three changes, of which the first is the one that stopped it (measured on the Stress cutscene: it closed on 11 of 15 plays without
it, with or without the other two, and on none of the plays with it):

1. **The audio goes to OpenAL in pieces of a single size.** LibVLC hands the audio over in pieces of whatever size the format uses,
   and each was given to OpenAL as it came, on buffers that are used over and over. AAC (`.mp4`) always has the same size, so a
   buffer never changed size. Vorbis (`.mkv`) has a different one each time, so every buffer was made again at another size each
   time it was used, while the mixer was playing the ones next to it. Now the pieces are put together into ones of 2048 samples
   before being handed over (`AL_CHUNK_FRAMES`). What it costs: the audio is up to 1/20 of a second later than it was.

2. **The threads LibVLC calls from tell the garbage collector where their stack starts.** It's done with the address of a variable
   (`int base = 99; hx::SetTopOfStack(&base, true);`), and the library had the number itself as if it were the address
   (`hx::SetTopOfStack((int *)99, true)`) on all 13 of its functions. hxcpp takes that as a stack with nothing on it, so what those
   functions were using wasn't kept alive by them.

3. **The buffers are kept on a list while they play.** Nothing held the ones that were playing, so the collector kept trying to
   delete them (OpenAL refused each time: "Deleting in-use buffer", hundreds of them over a video).

### Android: libVLC from hxvlc 2.3.0

`hxvlc-2.0.1/project/vlc/lib/Android/` has `libvlc-*.so` and `libc++_shared-*.so` taken from hxvlc 2.3.0, which
`art/buildScripts/build_android.ps1` puts in the APK in place of 2.0.1's, after lime copied the library's (lime takes no folder
for an `<ndll>` that isn't a library's). Both versions have libVLC 3.0 (3.0.21 and
3.0.23, a newer release with fixes), so 2.0.1's code and everything mods do with videos stay the same. Only the binaries changed:
2.0.1's were aligned to 4 KB memory pages, and phones with 16 KB pages (some new ones, Android 15 and newer) didn't start the game
("program alignment (4096) cannot be smaller than system page size"). `art/buildScripts/build_android.ps1` checks every 64-bit
library of the APK for it. The game's own library is aligned by the linker (`-z max-page-size=16384`, given to hxcpp's linker
from `source/Main.hx` with `@:buildXml`): the engine keeps NDK r21, which hxcpp 4.3.2 knows (newer NDKs don't have the folders
it looks for, V-Slice uses its own hxcpp for them).

## flxanimate-768740a

`flxanimate/animate/FlxLayer.hx`, a layer of a texture atlas' symbol (the library is installed from git, at commit `768740a`).
When a layer was destroyed, it looked for the images of its filter in Flixel's list of images with `findKeyForBitmap()`, which goes
through every image the game has loaded, and did it even for layers without a filter (almost all of them), where there's nothing to
look for. A character's atlases have hundreds of layers, and a big mod has hundreds of images loaded: taking Boyfriend's atlases off
took 70 ms on a computer, at each change of a mod that changes the stage in the middle of a song.

One change: it only looks when the layer has those images.

`flxanimate/animate/FlxElement.hx` reads Adobe's 16 named matrix fields in row-major order. This avoids sorting field names for every element while loading an atlas. Other field layouts still use the library's numeric ordering.

## flixel-5.6.1

`flixel/input/FlxPointer.hx`, what the mouse and the touches check sprites with (`FlxG.mouse.overlaps(sprite)`). One change: after
the sprite's rectangle is touched, a sprite that asked for a hitbox in its shape (`backend.DynamicHitbox.useDynamicHitbox()`) is
only touched where it's seen. Every other sprite is checked like before.

## openfl-9.3.3

`openfl/display/Shader.hx`, where every shader is compiled. Phones compile shaders by the rules of GLSL ES 1.00, which are stricter
than a computer's (NVIDIA's above all, which most mods were made on), and a shader that didn't compile left what had it invisible:
the characters on V-Slice's Erect stages (their drop shadow uses `fwidth`), and most shaders of some mods.

One change: when a shader doesn't compile, it's tried again written by those rules (`shaders.GLSLCompat`, in the game's own code),
first with the small changes only, then with all of them. What compiles the first time is never changed, and if it doesn't compile
the second time either, the first error is the one given, as before. Measured with Khronos' `glslangValidator` on 141 shaders of mods
and of the game: 28 didn't compile by GLSL ES's rules and 19 of them do with it (and one of the game's own, `pixel.frag`, was fixed by hand). Of the
other 8, two are pieces the game completes before using them, five have errors a strict computer finds too, and one uses arrays
the way only newer GLSL does.
