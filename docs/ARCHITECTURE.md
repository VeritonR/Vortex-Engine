# How Vortex Engine's code is organized

A guide for people who fork the engine or change its source. It says where things are, how a song and a mod are loaded, how to add
the usual things (an option, a Lua function, a chart event...), and the traps that are easy to fall into.

Vortex Engine is a fork of **Psych Engine 1.0.4**. Psych's files and names were kept on purpose: if you know Psych's source, most of
this one is where you expect it, and forks can still take in Psych's and Vortex's changes. What Vortex adds is mostly in new files.

* [The folders](#the-folders)
* [How the game runs](#how-the-game-runs)
* [How a V-Slice mod is run](#how-a-v-slice-mod-is-run)
* [Recipes](#recipes)
* [Traps](#traps)
* [Building and testing](#building-and-testing)
* [Style of the code](#style-of-the-code)

---

## The folders

| Folder | What it has |
|---|---|
| `source/Main.hx` | Starts the game: the window, the FPS counter, the crash handler, the first screen (`TitleState`). |
| `source/states` | The screens. `PlayState.hx` is the song (with the online match, ratings, notes, keystrokes). The menus: `TitleState`, `MainMenuState`, `StoryMenuState`, `FreeplayState` (Psych's) and `FreeplayStateVslice` (V-Slice's), `CharacterSelectState`, `ResultsState`, `MultiplayerMenuState` (connecting) and `OnlineRoomState` (the online room)... |
| `source/states/editors` | The editors: chart (`ChartingState`), stage, character, week, dialogue, Character Select... |
| `source/substates` | Screens over another one: pause, game over, score reset. |
| `source/objects` | What's drawn: `Note`, `StrumNote` (the receptors), `Character`, `HealthIcon`, `Alphabet`, the Freeplay pieces (`objects/freeplay`)... |
| `source/options` | The options menu (`OptionsMenu`, one panel with tabs) and its pages (`*SettingsSubState`). |
| `source/backend` | Everything else the game stands on: files (`Paths`, `Mods`), saved options (`ClientPrefs`), music timing (`Conductor`), controls, the online match (`NetworkManager`: who's connected and the messages; `OnlineConnection`: the socket, written by a thread of its own so the game never waits for the network; `ModTransfer` and `ModInstall`: the files of a mod sent and put in place), phones, and the V-Slice mod support (below). |
| `source/funkin` | V-Slice's classes as V-Slice mods' scripts see them (`funkin.play.PlayState`, `funkin.play.notes.Strumline`, `funkin.audio.FunkinSound`...). Each one is a thin layer over the engine's own objects, with V-Slice's names and behavior. The package paths are V-Slice's, so scripts' `import` lines work as they are. |
| `source/hxc` | The interpreter of V-Slice's `.hxc` scripts: the parser (`HxcParser`), the runtime (`HxcRuntime`, classes of scripts that extend the game's), and what imports can reach (`ScriptTypesMacro`). |
| `source/psychlua` | Psych's Lua (`FunkinLua`) and HScript (`HScript`). Vortex's own Lua functions are in `VortexFunctions` and `Functions3D`; old Psych mods (0.4 to 0.7.3) are helped by `LegacyCompat`; scripts that change the menus are `StateScripts`. |
| `source/render3d` | The 3D renderer: scenes, glTF / OBJ models, lights, sprites in 3D. |
| `source/shaders` | The engine's shaders. |
| `source/flxanimate` | The engine's layer over the flxanimate library (Adobe Animate texture atlases). |
| `source/flixel` | A few flixel files changed for the engine. |
| `fixes` | Files of the libraries with a fix, used in place of the originals. The small fixes are made on the library's own code when the game is built (`source/backend/macro/LibraryHooks.hx`). Each one is explained in [`fixes/README.md`](../fixes/README.md). |
| `assets/base_game/vslice` | The base game's V-Slice content that comes with the engine. **It's generated** by `art/build_vslice_base.hxml`: run it again instead of editing these files. |
| `assets/translations` | The translations (`.lang` files). |
| `docs` | The website, and this kind of guide. `scripts.txt` (at the root) lists what scripts can do that only Vortex has. |
| `art/buildScripts` | Building: the Android APK script, the build without base songs. |

Some names you'll see everywhere:

* `ClientPrefs.data` holds every option, saved between runs. A new option is a new variable there.
* `Paths` finds and loads files, looking in the mods first. `Mods` knows the mods folder and the list of mods turned on (`modsList.txt`).
* `MusicBeatState` / `MusicBeatSubstate` are the base of every screen: they count steps and beats of the music (`stepHit`, `beatHit`).
* `PlayState.instance` is the song being played. In `source/funkin`, `funkin.play.PlayState.instance` is V-Slice's view of it.

## How the game runs

1. `Main` makes the window and opens `TitleState`. The language, options and controls are loaded there.
2. The menus are `MusicBeatState`s. Going from one to another is `MusicBeatState.switchState(new SomeState())`, which plays the fade.
3. A song is opened through `LoadingState`, which loads its files on other threads (`LoadingState.loadAndSwitchState(new PlayState())`).
4. `PlayState.create()` reads the chart (`backend/Song.hx`, Psych's format), makes the stage, the characters and the notes, and starts the scripts of the song.
5. `PlayState.update()` moves the notes, checks the keys (`keyPressed`, `goodNoteHit`, `noteMiss`), the health and the camera, and calls the scripts' `onUpdate`. Chart events go through `triggerEvent()`.
6. At the end, the song goes to the results (`ResultsState`) or back to Freeplay or Story Mode.

Scripts are called at each of these points: Lua and HScript with `callOnScripts('onSomething', [...])`, V-Slice's scripts with events (below).

## How a V-Slice mod is run

A V-Slice mod (it has a `_polymod_meta.json`) sits in the same `mods` folder as Psych mods. The engine reads it in a few steps:

| Step | Where |
|---|---|
| Finding its files, songs, weeks and characters, with Polymod's folders and merges | `backend/PolymodCompat.hx`, `backend/PolymodMerge.hx` |
| Turning its charts, metadata, stages and characters into what Psych's code plays | `backend/VSliceConvert.hx` |
| Running its `.hxc` scripts (song, stage, character, modules, Freeplay...) | `hxc/` |
| Connecting those scripts to the game: which script gets which event, and when | `backend/VSliceScripts.hx` |
| What the scripts call (`PlayState`, `Strumline`, `Stage`, `FunkinSound`...) | `source/funkin` |

**Events.** V-Slice scripts are told what happens with events (`onSongStart`, `onNoteHit`, `onBeatHit`...). `VSliceScripts.dispatch()`
sends one to the song's scripts, `dispatchToModules()` to the modules. The order follows V-Slice's on purpose: many mods count on it.

**V-Slice's content is saved back in V-Slice's format.** What the editors save for a V-Slice mod goes into its own files, never as
Psych files beside them, so the mod keeps working in the official game.

**Fixes for V-Slice mods have to work for any mod.** When a mod breaks, the fix is made by comparing with V-Slice's own source
(the official game's code), not by shaping the engine around that one mod.

## Recipes

### An option

1. A variable in `backend/ClientPrefs.hx` (`public var myOption:Bool = false;`).
2. An `Option` on one of the pages in `source/options` (the Vortex Engine tab is `VortexSettingsSubState.hx`):
   ```haxe
   var option:Option = new Option('My Option', "What it does.", 'myOption', BOOL);
   addOption(option);
   ```
   `STRING` options take a list of choices; `option.onChange` is called when it's changed.
3. Its texts in each language file of `assets/translations`: `setting_my_option`, `description_my_option`, and
   `setting_my_option-value` for each choice of a `STRING` option (lower case, `_` for spaces).

### A Lua function

In `psychlua/VortexFunctions.hx`, inside `implement()`:

```haxe
Lua_helper.add_callback(lua, "myFunction", function(tag:String, ?amount:Float = 1) {
	var sprite:FlxSprite = Std.downcast(LuaUtils.getObjectDirectly(tag), FlxSprite);
	if(sprite == null) return false;
	sprite.alpha = amount;
	return true;
});
```

HScript reaches the game directly, so it usually needs nothing. Add the function to `scripts.txt` and `docs/lua.html`.

### A class or member V-Slice scripts need

Put it in `source/funkin`, at the same package path as in V-Slice's source, with V-Slice's names. Scripts can import anything under
`funkin`, `flixel`, `openfl`, `lime` and `haxe` (see `hxc/ScriptTypesMacro.hx`). Its body uses the engine's own objects: look at how
`funkin/play/PlayState.hx` passes things to `states.PlayState`.

### A chart event

The engine's own events are in `states/PlayState.hx`: their names in `VORTEX_EVENTS`, what each one does in the `switch` under it.
Their description for the chart editor is in the list at the top of `states/editors/ChartingState.hx`. A mod with an event of the
same name keeps its own.

### A screen

Extend `MusicBeatState` (or `MusicBeatSubstate` for one over another screen), and open it with `MusicBeatState.switchState()`. Mods
can also change the existing screens with state scripts (`docs/STATE_SCRIPTS.md`).

## Traps

* **Two `PlayState`s.** `states.PlayState` is the song; `funkin.play.PlayState` is V-Slice's view of it. Inside `source/funkin`, a
  bare `PlayState` is the engine's one (because of `source/import.hx`): write `funkin.play.PlayState` for V-Slice's.
* **Colors from text.** `Std.parseInt` on an 8-digit hex color stops at `0x7FFFFFFF` on C++ and the color comes out half transparent.
  Use `CoolUtil.parseColor`.
* **Hidden objects still update.** A hidden group keeps running every frame: set `active = false` on big ones.
* **The internet.** `haxe.Http` stops the game while it waits: use `lime.net.HTTPRequest`.
* **Phones.** Throwing exceptions and looking for files that don't exist are slow on Android: keep them out of code that runs every
  frame.
* **Extra keys.** Code that calls `ExtraKeys.setKeyCount` has to put the previous count back when it's done.
* **Library versions.** The files in `fixes` only fit the versions the setup scripts install. Updating a library means checking (or
  removing) its fix first. The ones of `LibraryHooks` stop the build when the part they change isn't there anymore.
* `list.txt` is empty, but `Project.xml` needs it.

## Building and testing

How to build is in [`BUILDING.md`](BUILDING.md).

The game can be tested from the command line, without going through the menus. Every option is explained at the top of
`source/backend/DirectPlay.hx`. For example:

```
VortexEngine.exe --song=bopeebo --botplay --shots=5,10 --quit=12
VortexEngine.exe --menu=options --keys=3:40,4:13 --shots=5 --quit=6
VortexEngine.exe --song=bopeebo --botplay --hitches=0.05 --events --quit=20
```

`--savefolder=NAME` uses a save of its own, so tests don't change yours. `--hitches` writes each slow frame with its cause (the slowest
objects and scripts, the garbage collector), `--events` each screen that opens and each sound that starts. After a run, look at
`hxc_errors.txt` (errors of V-Slice scripts), `last_steps.txt` and the `crash` folder next to the game.

## Style of the code

* Comments say **why** something is done, often with the mod or the bug that showed it. Read them before changing the code under
  them: many cover a case that isn't obvious.
* `trace()` calls that start with a tag (`[HXC] ...`) are the engine's log: they tell what went wrong in a mod. Keep them.
* New features go in files of their own where they can, instead of growing `PlayState`.
* Every change is written down in `CHANGELOG.md`, in the section of the version being made.
