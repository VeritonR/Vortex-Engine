# Changelog

## v1.7

### V-Slice mods

- Mods that put a main menu of their own over the game's work: the main menu has V-Slice's `uiStateMachine`, and stops taking keys while the mod's menu is on. It was a black screen.
- A mod's files (pictures, sounds, shaders, data) are found from its scripts' timers, tweens and videos while another mod is the current one, like on V-Slice, which puts every mod's files together. A mod's title screen was all black with the HaxeFlixel logo in the middle, and its transition to a song failed.
- The modules of the menus are one object for the whole game, like on V-Slice: what a module hooked to the game (a signal like `FlxG.signals.preUpdate`, a timer) goes on with the module as it is now, and it can unhook it. A mod's title screen kept taking ENTER after it was left, and the menus could only be used with the mouse.
- `new PlayState(params)` opens the song the params ask for, for mods that make their own loading screen. The game closed when it was done.
- Characters a script puts on the stage take `onUpdate()`, which V-Slice scripts call on them every frame. And `funkin.util.assets.Paths`, where newer V-Slice keeps `Paths`, is the same `Paths`.
- A pause menu of a mod's own pauses the song: V-Slice's `shouldSubstatePause` is there, and the music, the notes and the timers stop until it's closed. The song went on under it, notes and all, to a game over.
- A health bar a mod sizes to fit a frame of its own (`healthBar.setGraphicSize()`) takes that size, with its colors over the bar's background like on V-Slice. It was a white block past the frame, with the colors covered.
- The health icons are over what mods put between them and the bar, like on V-Slice, where they're at layer 850 (a mod's frame covered them).
- Characters have V-Slice's `isHoldingNote()` and `buildAnimations()` (for a character whose spritesheet a script swaps).
- Songs whose sides sing with more than one vocal track (`"playerVocals": ["bf", "gf"]`) play all of them, like V-Slice: only the first one was played.
- A script that gives a strumline another note style for a moment (for the splash of a note) doesn't make every arrow and note flash: like on V-Slice, it only changes what's made from then on, and the arrows on the screen take a style that stays.
- Scripts that hit notes themselves (a mod's own Bot Play) count the score, health and accuracy: V-Slice's `applyScore()`, `noteVibrations` and the girlfriend's `playComboAnimation()` are there.
- Health icons a script puts somewhere of its own every frame (at the ends of the bar) stay there: like on V-Slice, the icons follow the bar first and the scripts' `onUpdate()` comes after. They were pulled back to the middle of the bar.
- Strumlines have V-Slice's `noteData` and `nextNoteIndex` (every note of a side, in order): scripts that look ahead for notes of a kind work, like enemies that come a few seconds before their notes (they never came, and their special notes with them). Notes a script takes out of the list don't come.
- The chart's camera events that only say who to look at reach the scripts, which can call them off, like on V-Slice: a song that moves its camera itself never heard of them, and pulled the camera back to the opponent every time it went to the player.
- Opponent notes a script gives to the one playing (songs with 8 lanes) stay until they're past V-Slice's hit window, so missing one counts as a miss, and Health Drain doesn't take health for them anymore (it did as soon as their time came, hit or not).
- `Highscore.tallies` is the song's own count, like on V-Slice: what a script adds to it (the hits, combo and misses of notes it hits itself) is in the score and the results. It was read-only, and a song whose script plays the notes came out with nothing hit.
- `NoteKindManager.noteKinds`, V-Slice's list of the note kinds: scripts can read it and put kinds of their own on it (a kind with its own singing animations, made when the song starts).
- V-Slice's menu pieces that mods load by name come with the game (the checkbox of its options, the back and pause buttons): a mod's options menu showed every checkbox ticked, whatever it was set to.
- Scripts that change the stage in the middle of a song can change to any of the base game's stages (the week 2 mansion, the week 7 battlefield...): the stage was left empty, and every stage and character change after that failed. Songs that start on one of those stages still play on the engine's own version.
- Mods made for phones work on computers and phones: their images are `.astc` files (the format V-Slice turns its images into for phones), and the engine reads them like PNGs. Their stages and characters were black or invisible.
- A stage a script puts in place of another starts with no characters, and the old stage takes its characters and what scripts put on it with it, like on V-Slice: mods' stage changers destroyed the characters they had kept to bring back later, which came back invisible or stopped the next character change with an error.
- Images a mod asks for in one of the base game's libraries (`Paths.image('bg', 'week7')`) are found in the base game's V-Slice art, like the ones asked for without one.
- Notes a script hits itself (`strumline.hitNote()`, after calling off the hit to score it its own way) keep their long note, held like on V-Slice: the trail went away the moment the note was hit.
- The death animations of a mod's own game over play (`GameOverSubState.animationSuffix`, like "firstDeath-combust"): only its sound changed, the character died the usual way.
- `FlxG.cameras.insert()` (from newer flixel), strumlines' `showNotesplash` and `constructNoteHoldCover()`, and the `offset` of long notes are there for scripts: a mod's mechanic stopped with an error at the start of the song, and another stopped every frame.
- Scripts that score the player's hits themselves work like on V-Slice: notes have `scoreable`, a character told about a hit by a script (`getPlayer().onNoteHit(event)`, characters with no script of their own too) sings it, and `applyScore()` doesn't count the hit a second time (scripts count it). A song whose script does its own scoring gave no score, no health and no singing for any note.
- V-Slice mods' settings are on V-Slice's own options menu, opened from the "Mods" tab of the options ("Open Mod Configs"): its list of pages, its preferences page and its controls page (with the engine's keys), with the mods' modules running on it like on V-Slice. Mods' pages of their own, lines of their own on the list, keys of their own on the controls page and settings that do something while the menu is open (a key to press for a mod's mechanic) work as they do there. Before, the engine wrote down what mods asked for once and showed it as its own settings, and anything more than a plain setting was missing. Psych mods keep theirs on the mods menu.
- Picking a song on V-Slice's Freeplay with a mod's card that plays an animation of its own when a song is picked crashed the game when the song was of another mod than the last one: the memory was freed of that animation's image while it was still on the screen.
- V-Slice character scripts that set `animOffsets` (V-Slice's two numbers) took away the character's offsets of every animation, and the game crashed when the song started.
- V-Slice's `clearPreviews()` on Freeplay, and its song preview is the last timer made when a song is selected, like on V-Slice: scripts that play music of their own on a capsule took the preview's loading timer away instead.
- The sounds have V-Slice's `waveformData` (the shape of their audio), which the waveforms of mods draw: boomboxes on Character Select and on the songs were empty.
- Character Select tells the scripts its intro is over (`subStateClosed`), has `playerChill`, and its Girlfriend has `x`, `y` and `currentGFPath` and is the one on the screen (scripts put things behind her with `members.indexOf(gfChill)`).
- `FlxTween.globalManager.containsTweensOf()` of newer versions of flixel, for scripts.
- On V-Slice's Freeplay the songs of the base game are in the order of its weeks, like on V-Slice, with every difficulty and player: the Erect remixes were in alphabetical order, Pico's mixes came after his Weekend 1 songs, and mods that only add a variation to the base game's songs (a mix for another player) had them in alphabetical order too.
- The stickers of V-Slice's transition take their size a few frames after showing up, like on V-Slice: the small pop each one does.
- The selected icon on Character Select has V-Slice's white outline and black shadow.
- A V-Slice stage's `members` only have sprites, like V-Slice's stage (a group of sprites): they had everything of the song on the game's camera, the point the camera follows and the ratings (with them on the game) too, and scripts that darken everything on the stage stopped with an error on those. Sprites that were destroyed aren't there either (a module's sprite added again after the song was restarted).
- V-Slice characters end their special animations like on V-Slice:
  - Psych's "-loop" rule (an animation goes on with its "-loop" one) is only for Psych characters: a mod's Girlfriend dodging a bullet went on with her "dodge-loop" forever and never danced again.
  - When an animation that nothing else could interrupt is over, they go on with its "-hold" one and dance on the next beat. They danced right away, which cut the "-hold" one.
  - A "-end" animation (not of the idle) and the Girlfriend's "combo" and "drop" ones go back to dancing as soon as they're over.
- An error a V-Slice script runs into inside of the game's code ("Null Object Reference") says where in the game it happened on `hxc_errors.txt`: it only had the line of the script.
- V-Slice scripts can import the classes every script has without importing them by their name alone (`import Assets;`), like on V-Slice: it was reported as an import that isn't supported.
- The props of V-Slice stages and the sprites of V-Slice scripts with blend modes the game can't draw by itself (overlay, hard light, difference, invert) are done by the cameras, like V-Slice's, and so are the ones of V-Slice's own version of OpenFL (hue, color, saturation, luminosity, soft light, color dodge, color burn, exclusion). They were drawn as plain pictures: a stage with a red "hue" layer over the characters was all washed in red.
- Texts of V-Slice's menus that aren't bold stand beside the bold ones, like on V-Slice: the values of the number and list settings of its options menu were under their names.
- Notes scripts make (`new NoteSprite(...)`) take the time of the `noteData` they're given and can be added to the song, and `GRhythmUtil` reads the time of the conductor it's given: a mod's notes of its own key never showed up.

### Extra keys

- Songs with extra keys have a middle note of their own (a diamond) with the game's note skin, instead of a second up arrow: its receptor, its note, its long note and its press and confirm animations. With other skins it's still their up arrow.

### Fixes

- The Character Editor's list has the V-Slice characters too (of the mod it was opened with: the song's, or the one picked on the editors' menu, and of the base game), which are in "data/characters": it only had the ones in Psych's "characters" folders, and picking one of those played the cancel sound.
- Psych mods whose Lua scripts call `runHaxeCode` on every frame with code that runs into an error of the game no longer close the game by themselves a few seconds into the song, with no error:
  - An error of a Lua function is given to Lua out of the `catch` that got it: from inside of it, every one left the game's exception half handled, and enough of them crashed it.
  - `runHaxeCode` catches every error of its code, like Psych 0.7 did, not only the ones of the code itself, and it keeps its interpreter: it was made again (and the Lua functions given again) on every call after an error.
  - Each different error of that code is shown once: the same one on every frame covered the screen.
  - `getLuaObject('name', true)`, Psych 0.7's, works.
- The darken blend mode is done by the cameras, like on V-Slice, on texture atlases and sprites: the graphics card's takes transparent pixels as black, and what was around a darkened shape came out as a black box (behind the Dad's fingers when Boyfriend's Freeplay DJ waits too long). So is lighten on phones, which their graphics cards don't have.
- "Enable All" on the mods menu enabled every mod and "Disable All", shown in its place, took the same click and disabled them again: it did nothing, or disabled the mods that were on.

### Performance

- V-Slice's Freeplay opens faster and stutters less going through the songs:
  - V-Slice mods' loading ahead of time (`FunkinMemory.cacheTexture(Paths.image(...))`) is skipped away from the songs, the image isn't even loaded for it. V-Slice's modules do it once, when the game opens; here they're made again for every menu, so a mod's module loaded its Girlfriend's four 8192 x 4096 sheets (512 MB) every time Freeplay was opened, for nothing: it took 4.4 seconds to open on a computer, now 1.9 (and 55 MB of images instead of 571). The songs still load ahead what their modules ask for.
  - The capsules that come into the list out of sight are made one on each frame, and one that showed a song before shows it again without making its name and icon again: going through the songs fast (the mouse wheel) made a few at once.
  - The search for each song's pixel icon is done once per character, not every time a capsule shows the song (a few file checks each, slow on phones).
- On phones whose graphics card reads ASTC (almost every one since 2017), the `.astc` images of mods made for phones go to it as they are, like on V-Slice for phones, when they look the same that way (opaque ones, like most backgrounds): they take 4 to 36 times less of its memory (a background of 8196 x 8196 pixels takes 7 MB instead of 256). The rest, and every image on computers, is decoded like a PNG.
- Texture atlases with masked layers (a character coming out from behind something, the static of locked characters on Character Select) are cut by their mask on the graphics card, like V-Slice does. Each one was read back from the graphics card and cut pixel by pixel on every frame it moved, with a new picture made for the mask each time: songs with a few of them stuttered on phones (a song of the base game has 13). The masks look the same.
- V-Slice mods that change the stage and the characters in the middle of a song freeze much less at each change: on an Android emulator from 16-19 seconds to 1-2, on a computer from around 250 ms to 50-80. It's the same for every V-Slice mod with a stage or character changer.
  - Finding the script of a stage made every stage script of every mod, each time, with everything their variables start with (sprites, shaders...). V-Slice does it once when the game opens. Now a script that says which stage it's for in its code (`super('mainStage')`, almost all of them) is only made when it's that one. The same goes for the scripts of characters, dialogues and sticker packs.
  - A character a script makes and puts on the player's side is only turned around, like on V-Slice. It was made all over again, so Boyfriend was loaded twice on each change.
  - The files of a texture atlas are read once per song. Characters made again (Boyfriend and Girlfriend at every stage change) read and parsed all of their atlases again, six for Boyfriend.
  - Taking a texture atlas off the screen no longer goes through every image the game has loaded, for each of its layers (a fix to the flxanimate library).

---

## v1.6.1

A hotfix for phones, with a few improvements to the touch controls.

### Android

- The game installs and runs on phones with 16 KB memory pages (some new ones, Android 15 and newer), where it said "App not installed as package appears to be invalid": its 64-bit libraries are aligned for them now (the game's own and libVLC's, which is a newer release of the same libVLC 3.0, so videos and what mods do with them stay the same). The APK is also about 150 MB smaller: the libraries go compressed in it.
- 32-bit phones (armeabi-v7a) didn't open the game, with "dlopen failed: cannot locate symbol __atomic_compare_exchange_4": the game's library needed functions that weren't in the APK (from the NDK's libatomic), which now go inside it.
- Phones: songs with Nene's A-Bot speaker (V-Slice mods and the base game) went at about half the frame rate: its sound bars did a 16 times bigger calculation on every frame than on a computer (an old Psych Engine setting meant for computers only), while the screen was drawn. They do the same as on a computer now, like V-Slice on phones.

### Touch controls

- The touch layout keeps the arrows where it puts them and at its size, like V-Slice on phones: a song's note style made them huge and on top of each other, and mods could move them away. Their transparency is still the mods'.
- Computer Interface (Mobile Options): the phone shows songs like a computer does, with the arrows where the song puts them.
- On phones, V-Slice mods' scripts see a phone, like on V-Slice there (`#if mobile`, `FlxG.onMobile`, `ControlsHandler.usingExternalInputDevice`): their own things for phones show up (unless Computer Interface is on). `PlayState.instance.pauseButton` is the touch controls' pause button, which mods touch to skip their cutscenes.
- Each touch is judged at the moment the finger touched the screen, which the phone writes down, instead of when the game's next frame saw it: a tap in the middle of a frame counted up to a whole frame late (16 ms at 60 FPS, 33 ms at 30). The same as the keyboard's Click Between Frames on a computer.
- The notes of songs with a V-Slice note style (V-Slice mods, the base game's songs) were drawn a bit to the right of the arrows in the touch layout, which showed most on their long notes: they're in the middle of them now.
- Hitbox: each lane has a frame in its arrow's color, so where the lanes are can be seen, and lights up when touched.
- Buttons: their place and size can be changed: press ENTER (or touch) on Touch Controls with Buttons picked, and drag each side's buttons where you want them.

### Fixes

- The hold covers of a strumline a script put on a camera of its own are drawn there with its notes (on V-Slice they're part of it): an opponent's covers showed up on the HUD, away from its notes.
- State scripts (the "states" folder): a mod's custom menu went back to the normal one after coming back from another screen (Credits, Achievements...), which had left another mod as the current one. Menus use the scripts of the mod at the top of the mods list, as documented.

### Translations

- Brazilian Portuguese for all new text.

---

💬 **Join the Vortex Engine Discord server:** https://discord.gg/QKjMSpeHW
