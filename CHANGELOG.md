# Changelog

## v1.6

### Highlights

- 3D scenes drawn by the graphics card: glTF / GLB models with their skeletal animations, lights and shadows, a sky, fog, and the song's characters (texture atlases too) standing in 3D.
- Mods made for older V-Slice (note styles before 0.5.1, hxCodec videos) and older Psych Engine (hxCodec and MP4Handler videos) work like they did.
- Charts with "mania" from Shaggy's mod and Kade forks play with the right number of arrows.
- Mobile Options: arrow size and upscroll for the touch controls.
- Show Locked Songs, MS Offset Display, and Windows screenshots of the game in fullscreen.
- Many V-Slice mod fixes (QT Rewired, Twinsomnia, FNF Spooky Mix...) and Story Mode fixes.

### V-Slice mods

- `_merge` files with groups of changes (a list of lists, each done on its own) and `test`s with `"inverse": true` or without a `value` work like on V-Slice. A group of changes is now done whole or not at all (FNF Spooky Mix's songs for Pico got no alternate instrumentals).
- A script that cancels the countdown and sets `isInCountdown = true` gets V-Slice's behavior: the song's time goes on from where it is and the song starts when it gets there. It started on the next frame, which cut the countdowns mods make themselves (Twinsomnia, Fruit Ninja's intro). `Conductor.instance.update(time)` moves the song's time before it starts, as on V-Slice (it did nothing), and `startSong()` during a countdown starts the song.
- V-Slice characters do their "-hold" animations after the one before ends (the idle and singing of Daddy Dearest, Monster, the Parents and Darnell keep moving instead of stopping on their last frame), and their "-end" animations when they're done singing.
- The song's `Conductor` gives the right times for steps and beats in songs that change tempo, and has V-Slice's `combinedOffset`, `globalOffset`, `currentTimeChange`, `getTimeChange()`, `getTypeLengthAtMs()` and the rest.
- An image a mod's `_merge` file gives to something of another mod or of the base game (SKYREBORN's animation for Boyfriend, on an atlas of its own) is found on every song, like on V-Slice, where every mod's files are there at once.
- Dialogue scripts (`extends Conversation`) run, like dialogue box scripts already did: their own versions of `showCurrentSpeaker()`, `setupMusic()` and the rest are used, and they get the song's events (FNF Spooky Mix's Senpai stops the dialogue's music when he's shocked; the base game's Senpai dialogue for Pico too).
- Character scripts get the song's events in V-Slice's order: the opponent's, the player's, Girlfriend's, then the rest (it was the player's first), which matters when one of them cancels an event.
- Camera and scroll speed events with an ease whose name already has its direction ("expoOut", used in thousands of events, the base game's Erect songs included) use it: "In" was added to it, which made them linear. An ease that doesn't exist makes the event do nothing, and a Scroll Speed event without a duration takes 4 steps, like on V-Slice.
- The camera's zoom on the beat ("SetCameraBop", `cameraZoomRate` and `cameraZoomRateOffset`) works for any number of beats and with its offset, like on V-Slice (only every 1, 2 or 4 beats worked, always on the first), and the event's values it leaves out go back to the usual ones.
- The game over's `parentPlayState` is V-Slice's PlayState (it was Psych's): scripts that start the song over from the game over themselves, like V-Slice does (`needsReset`, putting Boyfriend back on the stage), work. QT Rewired's Obliterated (Nightmare) froze after retrying from its first dodge, with Boyfriend gone.
- A texture atlas sprite of a script playing one of its frame labels is placed by its whole timeline's box, like on V-Slice, not by the frames of that label: QT Rewired's KB had his eyes far up and to the left of his face.
- Camera moves and zooms of events and scripts (`tweenCameraToPosition()`, `tweenCameraZoom()`) follow the Playback Rate, like on V-Slice: at other speeds they were out of time with the song.
- The "SetHealthIcon" event sets the icon's whole look like V-Slice's: its offsets are used, and what it leaves out (scale, pixel, flipped) goes back to the usual instead of staying as the last event left it.
- A texture atlas sprite's animation has flixel's `frameRate` and `frameDuration`, and setting its `paused` pauses it: scripts that pick the frame from the song's time (QT Rewired's lip syncs in Go Go Go) always got the first one, and the mouths didn't move.
- A script that changes a character's `globalOffsets` moves it like on V-Slice (Vs Impostor's pets were far below the screen), and `getCharacter()` finds the characters scripts put on the stage themselves.
- V-Slice characters dance as often as their file's `danceEvery` says, every beat when it says nothing (the ones with only an idle always danced every 2 beats), and an animation that isn't a dance gets to finish first, like on V-Slice. Psych Engine characters dance like they always did.
- Only the characters on the stage's `characters` list sing the notes and dance, like on V-Slice: one a script adds and then gives the place back to the song's keeps the pose it's given (Hazier River's blue trails on Headache copied every note Boyfriend sang).
- A pixel character without a `healthIcon` of its own has a pixel icon, like on V-Slice (Spirit's was blurry on Thorns Erect).
- Characters a script puts straight on the stage's `characters` list dance to the beat too, and what's added to the stage goes in front of what's on the same layer when it's sorted, like on V-Slice (Vs Impostor's pets stood still behind the player).
- Texture atlas animations (of characters and of scripts' sprites) have more of flixel's animation: `frameRate`, `frameDuration`, `delay`, `frames`, `curIndex`, `looped`, `getByName()`, `remove()`, `restart()`... A missing one read as nothing, without an error, and scripts quietly did the wrong thing.
- Note styles of V-Slice before 0.5.1 ("version": "1.0.0") are sized like they were then: notes and receptors 104 pixels wide whatever the size of their picture, and long notes 0.7 of theirs. Twinsomnia's notes were huge and its receptors out of place.
- Scripts of V-Slice before 0.5 that play videos with hxCodec (`hxcodec.flixel.FlxVideoSprite`, `play(path, loop)`, `bitmap.onTextureSetup`) work: they get hxvlc's, the video player V-Slice has now. And mods of then that add note kinds to `ChartEditorDropdowns.NOTE_KINDS` no longer report an error.
- Story Mode has V-Slice's `levelList`, `updateData()`, `buildLevelTitles()` and `changeLevel()`: QT Rewired's module that puts its collab week after its own reported an error and did nothing.
- Static properties of script classes (`public static var save(get, never):FlxSave;`) go through their getter and setter, like on V-Slice: Spooky Mix's options never got their defaults, and Stress's enemies running from both sides never came, the monster attacked the air.
- `PlayState.instance.currentInstrumental` is the song's own instrumental when it's played from Freeplay (it was always empty), like on V-Slice: songs that switch to another chart when it isn't theirs (Spooky Mix) went to that one and failed.
- Health icons have V-Slice's `size`, `snapToTargetSize()`, `bopEvery` (how many steps between bops, 0 for none: a script that bounces the icons its own way turns the song's off, which also stops bringing them back to their size), `WINNING_THRESHOLD`, `LOSING_THRESHOLD` and `HEALTH_ICON_SIZE`. Note styles have `_data` (their file). My Fully Customizable HUD failed on these.
- Each rating and combo number leaves when its own fade is done, like on V-Slice (the rating left with the "combo" text's, which isn't shown): scripts that take over the ones they find to animate them their own way (My Fully Customizable HUD) kept one the game had destroyed under them.
- A character a script puts back on the stage (`addCharacter()`) is measured on its idle, like when it was first placed: one taken off in the middle of another pose, a bigger picture of another of its sheets, came back floating almost 300 pixels too high (YOURSELF's opponent after turning small and back).
- Story Mode: a week's character or background whose file isn't there isn't shown. The last week's stayed in its place, from another mod too (Extra Events' week showed Spooky Mix's characters), and a Psych week's missing character was Boyfriend in black.
- The main menu takes the options V-Slice mods add (`menuItems.addItem('gallery', item)`, `createMenuItem()`): they go on the list after the engine's, are picked with the keys, the mouse or a touch on phones, and do what their scripts say (`callback`, flickering first unless `fireInstantly`), like on V-Slice. SKYREBORN's Gallery shows up there. The list has V-Slice's `has()`, `getItem()`, `byName` (the engine's options with V-Slice's names: "storymode", "freeplay", "mods", "credits"), `resetItem()` (also to give one of the engine's options something else to do), `selectItem()`, `selectedIndex`, `selectedItem`, `accept()`, `enabled`, `busy`, `onChange` and `onAcceptPress`, and the menu has `canInteract`.
- Story Mode shows the weeks of V-Slice mods like V-Slice: the level's background (its color or image, it was always yellow), its characters ("props", dancing to the menu's music and playing "confirm" when picked) and its title graphic. Weeks' scripts (`extends Level`) run, and give the week its title, title graphic, the names of its songs, its characters and if it's unlocked or shown: Spooky Mix's OOGA BOOGEY week is "???" until it's beaten, then "YOU FOOL" with Ooga Booga on it. `currentLevelId` is the level's id, like on V-Slice.
- The results of a week show its title as the menu showed it when it was picked (V-Slice's `campaignTitle`): a week's script can change it, like Spooky Mix's does once it's beaten.
- Every menu has V-Slice's `refresh()`, which sorts what's on it by `zIndex` (Schwiftying's Story Mode called it on the menu).
- Songs have the rest of V-Slice's API: `variations`, `listDifficulties()`, `listSuffixedDifficulties()`, `hasDifficulty()`, `isDifficultyVisible()`, `getVariationsByCharacter()`, `getFirstValidVariation()`, `getBaseInstrumentalId()`, `listAltInstrumentalIds()`, `getAlbumId()`, `getStickerPackId()` and `getRawMetadata()`, for any song of the mods (it was only the one being played). Their difficulties (`getDifficulty()`, and `PlayState.instance.currentChart`, which was a plain object) have what V-Slice reads from the metadata and the chart (`characters`, `offsets`, `timeChanges`, `scrollSpeed`, `getEvents()`, `getStartingBPM()`...) and the audio functions: `getInstPath()`, `playInst()`, `buildVoiceList()` and `buildVocals()`.
- `VoicesGroup` works like V-Slice's: scripts make one (`new VoicesGroup()`, `addPlayerVoice()`, `addOpponentVoice()`) or get one from `buildVocals()`, and give it to the song (`PlayState.instance.vocals = ...`), which plays those voices from then on, where the song is. It has `getPlayerVoice()`, `getOpponentVoice()`, `playerVoices` and `opponentVoices` as groups, `playerVoicesOffset` and `opponentVoicesOffset` (the song keeps the voices that far from the instrumental) and `legacyVoiceSystem` (Vs Kapi and Whitty swap the song's voices this way).
- `Paths.inst()` and `Paths.voices()` with a suffix give that exact file ("-bf-erect" is "Voices-bf-erect.ogg"), null when it's not there, like on V-Slice. `FunkinSound` has `important` (it plays even when all 32 sound channels are taken) and `load()` takes it, and `stopAllAudio()` leaves the music and the sounds that persist alone unless asked, like V-Slice's.
- The pause menu takes options from scripts like V-Slice's (`currentMenuEntries`, `chooseMenuEntries()`, `clearAndAddMenuEntries()`, `resetSelection()`, `regenerateMenu()`), and `PauseSubState` has what V-Slice's options do: `resume()`, `quitToMenu()`, `restartPlayState()`, `changeDifficulty()`, `enablePracticeMode()`, `restartVideoCutscene()`, `skipVideoCutscene()`, `restartConversation()`, `skipConversation()` and `quitToChartEditor()`. Scripts can check `is PauseSubState` on it.
- Menus: Story Mode has `currentLevelId`, `currentDifficultyId`, `levelProps` and `rememberedLevelId`, Freeplay `rememberedSongId`, `currentVariation` and `forceSkipIntro`, the main menu `rememberedSelectedIndex`, and Character Select `curChar` and `gfChill` (with `danceEvery`). The options' pages have `items`, `preferenceItems`, `preferenceDesc` and `itemDesc`, and `ControlsMenu` the positions of its lines.
- `PlayState.instance.camControls`, `hitbox` and `pauseCircle` hide or turn off the touch controls, their arrows and the pause button. And `GameOverSubState.instance.gameOverMusic`, `HealthIcon.MAXIMUM_HEALTH`, characters' `singTimeSteps` and `getAtlasSettings()`, and conversations' `skipConversation()` and `resetConversation()`.
- The camera keeps following its point during a V-Slice song's cutscenes, like on V-Slice (Psych's stops then): the ones that move the camera by moving that point stayed still (Spooky Mix's OOGA BOOGEY intro). Setting `currentCameraZoom` before the song starts zooms right away, too.
- V-Slice mods' scripts can be `.hx` files too, like on V-Slice 0.8.4 and later (the ones with a class: Psych's own `.hx` scripts are still Psych's): YOURSELF's are all `.hx`, and none of them ran (no cutscene, mirror, health bar or lyrics, and Girlfriend was there). QT Rewired's Blissful 2021 gets its 2021 HUD this way too.
- Scripts' typedefs can have optional fields (`?script:Bool`).
- `FlxAtlasSprite` takes the folder of a texture atlas (`new FlxAtlasSprite(x, y, Paths.animateAtlas('lyric'))`), and `getGirlfriend(true)` (and the other characters') takes the character off the stage, like on V-Slice.
- A strumline's `scrollSpeed` is its own, like on V-Slice: a script that slows down one side leaves the other at the song's speed (YOURSELF slows the opponent's notes to 2, and the player's went that slow too, whatever the scroll speed option said).
- Strumlines have `scrollFactor` and `scale`, and when a script gives one its own cameras its notes go there too (on V-Slice they're inside of it): YOURSELF's opponent side is drawn on the stage, behind the opponent. A receptor's `direction` is its column for V-Slice scripts (Psych's is the angle its notes come from: YOURSELF's opponent receptors went 10000 pixels away), and receptors have `playStatic()`, `playPress()`, `playConfirm()`, `holdConfirm()` and `isConfirm()`.
- Songs have V-Slice's `difficulties` (`difficulties.get('default').get('hard')`), notes can be made by scripts (`new NoteSprite(noteStyle, direction)`) and `Assets` has `loadLibrary()`, `loadText()`, `loadBytes()`, `loadSound()`, `loadMusic()` and `loadBitmapData()`.
- Scripts that sort the song by layer (`PlayState.instance.sort(SortUtil.byZIndex, FlxSort.ASCENDING)`) leave the stage as it is, like on V-Slice, where the whole stage is one thing on the song: with My Fully Customizable HUD the characters went behind the stage's background, and only the background was seen (Whitty's Lo-Fight).
- With Combo Stacking off, the ratings that a V-Slice script animates on its own are no longer destroyed by the next hit: the script destroys them when its animation is over, and My Fully Customizable HUD reported an error.
- The rest of V-Slice's classes that scripts can import are there, so a mod that imports one no longer fails to load (My Fully Customizable HUD imported some):
  - Character Select: `CharSelectGF`, `CharSelectPlayer`, `Lock`, `IntroSubState`, `CharacterUnlockState` and `CharSelectAtlasHandler`.
  - Freeplay: `CapsuleOptionsMenu` (the menu of instrumentals, Freeplay has `cleanupInstSelectMenu()` for it) and `SongItemGroup`. The title's `AttractState` and the pause's `GitarooPause`.
  - Options: `ColorsMenu`, `OffsetMenu` (it opens the engine's Note Offset screen), `SaveDataMenu`, `ModMenu`, `FunkinSoundTray` and `ControlsMenu.InputItem` (it shows the engine's binds). `Prompt` is V-Slice's window again, with `ButtonStyle` (`Ok`, `Yes_No`, `Custom(yes, no)`, `None`). Clearing the save from a script (`Save.clearData()`) only erases what V-Slice mods kept in it, never the game's scores, options or controls.
  - Phones: `FunkinHitbox` (its hints press the notes, through the engine's touch controls), `FunkinButton`, `FunkinBackButton`, `FunkinOptionsButton`, `ControlsSchemeMenu`, `HitboxShowcase`, `SchemeMenuButton`, `PreciseInputHandler` and `ScreenUtil`. Every menu has `addHitbox()`, `addBackButton()`, `hitbox`, `backButton` and `camControls`, and `Preferences.controlsScheme` is the Touch Controls option ("Four Lanes" is the Hitbox).
  - Input and drawing: `PreciseInputManager` (the note keys of the engine's controls, with the time each was pressed), `FrameBuffer`, `FrameBufferManager`, `SpriteCopy`, `ScreenshotPlugin`, `TouchPointerPlugin` and `StickerSubState.StickerTransitionSprite`.
  - Charts: V-Slice's importers of other games' charts (`FNFLegacyImporter`, `OsuManiaImporter`, `StepManiaImporter`) and `DataParse`.
  - Left out on purpose: the game's start (`InitState`, the preloader), the save system and purchases, which only V-Slice itself uses. Character Select's speaker visualizer stays as it's drawn (the engine's atlases can't change a symbol while it plays).

### Lua

- The mod template (`mods/modTemplate.zip`) has the folders only Vortex Engine reads (`states`, `models`, `data/tutorials`, `images/gallery`), `sounds` and `fonts` folders that were missing, the state script template, and readmes that tell about the custom cursor, animated and winning icons, mod settings and the charts' extra characters and keys.
- 3D scenes (`makeScene3D`), drawn by the graphics card with real depth on a sprite of their own, on any camera and in any order with the 2D sprites:
  - Models: glTF and GLB (`makeModel3D`), with every metallic-roughness texture (base color, metal/roughness, normal, occlusion, emissive), alpha modes, double sides, vertex colors, morph targets, skins and lights, and the extensions KHR_materials_unlit, KHR_materials_emissive_strength and KHR_texture_transform. OBJ with their MTL too. Shapes made by the game (`makeShape3D`: box, plane, wall, sphere, cylinder, cone).
  - Animations from the file, played on the graphics card (skeletons too big for it are bent by the processor): fading from one to another (`play3DAnimation`), layers on some bones only (`play3DAnimationLayer`), `on3DAnimationFinished` and `on3DAnimationLoop`. Linear, step and cubic keys.
  - Lights: directional, point, spot and ambient, up to 8, with soft shadows from one of them. Physically based shading, a sky (colors or a 360 picture), ambient light from above and below, fog and exposure.
  - A camera with a field of view or orthographic, that can follow a model (`setScene3DCameraTarget`). Things out of its view are skipped.
  - 2D sprites and characters standing in 3D (`makeSprite3D`): they look as the game draws them, face the camera, and cast shadows. Texture atlas characters too (drawn on a texture of their own first), and any sprite with its shader (`snapshot`).
  - Lighter on phones and with the Low Quality option: simpler lighting, hard shadows, a smaller shadow map and fewer pixels. Texture Quality "Half" makes models' textures smaller too. The shaders a model needs are made when it's added, not on the frame it first shows up.
  - Groups and attaching to bones (`setParent3D`), and everything by tag: `setProperty`, `startTween` and HScript (`render3d.Scene3D`, `render3d.Model3D`...).
- More window functions: `setWindowScale(scale)` / `getWindowScale()` (the window as a size of the game's, same shape), `centerWindow()`, `setWindowFullscreen()`, `tweenWindowPosition()`, `tweenWindowSize()`, `tweenWindowScale()` and `shakeWindow()`. All put back when the song is left.
- Cameras of scripts can be put in another order after they're made (`setLuaCameraOrder()`) and listed (`getLuaCameras()`). Extra characters: `extraCharacterExists()`, and `setExtraCharacterSide()` / `setExtraCharacterSingsAll()` to change which notes they sing during the song.

### Mods for older Psych Engine (0.4 to 0.7.3)

- The see-through splash Psych makes to load the splash image is gone once it was drawn, like on Psych 0.7: scripts that make every splash visible on a hit (Mario Madness, on each "Sick!") left it stuck on the left of the screen.
- `removeLuaSprite("dad")` (or "gf", "boyfriend") no longer takes the song's character away when no script made something with that name: up to Psych 0.7 it only took Lua sprites, and mods made then count on it (Mario Madness's I Hate You had no opponent, and crashed at the end).
- The video players of then (hxCodec's `hxcodec.flixel.FlxVideo` of 0.7, `vlc.MP4Handler` and `VideoHandler` of 0.6) work in HScript and `runHaxeCode`: they're the video player of now with their old ways (`play(path)`, `playVideo(path)`, `onEndReached`, `finishCallback`, `bitmapData`). Vs Mario's Powerdown cutscene didn't play.

### Gameplay

- Ghost Notes work with texture atlas characters too.
- Long notes are drawn in the HUD's order again, still with the Sustain Wiggle: what the HUD has under the notes (the health bar, a mod's lava rising behind the notes) no longer covers them (Mario Madness's I Hate You hid the long notes under its lava). They also shake with the HUD now.
- With the Sustain Wiggle on, what a script puts on the HUD under the notes stays under the long notes too after the script sorts the HUD by layer (`refresh()`): YOURSELF's cutscene video near the end of Silly Billy covered the long notes, which were gone until it was over.
- With the Sustain Wiggle off (or shaders off) the long notes are on the HUD's camera, like on Psych, and nothing is drawn twice. Turning the option on warns that its camera gets the HUD's shaders too, so they're done twice: not recommended on songs with shaders.
- With Score Camera on "Game", the ratings and combo numbers are drawn over everything on the game's camera, even what a song adds after them.
- With Score Camera on "Game", a rating pops up next to the player only while the player is where the camera is looking: otherwise next to the opponent, then Girlfriend, and if none of them is, in the middle of the screen. It's kept inside the screen too.
- V-Slice Freeplay: a long difficulty name written with letters ("NOTSPECIFIED") is squeezed to fit between the arrows.

### Online

- Joining takes a tunnel's address too (`name:port`, like Pinggy's or bore's TCP tunnels to port 8888, listed by region in the README and on the site), typed or pasted: only the host needs the tunnel program, the other player needs nothing. The host's screen suggests it when the router can't open the port.
- The other player's character on your screen: every note they hit had its animation replaced by the plain one a moment later (their key press came right after), so a song's "-alt" poses were lost on one screen only (Alone's Luigi stood up instead of singing sitting down). Their misses use the note's own animation too.
- With a slow connection, a note the other player missed took the next note of that direction away from your screen before it got to the receptors, and a late hit could take a note that was still coming. Their notes now wait as long as the connection takes.
- A cleaner look for the online menu: a darker color with a faint grid going by, bands at the top and the bottom for its texts, and the connection's state in color (green with a match, yellow while waiting, gray without one). The difficulty and the "P: preferences" hint no longer sit on the Tutorial button.
- Back from a match, the lobby is on the song, the difficulty and the side the host had picked, instead of the first song.
- The other player's numbers during the song are on a dark box, readable over any stage.
- The victory screen (the other player was knocked out) looks like the results screen, and the opponent's voice stops with the song (it went on singing on songs with the voices apart).
- The online menu stuttered every few seconds and took a few milliseconds a frame with many mods: the lobby's list of songs (hundreds of them) was updated on every frame even while hidden on the Host / Join screen. Now only the songs near the screen are, while the list is shown.
- Pasting the host's address with CTRL+V typed a "v" before it.

### Options

- Keystrokes: the style is previewed next to the setting, and the new **Custom** style opens an editor (`ENTER`): place each key and the keys per second over a gray screen with the arrows, the health bar and the time bar, separately for 1K to 9K. `CTRL` + click or dragging an area picks several to move together, the arrow keys move them a little, with snapping, undo / redo, reset and a Downscroll view.
- Check for Updates (Vortex): the update check looks for new releases of Vortex Engine instead of Psych Engine's, without slowing the game down, and the main menu tells you when one is out. "Not now" isn't asked again until the next version.
- MS Offset Display (Vortex): how early or late each note was hit is shown under its rating ("+12ms Late", "-5ms Early"), colored by the rating, like Kade Engine had.
- Show Locked Songs (Vortex): Freeplay also lists the songs of weeks that are still locked (`"startUnlocked": false`), without beating the weeks before them.
- Going fullscreen or back to a window with Alt+Enter (or F11, or a mod's script) changes the "Window Mode" option too, so mods that check it see what the window really is.
- FPS Counter (Visuals): it's now Off, Simple (only the FPS) or Detailed: the lowest, average and highest FPS of the current screen or song, and how much CPU, GPU and VRAM the game itself is using (other programs don't count), with the memory and the logic and drawing times. GPU and VRAM are Windows only.

### Touch controls

- Mobile Options (Options > More): the touch controls' settings and Render Resolution in one place.
- Arrow Size: makes your arrows and their notes bigger (or smaller) in the Arrows mode; big arrows come closer together to fit the screen.
- Touch Upscroll: your arrows at the top and the notes going up (the pause button moves to the bottom in the Arrows mode).
- The mouse cursor isn't drawn on phones: its picture stayed where the screen was last touched.

### Performance

- The part of the HUD under the long notes isn't drawn while the Sustain Wiggle is off (it's empty then): one camera less to draw, which costs more when a song turns the HUD.
- The ratings and combo numbers of each hit are the same sprites used again instead of new ones for every note, which leaves less for the garbage collector. Songs with a script that goes through them (`comboGroup`, `comboPopUps`) keep making new ones, like Psych does.
- GPU Caching (still off by default) is safe to turn on: a script that reads the colors of an image (`getPixelColor`, the Character Editor's icon color) gets them from the image's file instead of crashing the game, and on a phone that throws away what was on its graphics card when the app leaves the screen, the images are sent to it again instead of going black. The same goes for Texture Quality on "Half". With it on, a song takes much less RAM: 420 MB to 116 MB on Bopeebo, 900 MB to 300 MB on a heavy mod.
- Android: VSync stays off, also after the app leaves the screen and comes back (it could turn back on by itself, which drops a phone that can't keep 60 FPS straight to 30).
- The images a song loads go to the graphics card on the loading screen, like V-Slice does, instead of the first time they're drawn: the stop right after a song starts went from about 100 ms to 23 ms on Whitty's Lo-Fight, and a character or part of the stage that shows up later no longer stops the song for a moment (on phones it took longer).
- The game is built with Haxe's analyzer optimizations (`analyzer-optimize`), like V-Slice: the same code, a bit less work for the processor.
- Songs played from a menu stop less often: what the menus had read of every V-Slice mod's scripts stayed during the song (every module keeps the classes there were when it was read, and on the menus that's every mod's: one a mod keeps between screens, like Whitty's and Kapi's Freeplay stars, held all of them), and the garbage collector went through all of it every time it ran. Each collection took ~48 ms on Bopeebo picked from Freeplay (with 17 V-Slice mods installed) and ~3 ms opened directly; now ~16 ms. Whitty's Lo-Fight went from ~55 ms to ~26 ms. On phones those stops are several times longer. Every visit to a menu also left another copy of every mod's script functions with default values behind (they added up song after song): not anymore.

### Fixes

- The "BETA" warning is no longer shown when the game opens.
- Phones: shaders made on a computer that didn't compile on a phone (whose rules, GLSL ES, are stricter) are tried again written by those rules, and work: V-Slice's drop shadow (the rim light of the Senpai, Thorns and other Erect stages, where the characters weren't drawn), whole numbers where decimals are expected (`x * 2`), uniforms given a value where they're declared, and more. Of 141 shaders of mods and of the game, 28 didn't compile by those rules and 20 of them now do (most of the other 8 have errors a computer finds too).
- A shader that doesn't compile at all now leaves what it's on drawn without the effect, instead of invisible.
- Phones: the notice that a Lua function was stopped after failing every frame is only shown with `luaDebugMode` on, like the script's errors themselves (a mistake of the mod's own, which Psych hides the same way).
- V-Slice pixel icons (32x32, like Senpai's and Spirit's) were tiny outside a song: on the online song list, Freeplay and scripts. They're made 150 pixels wide like V-Slice does, wherever they're shown.
- Colors with 8 digits ("FFFFFFFF", "#80FF0000") came out half see-through (also in Psych Engine on Windows and Android): images faded or tinted with them, like old mods' full-screen pictures and jumpscares (Vs Mario's blue screen on Innocent and the jumpscares of FIND), were half transparent. Lua's `getColorFromHex`, event colors, V-Slice dialogue and Freeplay colors are fixed too.
- Main menu (also in Psych Engine): the mouse moved straight across (only sideways, or only up and down) didn't pick the option under it; ENTER on the frame ESC was pressed opened an option after leaving; a mod that took the menu's music away crashed it.
- Story Mode (also in Psych Engine): with a week hidden until unlocked before a locked one, the lock was drawn by another week (or the menu crashed), and finishing a week could mark another one as completed (the one at its place among all the weeks, hidden ones included), so the next week didn't unlock. The `week` of Lua scripts was that other one too.
- A chart's `"mania"` is read the way it was meant: Psych Engine Extra Keys' (its number plus one) or the older one of Shaggy's mod and Kade forks (0 is 4 arrows), told apart by the columns its notes use. Charts with `"mania": 0` were played with a single arrow (Wednesday's Infidelity's Accelerant).
- 3D: texture atlas characters standing in a scene stand on their feet, not on the bottom of their box (V-Slice's Darnell floated over the floor).
- Windows: screenshots (Print Screen, Win+Shift+S, screen recorders) of the game in fullscreen were black or showed an old picture of it, small in a corner: the window is now a pixel past the monitor above and under it, which keeps it going through Windows' compositor. The game itself stays right on the monitor.

### Translations

- Brazilian Portuguese for all new text.

---

## v1.5

### Highlights

- Android support with touch controls.
- Codename Engine charts.
- V-Slice subtitles and many V-Slice mod fixes.
- Mods for older Psych Engine (0.4 to 0.7.3).
- New Lua functions: cameras of scripts, shaders on cameras, the window, notes and extra characters during the song.
- A crash screen instead of closing, with a report.
- Better Discord Rich Presence.

### Codename Engine charts

- Codename charts are read like Psych ones: strumlines, `meta.json`, `events.json` and their events.
- Chart editor: **File > Open Codename Engine Chart...** converts a Codename chart; saving makes a Psych chart without replacing the original.
- Extra characters can have their own receptors.
- "Camera Target" takes a duration, ease, snap, offset and position. "Set Camera Zoom" can zoom the HUD and takes `*value` (times the stage's zoom).
- Continuous BPM changes.
- Notes can be sung by the girlfriend (`"gf"` singer) or by a hidden character (`"hidden"` singer).
- "Play Animation" accepts an extra character's tag.

### V-Slice mods

- Mods made for every song (HUDs, scoring systems) also run on base game and Psych songs.
- Scripts find their own mod's files on any song.
- Script loops that never end are stopped after 5 seconds and reported in `hxc_errors.txt`.
- `onNoteGhostMiss` is called before a ghost press counts, and can cancel it.
- Killing a note from a script no longer freezes the game.
- V-Slice scripts use V-Slice's own fonts.
- Texture atlas signals (`animation.onFinish.dispatch('end')`) take their values directly from scripts, like V-Slice's.
- Added for scripts: `comboPopUps.displayRating()`, settable `isPracticeMode` and `isBotPlayMode`, `holdNoteSprite`, `Assets.cache`, options menu pages, `TextMenuList`, `MenuTypedList`, `SongNoteDataRaw`, `GRhythmUtil`, `thx.Objects`, `HealthIcon.configure()`.
- V-Slice compile flags (`desktop`, `hxvlc`, `FEATURE_*`) are defined for scripts' `#if`.
- `!value is Type` is parsed like Haxe does.
- Freeplay and Character Select are found at `FlxG.state.subState`, like on V-Slice.
- Characters are looked up in V-Slice's order: the mod's, the base game's V-Slice version, then other enabled mods'.
- A song can use another mod's character, with its images and script.
- When several scripts target the same character, stage, song or event, the last one loaded wins, like on V-Slice.
- Freeplay lists a V-Slice mod's songs in the order of its levels.
- Stage layers are sorted after the characters are added.
- Stage props from the stage file have their layer before the stage script runs.
- Props added twice are only sorted once.
- Named props belong to their own stage.
- `.hxc` files are loaded from anywhere in the mod, not only `scripts/`.
- Dialogue box scripts (`extends DialogueBox`) work, with their fonts, sounds and animations.
- Script functions with no return value return null.
- Scripts keep finding their mod's classes when another mod's song is played.
- Characters sing through their script's `playSingAnimation()`.
- `Countdown.skipCountdown()`, `stopCountdown()`, `pauseCountdown()`, `resumeCountdown()` and `resetCountdown()` work.
- The stage's `pause()` and `resume()` work.
- The stage's `update()` runs every frame.
- The stage has `forEach()`, `forEachAlive()`, `forEachExists()`, `forEachDead()` and `forEachOfType()`.
- `Save.instance` score, favorite and unlock functions return real values; `charactersSeen` and `addCharacterSeen()` added.
- Mod settings (`Save.instance.modOptions`) are saved.
- Script errors are reported with their line.
- Atlas characters: `animation.play()` skips the script's `playAnimation()`; `stamp()` accepts them; `applyStageMatrix` can be enabled after creation.
- Results screen and Freeplay DJ animations are placed like on V-Slice 0.8.
- Characters with a sing time of 0 return to dancing only after singing.
- Spritesheet frames with no size are empty.
- "Mix and match" characters (spritesheet characters with texture atlas animations) are supported.
- Ghost notes copy the character that is visible and its shader.
- Subtitles: `songs/<song>/subtitles/song-lyrics.srt` is shown during the song, and scripts can assign subtitles to cutscenes. Can be turned off with the Subtitles option.
- Chart events with the same name as an engine event are left to the mod's scripts.
- Chart events only made by another enabled mod's scripts use that mod's script.
- Play as Opponent: mod health bars and health drains follow the played side; notes another character sings still count as hits.
- Note styles made by scripts (`ScriptedNoteStyle`) are supported: their own ratings (`buildJudgementSprite()`, like QT Rewired's "dodged") pop up during the song.
- Enums declared by a script (base game Nene's `NeneState` and `PupilState`) can be imported by other scripts, whatever order the files are loaded in. A file with an enum keeps its `package`.
- Added for scripts: `FlxAssets.FlxShader`, `SubtitlesAlignment`, `PlayState.popUpScore("rating")`, the rating group's `add()`, `remove()` and `insert()`, an atlas sprite's `frameIndex` and `animation.finishCallback`, a character's `_data` with its file's animations, and a prop's `setAnimationOffsets()`.
- `FunkinSound.load()` accepts a whole file path (`sounds/.../name.ogg`).
- Scripts can import everything V-Slice's can: every class of flixel (with addons), openfl and lime is built in, like V-Slice does; every abstract gives its values and static functions (`FlxAxes.X`, `FlxTextAlign`, `FlxTweenType`...), and typedefs import as their class (`FlxSpriteGroup`) or as a type.
- Added V-Slice's enums (`Control`, `PauseMode`, `HealthIconState`, `AtlasFont`, `ScoringSystem`...), its scripted class interfaces, `FunkinGroup` (a sprite group, as on V-Slice, with the sprites' `localX`/`localY`...), `StickerSubState`, `FreeplayState.build()`, its built-in song events and note kinds as classes to extend, `DialogueBoxRegistry`, `SpeakerRegistry`, `DataAssets`, `IntervalShake`, its shaders and array tools, `FlxRadialGauge`, and the sandboxed Discord and Newgrounds clients.
- What a script imports comes before the engine's own version of a name: `import funkin.util.tools.StringTools;` gives V-Slice's, with `stripSuffix()` (IndieCross' HUD icons).
- Added for scripts: settable `PlayState.instance.startingSong`, the health bar's `updateFilledBar()`, V-Slice's sprite functions on any sprite (`getCurrentAnimation()`, `hasAnimation()`, `playAnimation()`, `loadTexture()`, `loadSparrow()`, `makeSolidColor()`...), V-Slice's controls (`ACCEPT_P`, `BACK_R`, `FREEPLAY_FAVORITE`, `VOLUME_UP`...), its scoring, song and file dialog constants.
- Shaders made by scripts have V-Slice's `setBitmapData()` and `getBitmapData()` (Vs Impostor's heat wave).
- Script classes that extend `ScriptedStrumline`, `ScriptedStickerPack`, `ScriptedFunkinVideoSprite`, `ScriptedFlxStrip` and the scripted characters extend the real thing.
- Texture atlases: `animation.addByPrefix()` and `addByIndices()` (by frame label or symbol), and V-Slice's names to go through their symbols (`library.getSymbol()`, `timeline.getLayer()`, `layer.forEachFrame()`, `frame.elements`, `frame.forEachElement()`), used to put a sprite in place of a symbol.
- V-Slice's libraries `json2object`, `thx.core` and `thx.semver` are built in, so scripts get the real ones; a mod's `apiVersion` and `modVersion` are versions (`toString()`, comparing), like on V-Slice (Spooky Mix and Hazier Hiver gave errors).
- A mod whose images are only `.astc` files (the phone version of a V-Slice mod) gets a warning in `hxc_errors.txt` saying those images only open on V-Slice for phones, and to use the computer version.
- Long notes of a strumline a script makes take their note's image and the song's scroll speed (Hypno's Lullaby's flipped strums gave an error on every note).
- `StageRegistry.instance.fetchEntry()` gives the stage the song is on when it's that one, and the same one each time otherwise, like V-Slice's registry: a new one was made every time, with none of what the stage on the screen had (IndieCross asks for its stage on every frame).
- A strumline a script makes for itself (`new Strumline(noteStyle, isPlayer)`) no longer moves and hides the song's own receptors of that side (IndieCross' Bonedoggle took one side off the screen). Strumlines have `hitNote()`, `applyNoteData()` and `setPosition()`, and `currentChart.notes` lists the chart's notes.
- Scripts can set `PlayState.instance.currentDifficulty`, and stage scripts read their own `health`, like V-Slice's stage (a sprite group).
- Weekend 1's streets no longer crash the game when the player is a texture atlas character (SKYREBORN's Sky on 2Hot): Pico's shooting fade copies only a spritesheet player.
- "Multi" texture atlas characters find an animation that doesn't say which of their atlases it's on in any of them, like V-Slice, which joins them into one (QT Rewired's Boyfriend went back to his idle, lower than he should, instead of dancing at the end of Blissful).
- A song whose script stops the countdown and sets `PlayState.instance.isInCountdown = true` starts on its own with no countdown, like on V-Slice: QT Rewired's Obliterated Erect stayed on its intro forever.
- `animation.curAnim` of a texture atlas character has `pause()`, `resume()`, `stop()` and `play()` (QT Rewired's robot holds its entrance until its cue).
- What a script puts on the stage (`currentStage.add()`) stays under all of the HUD, whatever its layer and camera, like V-Slice's stage (a group under the HUD): QT Rewired's videos at the end of Obliterated Erect covered the notes.
- A texture atlas sprite playing one of its symbols by itself is placed by that symbol's box, like V-Slice's library (it was placed by the main timeline's): QT Rewired's saw was lower than on V-Slice and hit Boyfriend's legs instead of his head.
- A texture atlas sprite asked by a script to play a name it has as no animation, frame label or symbol stays as it was, like on V-Slice (it played its whole timeline).
- The game over has V-Slice's `goBack()`, `isEnding`, `canInput`, `controls` and `blueballed` for scripts, and its camera point exists when the death animation starts, so a character's script can move it then (QT Rewired's Boyfriend gave errors on his saw death and when leaving it).
- A song a V-Slice script ends early (`endSong()`, for a cutscene) is no longer a game over: Psych's check for skipped notes isn't done then, as on V-Slice (SKYREBORN's Tutorial).
- A script class's function called with fewer values than it takes gets null for the rest, like on V-Slice (Twinsomnia's characters). Characters have `isHoldingNote()`, `justPressedNote()`, the combo animations and their death camera's settings, strumlines `isKeyHeld()`, and `FunkinSprite` older V-Slice's cache functions (`cacheTexture()`, `cacheSparrow()`...).

### Lua

- `makeLuaCamera`, `removeLuaCamera`.
- `addCameraShader`, `removeCameraShader`, `tweenShaderFloat`.
- Window functions: `setWindowTitle`, `setWindowPosition`, `setWindowSize`, their getters, screen size and `windowAlert`.
- `spawnNote`, `getKeyCount`.
- `addExtraCharacter`, `removeExtraCharacter`, `getExtraCharacters`.
- `setClipboard`, `getClipboard`.
- `keyJustPressed('space')`, `keyPressed('space')` and `keyReleased('space')` work again.
- 3D: `angleX`, `angleY` and `z` on sprites, receptors and notes; `setCamera3D`, `tweenCamera3D`, `setPerspective`; `.obj` models with `makeLuaModel`, `setModelMaterialColor`, `getModelMaterials`.
- Examples in sections 12 and 13 of `scripts.txt`.

### Mods for older Psych Engine (0.4 to 0.7.3)

- Classes by their old names (`PlayState`, `ClientPrefs`, `GameOverSubstate`, `Conductor`, `flixel.system.FlxSound`...) in `getPropertyFromClass`, `setPropertyFromClass`, `callMethodFromClass`, `createInstance`, `addHaxeLibrary` and HScript `import`s.
- Options read the old way (`ClientPrefs.downScroll`, `globalAntialiasing`, `hideTime`); options of a mod's own engine give nil instead of an error.
- `healthBarBG`, `timeBarBG` and `camFollowPos` (moving it moves the camera at once, like before).
- `modchartSprites`, `modchartTexts`, `modchartTweens`, `modchartTimers`, `modchartSounds` and `modchartSaves` (now all in `variables`), and `getControl`.
- `isPixelStage` can be set again.
- Notes: `noteSplashTexture`, `noteSplashDisabled`, `noteSplashHue/Sat/Brt` and `colorSwap` (on notes and receptors with their own colored skins).
- Health bar: `createGradientBar` and `numDivisions`.
- Rating counters `sicks`, `goods`, `bads` and `shits`.
- Note skins: a mod's `images/NOTE_assets.png` and `images/noteSplashes.png` (where 0.6 kept them) are used when it has no new ones, and skins colored already (one color per arrow, like all of them up to 0.6) aren't recolored by the RGB shader.
- `debugPrint` with several texts, `removeFromGroup(group, index, true)` ("don't destroy") and `setObjectOrder` with a third value work like before.
- A script destroying the song's voices or a character no longer crashes the game.
- Functions: `getScore`, `getMisses`, `getHits`, `getGlobalFromScript`, `setGlobalFromScript`, `changePresence`, `clearUnusedMemory`, `setRatingString`.
- Variables: `cameraX`, `cameraY`, `inChartEditor`, `ghostMisses`, `hideTime`.
- An error in an HScript function given to the game (an animation's, tween's or timer's end) is shown like other script errors instead of closing the game.

### Gameplay

- Change Stage event (Lua: `changeStage`, `onChangeStage`, `onChangeStagePost`).
- Leaving a song from a mod's pause menu goes to the chosen Freeplay style.

### Options

- Keystrokes display (WASD or DFJK).
- Click Between Frames (Windows).
- Keystrokes and Break Timer have their own camera.
- Texture Quality: Half draws big images (characters, stages) from textures of half their size, for weak phones and graphics cards.
- Widescreen: songs and menus fill ultrawide screens. The HUD is no longer cut at the 16:9 edges when it zooms in.
- Shaders option also disables V-Slice and script shaders.
- Subtitles option.

### Touch controls

- Modes: Arrows (touch your own arrows, V-Slice layout), Hitbox and Buttons, with a pause button and opacity setting. Extra keys supported.
- Menus: drag to scroll, tap to select, back button, and on-screen pad.
- Extra buttons for Freeplay and Story Mode (Gameplay Changers, Listen, Favorite).
- Dialogues and cutscenes: tap to continue, Skip button.
- Keys asked for by scripts (a dodge on SPACE) get an on-screen button while the script uses them.
- Mouse mechanics in songs (popups to click, buttons of a mod): every new touch is a click where it was, also while another finger holds the arrows. V-Slice's `TouchUtil` sees every finger.
- Quick taps that start and end between two frames (slow phones) are no longer lost, on the arrows and as clicks.
- Online: the phone's keyboard opens to type the IP and the nickname, the nickname is changed by tapping it, and a Chat button opens the chat out of songs.
- Touches land where the finger is with a Render Resolution below the screen's when the screen changes size after the game starts (the navigation bar hiding on a lot of phones): they landed to the right of the finger, the more the further right (a song's right arrow only answered when touched to its left).
- The menus' pad takes a finger that lands a little off its buttons (the nearest one), and a touch next to it is never a touch of the screen behind it: on Freeplay, pressing up opened Character Select (the DJ is under the pad).

### Android

- Builds for 32 and 64-bit Android 7 and newer, with mods, HScript, Lua and videos.
- Game folder: `Android/media/com.team.vortexengine/` on the phone's storage (mods in its `mods` folder), with no permissions needed.
- Game files are copied on first launch, after updates, and if deleted. V-Slice fonts and empty files are copied too (V-Slice scripts showed the engine's fonts on phones).
- Closing the game (the X on the main menu) no longer makes Android report a crash.
- Images bigger than the graphics card takes (4096 pixels on a lot of cheap phones, where some characters are 8192) are sent at the biggest size it takes instead of showing black or not at all.
- File names are case-insensitive.
- Freeplay: tap the DJ to open Character Select.
- Game images are hidden from the phone's gallery.
- FPS counter with logic and drawing times.
- Hits are judged with the estimated music time, fixing late judgements (also on PC).
- Render Resolution option (720p by default).
- 60 FPS by default.
- Delay setting up to 2500 ms.
- Computer-only options and features are hidden.

### Editors

- Character Select editor: custom icons (Icon tab).
- Character Select finds icons like V-Slice.

### Performance

- V-Slice scripts run about 30% faster.
- Scripts' `return`, `break`, `continue` and `for` loops no longer go through exceptions, which on phones took up to a third of a second each: songs with V-Slice scripts (the base game's Boyfriend) and menus with mods installed ran at a few frames a second there.
- `i++` on a local variable works in HScript (it never changed the variable).
- Sprite data files are no longer read again for already loaded images.
- Note skins are no longer checked on disk per note.
- Mouse movement during songs no longer causes stutters.
- On phones, a script function (Lua, HScript or V-Slice) that fails every time it's called is stopped after 30 errors in a row, with a warning, since each error there takes a long time: one script error per frame left menus and songs at a few frames a second (Spooky Mix's main menu, some VsGorefieldV2 songs). Computers keep calling it, like Psych.
- The main menu's placeholder background sprites have an image, so mods that replace the menu and read them no longer error on every frame (Spooky Mix).
- Lua's `playAnim` on an object that doesn't exist gives a warning instead of an error.
- A script setting something an object has no variable for (`sprite.zIndex`) no longer throws an error inside the engine each time, which on phones made a stutter of a few hundred milliseconds (Vs Impostor's double note trails, on every double note).
- An atlas character drawn on a sprite by a script (`stamp()`) reuses the image of each pose instead of making a new one every time.

### Discord Rich Presence

- Songs show the song, difficulty, mod, score, accuracy, misses or full combo, and time left.
- Paused, Game Over, Botplay and online matches are shown.
- Menus show the selected song, week, results, achievements, enabled mods and online lobby.
- Engine logo, status icons and buttons to the site and Discord server.
- Mods that set their own presence keep it.
- Texts follow the game's language.

### Crash handling

- Errors no longer close the game: a crash screen shows the error and where it happened, with a way back to the menus.
- Crash reports in `crash/` include the mod, song, difficulty, song time, screen and the last steps.
- Also on Android.

### Fixes

- Widescreen: the stage's camera is moved by mods from where it rests (`camGame.x = 0`, sways on the beat), like without the option: the stage left a black bar on the left side when a mod moved it (Schwiftying's Rigamarole).
- Title screen: mods can change it again (`images/gfDanceTitle.json`, `logoBumpin`, the girlfriend), as in Psych Engine.
- Main menu: back to Psych Engine's layout (animated options in the middle, achievements and options in the bottom corners), with Online and Gallery in the same style and an X to close the game. Mods can change its sprites again.
- The options open and close right over the main menu, without sliding.
- V-Slice mods that add options (Vs Impostor) no longer report errors on the main menu after the options are opened.
- Options V-Slice mods add on their scripts' updates (Vs Impostor's BF skin and pet) show up in the Mods tab. A mod opening V-Slice's options menu gets the engine's.
- A screen asked for while another one is on its way (a mod's button leaving the main menu while ESC goes back to the title) is left out instead of both being opened, which broke the next screens or crashed. The main menu plays its music again if a mod stopped it.
- Freeplay froze on songs whose instrumental is an OGG video.
- Crash when changing screens after a script destroyed a sound.
- Android: every Lua script crashed the game (the video player's library has a Lua of its own, and parts of it were used instead of LuaJIT).
- Crash when a removed extra character danced.
- V-Slice "Change Character" events couldn't switch back to base game characters.
- V-Slice health bar frames were misplaced when moved apart from the bar.
- Options: lists showed two colons.

### Translations

- Brazilian Portuguese for all new text.

---

## v1.4

### ✨ Highlights

- **Extra keys:** songs with 1 to 9 arrows per side, for mods like Shaggy's 6 and 9 key songs.
- **Tutorials:** a "Tutorial" button on the menus and editors. Boyfriend zooms into each part of the screen and explains it.
- **Online:** the port opens by itself (UPnP), there's a chat, you can see the other player's preferences, and a mod the other player doesn't have can be sent to them.
- **New options menu:** one panel with tabs, a preview of the note and splash skins, and a **Mods** tab with the settings that mods add.
- **Screenshots and the Gallery:** `F3` takes a screenshot anywhere, and the Gallery shows them.
- **New gameplay changers:** Only Sick, Random Chart, Random Scroll Invert, Fade In, Fade Out and Random Note Speed.

---

### 🎹 Extra keys (1 to 9 arrows)

- A chart can have `"keyCount": 6` (Psych Engine Extra Keys' `"mania"` is read too: its number plus one). The notes are `0` to `keyCount - 1` on one side and `keyCount` to `keyCount * 2 - 1` on the other.
- Each column uses one of the 4 arrows, or the middle one (the "space" key). A second arrow of the same direction gets its own color. The arrows get smaller the more there are.
- Default keys: 6 keys `S D F J K L`, 7 keys `S D F Space J K L`, 9 keys `A S D F Space H J K L` (and 1, 2, 3, 5 and 8 keys too).
- **Options → More → Extra Keys** changes the key of each arrow, for every number of arrows.
- Chart editor: **Arrows per side** in the Song tab. Changing it keeps each note on its side and in its column.
- Characters sing the animation of the arrow's direction; the middle one sings up.

### 🎓 Tutorials

- A **Tutorial** button (and the `F6` key) on the main menu, Freeplay (both styles), the options, Online, the mods menu, the Gallery, the editors menu, and the Chart, Character, Stage and Character Select editors.
- The screen zooms into each part, the rest gets darker, and Boyfriend explains it in a speech bubble. `ENTER` or a click goes on, `BACKSPACE` goes back, `ESC` leaves.
- The button can be hidden in Options → Vortex Engine → **Tutorial Button**.
- **Mods can make their own:** `data/tutorials/<ScreenName>.json`, with targets by name, zoom, tabs to open, poses and translations. See the README.

### 🌐 Online

- **UPnP:** hosting asks the router to open port `8888` by itself and shows the IP to send to your friend (`C` copies it). If the router can't (UPnP off, or an internet provider using CGNAT), the screen says so.
- **Chat:** `T` opens it in the lobby, during the song and on the results. Its key can be changed in Controls.
- **Paste the IP** with `CTRL+V` when joining.
- **The other player's preferences:** `P` in the lobby shows them (downscroll, middlescroll, lane underlay, ghost tapping, note skin, offset, FPS).
- **Opponent's View** (new option, on by default): you see the other player's notes the way they do, going down if they use Downscroll, with dark lanes if they use Lane Underlay.
- **Sending a mod:** if the host picks a song from a mod the other player doesn't have, they're asked if they want it, with its size and a warning that mods can have scripts. If they accept, the host sends it, it's installed and turned on, and the match starts. A mod that's there but turned off is only turned on.

### 🎮 Gameplay

- **New gameplay changers:**
  - **Only Sick:** anything worse than a Sick counts as a miss.
  - **Random Chart:** every note goes to a random column.
  - **Random Scroll Invert:** every 16 beats, the receptors may glide to the other side of the screen.
  - **Fade In / Fade Out:** the notes appear only near the receptors, or disappear before reaching them.
  - **Random Note Speed:** each note comes at its own speed.
- **Ghost Notes** play the animation the character was in, including custom ones.
- **Game over** loads with the song, so dying doesn't freeze the game for a moment.

### ⚙️ Options

- **New options menu:** one panel with tabs (Gameplay, Graphics, Visuals, V-Slice, Vortex Engine, Mods, More), with the keyboard or the mouse. Hold LEFT/RIGHT to change values faster, and `R` resets a setting.
- **Note skin and splash preview:** the arrows show up next to these settings, with the splashes playing.
- **Mods tab:**
  - V-Slice mods' own settings, added the way they do on V-Slice (`createPrefItemCheckbox`, `createPrefItemEnum`, `createPrefItemNumber`, `createPrefItemPercentage`).
  - Psych mods' `data/settings.json`.
- **Supersampling:** the game is drawn bigger than the window and shrunk to it, for smoother edges (like DSR on NVIDIA cards).
- **Controls:** two actions on the same key that work during a song (a note key that's also the chat's, for example) get a warning.
- New keys in Controls: **Chat** (`T`), **Screenshot** (`F3`) and **Tutorial** (`F6`).

### 📸 Screenshots and the Gallery

- `F3` takes a screenshot anywhere, with a flash, a camera sound and a small preview in the corner (clicking it opens the folder). The pictures go to `mods/images/gallery`.
- The **Gallery** has a new look and switches images faster, and `S` (or its button) saves a copy anywhere.

### 🛠️ Editors

- **Character Select editor:** a playable character can be a spritesheet (`.png` + `.xml`) instead of a texture atlas, in the new **Player Sheet** tab (Vortex only: the official V-Slice needs the atlas).
- Every editor has a tutorial.

### 🐛 Fixes

- V-Slice stages: an animation mirrored on its own is mirrored again (the cars driving backwards on Darnell Erect).
- South (Pico Mix): a second, broken A-BOT.
- Christmas stage: Boyfriend's outfit switching on its own, and Girlfriend and her speakers jumping every few seconds.
- Pixel health icons and their glow are placed correctly.
- The Break Timer follows the receptors when scripts move them.
- Options: opening Note Colors with `S` from the main menu's options gave a black loading screen with "Null Object Reference".

### 🌎 Translations

- Brazilian Portuguese for everything above.

---

💬 **Join the Vortex Engine Discord server:** https://discord.gg/QKjMSpeHW
