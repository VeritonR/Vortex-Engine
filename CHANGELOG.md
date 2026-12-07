# Changelog

## v1.7

- In Play as Opponent, incoming notes and holds follow the visible receptors when a song moves the opponent's lanes offscreen during an update.
- Editor tabs skip redundant updates to hidden dropdown entries while the camera scroll factor stays the same.
- Background PNG loading converts indexed colors once per palette and reuses the pixel buffer for 8-bit RGBA images. Repeated atlas requests reuse loaded frames before looking up the sheet description.
- F3 saves full-resolution PNGs in `captures/` and prepares the PNG and thumbnail in the background. The Gallery also shows captures by their full filename.
- Older Psych scripts can switch back to the stock note and receptor sheet using its original name, including after a custom skin.
- The Framerate option (Graphics) goes up to 320 FPS instead of 240. A new save starts at the screen's refresh rate up to 320.
- A song tested from the chart editor (Playtest) shows a panel on the side with the song's time, the BPM and beats per section, the section, beat and step, the scroll speed and song speed, the notes left, the next event and when it comes, health, the cameras' zoom, the stage and the characters. It's on the camera of the keystrokes and break timer, so the song's camera bumps and effects don't move it. F1 hides it.
- Online has a new room once both players are connected: the screen goes dark, the stage lights turn on and the Character Select stage comes in, with the songs in the middle and a silhouette on each side. Each player has a minute to pick a song, and one of the songs picked is drawn (any song on any difficulty if nobody picked one). The song's mod is sent to whoever doesn't have it, from either player. Each one marks the side they want (drawn if both want the same one), the host picks how it's won, and the match starts as soon as both are ready.
- On pixel stages, the middle column (1, 3, 5, 7 and 9 keys) has its own pixel note and receptor with the engine's skin, instead of the up arrow. The Note Colors editor shows it in pixel mode too.
- Online skins: any character of the game or of the mods turned on (Psych or V-Slice), picked from a grid of icons with a search, in the room or before connecting. It's remembered, and goes back to the default if its mod is gone. When the match starts, its images and `.json` files are sent to the other player (never scripts), so both see it.

### V-Slice mods

- The V-Slice tab now also controls whether other Psych mods can run gameplay scripts on V-Slice songs.
- Note splashes follow the smaller receptors in five- through nine-key charts. The options panel has larger rows and alphabet arrows showing when more settings are above or below.

- The V-Slice settings tab can turn off V-Slice scripts on Psych songs. With scripts enabled, global modules can load their own characters on Psych stages.

- Modules receive the song's destroy event when leaving gameplay. HUD sprites destroyed with the song are released from module fields before the next screen updates, including when an option disables a HUD on the next play.

- HUD scripts now see the mobile control scheme only when using the phone interface. With desktop upscroll, mod timers can sit at the top again.

- Song and week records keep hit counts. Songs retain the highest score and the hit counts of the best rank independently. Scripts can read them back after restarting.
- Enabled mods can receive song events through their modules even on another mod's songs. Module state filters recognize the current screen and its open substate.
- Standalone conductors return whole steps for time queries without a tempo map, while their playback position stays fractional.

- Saving a BPM edit in the chart editor preserves V-Slice time signatures and beat tuplets at their original timestamps.
- V-Slice modules hear the beats and steps of the menu music (`onBeatHit`, `onStepHit`) on the menus too, like on V-Slice. The main menu follows the menu music's beat even after a song.
- Phones vibrate when a V-Slice mod asks for it (`HapticUtil`). **Vibrations** in Mobile Options chooses what for: off, the notes only, or everything.
- More of V-Slice's script API works instead of doing nothing:
  - `FunkinMemory`: `isTextureCached` checks whether an image is loaded, and the purge and clear functions free the images and sounds nothing uses.
  - `Assets.hasLibrary` and `getLibrary` answer for real libraries only. `PolymodHandler.forceReloadAssets` forgets what was read of the mods and reloads the modules.
  - `FunkinSprite.replaceSymbolGraphic` swaps (and restores) the image of a symbol in a texture atlas. `BitmapDataUtil.resize` resizes images.
  - Note styles build splashes, hold covers and receptor animations on sprites made by scripts.
  - `SongRegistry` reads charts (`parseEntryChartData` and the other chart parsers), lists base game and mod songs and tells which songs have a script.
  - `NoteDirection` values have `name`, `nameUpper`, `color` and `colorName`. Ranks have the methods of `ScoringRank` (icon, colors, delays).
  - `Countdown` shows the images and plays the sounds of a step, and moves to the next step. `PlayStatePlaylist.reset`, `PlayState.togglePauseButton` and `Stage.fetchAssetPaths` work.
  - `Paths.xml`, `ui`, `getLibrary`, `getLibraryPath` and `stripLibrary`, the rest of `Preferences`, `FunkinSound.paused` and `Stage.dispatchToCharacters`.
  - Stage props (`Bopper`) have `forceAnimationForDuration`, `resetPosition`, `ignoreExclusionPref` and the event functions scripts call on `super`. Health icons have `isPixel` and `toggleOldIcon`.
  - Notes have `length`, `yOffset`, `desaturate` and `setHue`, which change the note's color palette.
  - The public `AlbumRoll` is the album that Freeplay shows.
  - Chart events and notes are read and written with the short names of V-Slice's chart files.
  - `Strumline` has `getNotesMayHit`, `getNotesOnScreen`, `getHoldNotesHitOrMissed`, `mayGhostTap`, `getNoteSprite`, `getHoldNoteSprite`, `addNoteData`, `pressKey`, `releaseKey`, `isConfirm`, `fadeOutArrow` and `resetScrollSpeed`.
  - `Controls` names keys like V-Slice in dialogues and prompts ("[ENTER]", with the V-Slice key names) and lists the keys and buttons of an action. `InputUtil` checks key combinations and names controller buttons.
  - `SongEventRegistry` lists the events (the built-in ones too, with their titles), gives their schema and goes through a list of events like V-Slice's (`queryEvents`, `handleSkippedEvents`, `resetEvents`).
  - `Highscore.talliesLevel` adds up the songs of the week already played in Story Mode.
  - `FlxVideo` plays a video when it's made and calls `finishCallback` at the end, with pause, resume, restart and finish.
  - Freeplay's song data has `isNew`, `songCharacter`, `songStartingBpm`, `difficultyRating`, `idAndVariation` and `toggleFavorite`.
  - `Save` reads a song's rank, tells if a score is a new best, keeps scores and ranks set by scripts (`setSongScore`, `applySongRank`, `setLevelScore`) and favorites songs (V-Slice's `"song:variation"` ids too).
  - `SongDataUtils` filters, moves, flips, mirrors and subtracts lists of notes and events.
  - `NoteKindManager` lists the note kinds and their parameters. `ScriptEventDispatcher.callEventOnAllTargets` sends an event to a list of objects.
  - `Countdown.countdownStep` says which step the countdown is at. Strumlines have `vwooshNotes` and `vwooshInNotes`. `FunkinSound.setMusic`.
  - `CharacterDataParser` has V-Slice's character defaults and `getCharPixelIconAsset`, and the registries have their data versions.
- V-Slice mods' `import.hxc` files work like on V-Slice: their imports and `using`s (such as `using StringTools`, which gives strings `contains`, `trim`, `startsWith`...) count for every script of their package, wherever the file is in the mod and in whatever order it's read. Without them, string functions failed in every script of mods that rely on them.
- `ModuleHandler.getModule()` finds any module that was made, like on V-Slice where all of them always exist: a module asked for before it was made for the current screen came back null.
- A V-Slice module that checks `FlxG.state is PlayState` no longer sees the song's screen before `PlayState.instance` exists.
- Songs' scripts can read `_metadata` (each variation's metadata) and `_data`. `NoteSprite.DIRECTION_COLORS` and `animate.FlxAnimate` are there for scripts.
- More of V-Slice's script API that mods use:
  - The game over has `refresh()` (layers by `zIndex`), `setCameraTarget()`, `targetCameraZoom` (the camera zooms to it little by little), `members` and `close()`. Characters with death screens of their own use them.
  - `PlayState.instance.moveToGameOver()`, `openPauseSubState()` and `onStrumlineNoteIncoming` (for strumlines a script makes).
  - `VideoCutscene.vid`, `blackScreen` and `onCutsceneFinish()`, for scripts that end a video their own way.
  - `AlbumRegistry` and `FreeplayStyleRegistry` read their entries from the mods' files (and the base game's) when asked for one: they had none.
  - `Constants.GHOST_TAPPING` follows the Ghost Tapping option.
- Scripts can use `FlxG.cameras.insert()` (newer flixel's) to put a camera of their own between others, like above the HUD. A mod that does it when its song starts stopped there, and the rest of its setup never happened.
- Options V-Slice mods add to the pause menu (`PauseSubState.PAUSE_MENU_ENTRIES_STANDARD`) show up on the engine's pause menu where the mod put them, shown or hidden by their filter, and run the mod's callback when picked.
- `Reflect.field`, `getProperty`, `setField`, `setProperty` and `hasField` in scripts see the variables of script objects, and keep fields the engine's objects don't have.
- Script errors name what's missing: `Tried to call a function that does not exist: "contains" of a String`, and `Invalid access to field X (of something that is null)`.
- Notes with the look of a V-Slice note style reach their receptors where V-Slice puts them, for any style. V-Slice places a note in the middle of a 104-pixel lane and its receptor 28.6 pixels before the lane plus the style's offsets, both measured by the first picture of their spritesheet, and each mod's art is drawn for that. The engine centered the note on the receptor instead, so some styles (round or bubble notes) were off by up to 17 pixels. The same placement holds with the touch layout at any Arrow Size, in upscroll and downscroll and on any screen. A style given to a note after the touch layout sized it keeps that size, and long notes with the touch layout start from the middle of the bigger receptors.
- What a V-Slice module keeps in its variables (a shader made by a script, with its functions) keeps working on the next menus. The scripts were loaded again for each menu, and those objects stopped being script objects: calling their functions failed from the second menu on.
- V-Slice songs in x/8 time (6/8, 7/8...) are played with V-Slice's beats, an eighth note each: characters dance, icons bop and the camera zooms on them. Saving a BPM edit writes the file's own BPM back.
- A V-Slice song that changes its BPM in the middle of a section keeps the beat after the change. The change only started on the next section, so characters, icons and camera bops were late for the rest of the song (half a beat when it was halfway). Saving a BPM edit also keeps such a change at its own time.

- Modules retain their fields and subscriptions across menus, songs and retries. Reloading the mod configuration disposes of the old modules.
- Song lookups use the requested variation’s script, with the default song as fallback. The engine reads character and note-style data from older 2.0 and 2.1 song metadata.
- Scripts can read the official story levels in order and query completion of a mod level by difficulty, including weeks with custom title graphics.
- V-Slice conductors read time signatures and tempo changes for scripted beat, step and measure timing.

- Scripts can list difficulties by playable character, check which characters have been seen and receive selection, confirmation and cancellation events in Character Select.
- Fixed installed and enabled mod lists, song completion checks by difficulty and variation, and waveform access for each side of a vocal track.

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
- Images in `.dds` files (DirectX's compressed textures: DXT1, DXT3 and DXT5, and ones with no compression) are read like PNGs too, in place of a PNG a mod doesn't have, like the `.astc` ones: some V-Slice mods made for 0.9 have their images like that.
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
- V-Slice scripts' `switch` reads `case 'bf' | 'boyfriend':` as either of them, like Haxe: it was read as the bits of both put together, so no text ever matched (Change Character events of a mod gave every character to the opponent's place: the player and the girlfriend never changed) and `case 1 | 2:` matched 3.
- On the songs of V-Slice mods, notes come from where their strumline put their receptor, like on V-Slice, not from the receptor itself: scripts move a receptor by itself (to make room for a lane of their own, to swap the sides) and move the notes after it themselves, by how far it went, so they were moved twice (beside their receptors, or off the screen). Moving the whole strumline moves its notes too, like V-Slice's group.
- V-Slice scripts that change Story Mode (one that lets the weeks be played with another character's mixes) work on the engine's Story Mode:
  - It has what those scripts use of V-Slice's: `exitingMenu` (the menu stops taking keys while a script moves through the weeks itself: both moved, two weeks a key, and ENTER started the week twice), `selectedLevel`, `selectLevel()` (which a script can put a function of its own in place of), `currentLevel`, `currentLevelId` (which can be set), `levelBackground`, `levelTitleText`, `currentLevelTitle` and `difficultySprite`, and `levelList` can be given in another order or with weeks left out.
  - The base game's weeks look like V-Slice's levels once a script asks for the level, its characters or its background: the color of the level behind its `LevelProp`s. On the Psych look the week's picture covered the color, and its characters weren't props a script could change. The V-Slice content that comes with the engine has the characters and titles of those levels now.
  - Levels have what V-Slice's reader fills in for what their props leave out (an animation with no offsets), which scripts copy to make props of their own.
  - The songs on a level are named by their default variation, like on V-Slice: a mod's mix of a base game song named it ("Bopeebo (Eighter Mix)").
  - Picking a week no longer closes the game with an error when the screen's transition ends while the song is loading.
- `LoadingState.loadPlayState()` plays the `targetVariation` it's given (it played the chart of the character picked on Character Select), from the mod that has it, and in Story Mode the next songs of the week keep it, like V-Slice's playlist. Its week list holds the songs after the one opened, like V-Slice's.
- Song files V-Slice scripts ask for (`SongRegistry.parseEntryMetadata()`, `parseEntryChartData()`) are looked for once, and charts are read about 9 times quicker (straight into their classes, json2object's reader only for what isn't plainly a chart): a script that checks every song of every week for a mix froze the game for 5 seconds each time.
- A V-Slice mod's level with the id of one of the base game's weeks takes its place in Story Mode, like on V-Slice (where the mod's `data/levels/tutorial.json` is the tutorial from then on): the mod's week shows up where the base game's was, which stays on Freeplay. Both were there with the same id, and the mod's script gave the base game's week its look: the mod's week on the screen, and ENTER started the base game's.
- `FlxG.mouse.deltaWheel` (V-Slice's flixel) works for scripts.
- More of V-Slice's API: `PlayState.get_currentChart()` (which scripts call themselves), `Strumline.enterMiniMode()` (scripts call it on phones), and each of Freeplay's numbers has its own `numToString` (a mod adds a question mark to hide a difficulty with it), with `baseX`/`baseY`.
- Strumlines of V-Slice scripts: `useCustomRenderDistance`/`customRenderDistanceMs` (how long before their time the side's notes come in) and `customPositionData` (the script places the side's notes itself: their height is left to it) do what they do on V-Slice.
- More of V-Slice's API: `PlayState.camTransition`, `vwooshTimer` and `debugUnbindCameraZoom`, `Save.SAVE_DATA_VERSION`, `Song.validScore`, `FunkinSound.onVolumeChanged` and `clone()`, `SongEventRegistry.callEvent()`, `FunkinMemory.getCachedGraphic()`, the health icon's `updatePosition()` and `onStepHit()`, the receptors' `yOffset` and `forceActive`, `ResultState.isChartingMode`, the dialogue box's `speed` and `setAnimationOffsets()`, `LoadingState.transitionToState()`, `StickerRegistry.fetchDefault()` and `parseEntryDataRaw()`, `ZoomCameraSongEvent.DEFAULT_DURATION`, `Stage.maskTexture`, and the strumline's `conductorInUse`.
- More of V-Slice's API: `Song.buildRaw()` (a song made of the metadata and charts a script gives, not of its files), Freeplay's `FreeplayState.instance` and its numbers (`FADE_IN_DURATION`, `SONGS_POS_MULTI`, `DEFAULT_DOTS_GROUP_POS`...), the songs' `previewStartTime`/`previewEndTime` (from the metadata's `previewEnd` too), `AtlasText.appendText()`, `atlas`, `caseAllowed` and `maxHeight`, `MainMenuState.openPrompt()`, and the options menu's `addSaveDataOptionsItem()`.
- The camera of V-Slice songs bops like on V-Slice:
  - From the start of the song: it waited for the first note sung, like Psych's songs, and a note turned it back on after a script stopped it.
  - As often as their "SetCameraBop" events say, half and quarter beats too, and that late (`rate` 0.5, `offset` 0.25): it bopped once a beat, on it, or not at all.
  - By the stage's zoom times 1.015, instead of 0.015 more zoom, which was more on stages seen from far, and also on stages seen from up close (it stopped at a zoom of 1.35, V-Slice looks at the HUD's).
- More of V-Slice's texture atlas API: `FunkinSprite.getFrameLabel()` (a label's frame and length), `Paths.getAnimateAtlas()` (a sprite given its frames becomes that texture atlas), `loadTextureBase()`, and `filters` (OpenFL's blur, glow, shadow... on a sprite of its own, not on texture atlases).
- A character a V-Slice script puts on the stage's map in the place of the player, the opponent or the girlfriend (`currentStage.characters.set('dad', newDad)`, how mods' character changers swap them) is the song's from then on, like on V-Slice: it sings the notes and has the icon, where and how the script left it. The new one only danced while the old one, hidden, sang, and an event that faded out the new Boyfriend faded out the old one.
- Scripts only see on notes what V-Slice's notes have (`event.note.mustPress` is null, like there): a mod's note kinds that make other characters sing the player's notes checked it and never made them sing.
- Notes of a V-Slice note kind with a note style of its own have its long notes too, like on V-Slice: they had the tails of their side's style.
- What V-Slice scripts add to the stage in the middle of a song goes in front of it until the stage is sorted again (`refresh()`), like on V-Slice: a character added at the countdown, given its layer right after, was put behind everything and stayed behind the Girlfriend it's in front of.
- V-Slice modules get their first update without a song before they're told the song is loaded, like on V-Slice, not after: a mod's character changer took it for the song being over and forgot the characters it had loaded for it, then stopped the song with "The character ... is not preloaded!".
- The song events and note kinds of V-Slice scripts aren't told the song was made (`onCreate()`), like on V-Slice, where only the song's script is: a mod's event that sets a character its stage doesn't have there stopped with an error.
- The combo's numbers show up from a combo of 10 on V-Slice songs, and "000" when a combo of 10 or more is broken, like on V-Slice.
- Long notes make the character sing like each kind of song's engine: on Psych's songs the note again on each piece of it, like Psych 1.0.4 (mods count on it to hold a character on an animation that plays once), and on V-Slice's songs once, holding the pose while the note is held, like V-Slice. They sang it again every eighth of a second on both.
- A V-Slice stage given cameras by a script (`currentStage.cameras = [...]`) is drawn on them, with its characters, and so is what's added to it after, like V-Slice's stage, which is a group of sprites: a mod that shows the stage on two cameras of its own, side by side, had them black, with only the notes.
- The camera of V-Slice songs only moves at the start of a section when the section is on someone else than the last one, like V-Slice's `FocusCamera` events, which move it once: songs whose scripts move the camera themselves had it pulled back to the opponent every 4 beats, for a frame.
- What V-Slice scripts put between the strumlines (`insert(members.indexOf(playerStrumline) + 1, ...)`, a mod's splashes) goes over the notes, like on V-Slice, where that's over the player's: it went under them and their long notes. What's put there one after the other keeps its order, like on V-Slice's list: a mod that adds its health bar there piece by piece had its black background over the rest.
- A V-Slice stage's `refresh()` only sorts what's on the stage, like V-Slice's: what a script put on the song's screen itself was sorted with it.
- A note style given to the receptors by a script in the middle of a song (`applyStrumlineFrames()`) leaves them on their first picture, like on V-Slice: one that was lighting up was measured by its "confirm" picture, bigger, and stood off its lane for the rest of the song, with its notes.

### Menu music

- "Menu Music" (Visuals tab, under "Pause Music"): which music the menus play. "Mods" (how it was) lets the mods that are on decide, "Off" makes the menus silent, "Default" is the game's own, and after them comes each mod installed that has one, by the name of its folder, for every menu. What a mod's script plays on the menus gives way to it too. Songs, Freeplay's previews, the pause and the results aren't touched.

### Online: the same files and fair play

- Before a song of a mod, both games compare the mod's files that change how it's played (charts, scripts and data: `.json`, `.lua`, `.hx`, `.hxc`, `.hscript`, `.hxs`, not images, sounds or videos) by their MD5. When the other player's copy isn't the same, they see which files are different and can take the host's: only those files are sent, and theirs are kept in `mods_backup`. Without the same files the match doesn't start. Each file's MD5 is only worked out again when it changes.
- When the song is loaded, both compare its chart (notes and events): a chart that isn't the same sends both back to the lobby. The scripts running on each side are compared too, and both see the ones only one of them has.
- During the match, what a script could change to help its player is put back, and both players are told: Botplay, Practice Mode, a song speed only one of them has, and misses taken away. "Health Drain" and "Miss Speed Up" (Gameplay Changers) are off online too, like the other changers that change the song.

### "Play Video" event

- A chart event that plays a video at its place in the song, instead of looking for the right step to call `startVideo` from a script. Value 1 is the video's name (in `videos`), value 2 can have `pause` (the song waits for the video to end, like a cutscene), `skip` (holding ENTER skips it) and `hud` (behind the notes instead of over everything). With both values blank, it stops the videos playing over the song even if they haven't ended: a video can start at one step and be cut at another. The first videos are loaded with the song, so they start at once, and they stop with the pause menu. Online, `pause` isn't used: the video plays over the song.

### Hitboxes in the shape of sprites

- Sprites can be touched only where they're seen, not on the clear corners of their rectangle: buttons that aren't rectangles (two halves of a picture cut on the diagonal) don't take each other's clicks. Only for the sprites that ask for it, with `useDynamicHitbox(tag, true)` in Lua or `DynamicHitbox.useDynamicHitbox(sprite, true)` in HScript, V-Slice scripts and the source. Then `FlxG.mouse.overlaps(sprite)`, the touches on phones and the new Lua function `mouseOverlaps(tag)` only count where it's seen. It follows the sprite's animation, scale, angle and flip, and reads images kept only on the graphics card from their files. Texture atlases keep their rectangle.

### Extra keys

- Note Colors now edits the middle note and all four secondary arrows, with separate palettes for regular and pixel notes.

- Songs with extra keys have a middle note of their own (a diamond) with the game's note skin, instead of a second up arrow: its receptor, its note, its long note and its press and confirm animations. With other skins it's still their up arrow.

### Fixes

- When the game ran below its FPS limit (a limit of 165 on a computer that only reaches 100, or a frame limiter outside the game), everything went in slow motion and the song was a bit behind the music, so notes hit on time were judged late ("Shit"). Each frame now moves the game by the time it really took, like on V-Slice. It came from Psych: flixel turned its fixed step back on when it started the game.
- A sound of the countdown no longer plays again when the song starts ("intro2" or "introGo" twice), on songs that don't have voices for a side: flixel counts a sound that never loaded any audio as free, and gave the song's empty voices to the countdown's sounds, which "the voices" then played when the song started. Empty voices are kept for the song now.
- The countdown of V-Slice songs is their note style's, like on V-Slice: its pictures (their size and place) and its sounds. A mod whose style has a countdown of its own (no pictures and ticks for sounds, with a traffic light of its own) had the engine's "Ready? Set! Go!" and sounds over it, like a second countdown.
- V-Slice modules are told when a song is started over (`onSongRetry()`), like on V-Slice, and that the state changes when another song comes next (a retry, Story Mode's next song): they kept what they had of the last try. Sonic.exe's ring mechanic was gone after a retry (no ring lane, no counter) and stopped with errors, and a mod's misses and rings went on from the last try.
- Starting a V-Slice song over after a game over no longer shows an error of a mod's module (Sonic.exe's "updateGameOver"): the song is made again on a retry, and what a module kept of the last one (the Boyfriend that died) is gone when it gets its first update. Those errors are left quiet on a retry, like the retry itself.
- "Random Scroll Invert" takes the HUD to the other side with the receptors, like "Downscroll": the health bar, its icons and the score where the receptors aren't, the time bar where they are, and the keystrokes and the other player's score (online) in the other corner. They stayed where they were, under the receptors that came down over them.
- V-Slice's options menu (the mods' settings) has its "LAG ADJUSTMENT" item, which opens the engine's offsets screen: mods put their own items before it by its name, and without it they went after "EXIT".
- Leaving fullscreen (or making the window smaller) while a camera has a shader no longer draws that camera bigger and moved over, part of the stage seen twice: of the three pictures a filter is drawn with, only the first was made again at the new size. And a camera a script made bigger (`camGame.height += 10`) keeps that size when the window changes.
- The options open from the main menu like its other items again: the item flickers, the screen fades to black and the options come in from it. They opened at once, with the key or the click that picked them still held, which could change a setting by accident.
- V-Slice's Freeplay comes in over the main menu and goes out showing it again, like on V-Slice, instead of over black: the main menu stays as it was behind it (a picture of it taken when Freeplay was picked, so they're still two screens, without the fade between them). From the songs too, once Freeplay was opened from the main menu.
- Chart editor: dragging a note on the song's last section closed the game ("Null Object Reference"), and a note dragged there stopped following the mouse. Moving notes and zooming looked for the section a note is on one too far.
- The Character Editor's list has the V-Slice characters too (of the mod it was opened with: the song's, or the one picked on the editors' menu, and of the base game), which are in "data/characters": it only had the ones in Psych's "characters" folders, and picking one of those played the cancel sound.
- Psych mods whose Lua scripts call `runHaxeCode` on every frame with code that runs into an error of the game no longer close the game by themselves a few seconds into the song, with no error:
  - An error of a Lua function is given to Lua out of the `catch` that got it: from inside of it, every one left the game's exception half handled, and enough of them crashed it.
  - `runHaxeCode` catches every error of its code, like Psych 0.7 did, not only the ones of the code itself, and it keeps its interpreter: it was made again (and the Lua functions given again) on every call after an error.
  - Each different error of that code is shown once: the same one on every frame covered the screen.
  - `getLuaObject('name', true)`, Psych 0.7's, works.
- The darken blend mode is done by the cameras, like on V-Slice, on texture atlases and sprites: the graphics card's takes transparent pixels as black, and what was around a darkened shape came out as a black box (behind the Dad's fingers when Boyfriend's Freeplay DJ waits too long). So is lighten on phones, which their graphics cards don't have.
- Each mod has its own scores and ranks: two mods with a song of the same name (two ports of the same mod) each showed the rank got on the other. The scores from before are kept by the mod that has that song, the first time it's played; a song that more than one mod has starts with none, since it can't be known which one they were got on.
- Old Psych mods (0.7.3 and older) whose Lua scripts return `Function_Stop` on `goodNoteHitPre`/`opponentNoteHitPre` play normally again: on those versions it only kept HScript from being told about the hit, and since Psych 1.0 it calls the hit off, so every note was missed. Songs with charts from before Psych 1.0 keep the old meaning; the others, and V-Slice scripts (whose cancelled hits were being hit anyway), call the hit off.
- Old Psych mods that give a sprite and a variable the same tag work like on Psych 0.7.3, which kept `modchartSprites` and `modchartTexts` apart from the variables of `setVar()`: the sprite a video was drawn on (with the video as the variable) didn't get its scale, so the video was small on the screen, and taking it away when the video ended gave "null function destroy". The videos of those versions (hxCodec's `FlxVideo`) can also be paused and resumed after they were disposed, which scripts do on every pause ("invalid access to field pause").
- `runHaxeCode` gives Lua only what it can read: code that ended on a list of objects (`obj.cameras = [camera]`) made Lua stop the function that called it, with "attempt to index a string value".
- The receptors' `ID` is their direction (0 to 3) again, like on Psych: it was set before flixel gave each object one of its own, which took its place, and scripts that put the receptors in place by it ("x + ID * 130") sent them off the screen.
- The Discord button of the game's status on Discord opens the server's new permanent invite: the old one had expired.
- Phones: a song could close with "Null Object Reference" (`TouchControls.holdLayout()`) when it was drawn once more while the screens changed, with its receptors already taken apart.
- "Enable All" on the mods menu enabled every mod and "Disable All", shown in its place, took the same click and disabled them again: it did nothing, or disabled the mods that were on.

### Performance

- Song loading skips the duplicate-note scan for lanes with no note near the requested time. Notes at matching times still use the same rules for holds, note types and singers.
- On phones, up to two images can be decoded or waiting for upload at once. The loader reserves 32 MiB for staged image data and processes a larger sheet on its own.
- The touch hitbox and arrow buttons reuse their layout until the window, controls or button positions change.
- Custom camera blends skip blend calculations for fully transparent source pixels and release their temporary GPU textures when leaving a state.

- V-Slice's Freeplay opens faster and stutters less going through the songs:
  - Adobe texture atlases load their standard transform fields in a fixed order. On a Windows PC the base Freeplay screen took 451 ms to build, down from 601 ms, with the letter selector dropping from 220 ms to 70 ms (medians of three runs).
  - V-Slice mods' loading ahead of time (`FunkinMemory.cacheTexture(Paths.image(...))`) is skipped away from the songs, the image isn't even loaded for it. V-Slice's modules do it once, when the game opens; here they're made again for every menu, so a mod's module loaded its Girlfriend's four 8192 x 4096 sheets (512 MB) every time Freeplay was opened, for nothing: it took 4.4 seconds to open on a computer, now 1.9 (and 55 MB of images instead of 571). The songs still load ahead what their modules ask for.
  - The capsules that come into the list out of sight are made one on each frame, and one that showed a song before shows it again without making its name and icon again: going through the songs fast (the mouse wheel) made a few at once.
  - The search for each song's pixel icon is done once per character, not every time a capsule shows the song (a few file checks each, slow on phones).
  - Going through the songs fast no longer freezes the game for 100 to 300 ms every few seconds. Finding a song's files and the translation of a text made two regular expressions each time, and on C++ each one is a native object the garbage collector finishes off one by one: a few seconds of scrolling made 11 to 15 thousand of them. Now the most it stops is around 50 ms, like when standing still.
  - An album's picture that isn't loaded yet is read and decoded on another thread, once its song stays picked for a moment, and shows up with its title when it's ready (a JPEG named `.png` is still decoded by the game itself, which stops for around 125 ms when its song is stopped on). Mods with a big album for each song (one has 41, of 1000 x 1000 pixels) stopped the game for 150 to 340 ms on every song passed by.
- The PNGs decoded on other threads (the loading screen, the albums) no longer hold the game's thread up while they're decoded: the garbage collector waits for every thread, and the decoding didn't let it in until the whole image was done.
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

💬 **Join the Vortex Engine Discord server:** https://discord.gg/V6Qc84zYku
