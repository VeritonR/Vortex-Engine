# Changelog

## v1.9.1 (Unreleased)

### Options

- **Shaders** is one option with Off, Half and Full. Half is what Shader Resolution did, which is gone from Graphics and from Mobile Options. What you had picked is kept.
- The keys of songs with 1 to 9 arrows are set in **Controls**, together with the usual ones: the first line picks how many arrows, and each note shows its arrow. The Extra Keys menu is gone. Each note takes two keys now, and gets the warning when another action uses the same key.
- The volume can be any number from 0 to 100: a tap on **+** or **-** changes 5%, and holding the key moves it until you let go. The new bar has 20 blocks and shows the number.
- **Cross-Engine Scripts** joins V-Slice Scripts on Psych Songs and Psych Scripts on V-Slice Songs: Off, one way, the other, or Both.
- **Widescreen** fills taller windows too (4:3 and such): the menus go from the top to the bottom of the window instead of having blurred bars above and under them, and Freeplay shows more songs.

### Performance

- Songs with several overlay-like blends at once (overlay, hard light, difference, darken...) draw faster, most of all on phones: each blend goes on from the last one instead of drawing the whole scene again. They look the same. After a big effect, a small one no longer goes on using textures the size of the screen.
- Sustain Wiggle no longer puts the whole screen through its effect while there are no long notes to be seen.

### Modding

- Health bars with round ends. A mod's own round `healthBar.png` no longer shows the square corners of the colors past it, with nothing to do. For a round frame put over the bar by a script, `setProperty('healthBar.roundness', 1)` makes the bar itself round (0 is square, as always). It works on `timeBar` too.

### Fixes

- Resetting the keys to the default ones works on a first run too: keys changed before the first save became the default ones.

- Lua scripts:
  - A tween on something without that property (`doTweenAlpha` on a group, a typo) or one whose sprite is removed before it ends no longer closes the game: it's said in red and the script goes on. So does a script that removes or closes itself.
  - `startTween` can be stopped with `cancelTween`, a second one with its tag takes its place, and one with the same name as a sprite no longer takes the sprite away. Its functions get the tag as it was given (`onComplete = 'onTweenCompleted'` did nothing on some mods).
  - Tags that start with `tween_` or `timer_` can be cancelled.
  - `getPropertyFromGroup` and the others reach the characters' groups, groups inside of something (`playerStrums.members`) and lists and groups a script made. `callMethod` works with no arguments, and `setVar` with texts that have `::`.
  - `setSoundPitch('', 1.5)` changes the music, and `anyGamepadPressed` answers.
  - Objects HScript gives to Lua with `setOnLuas` or `callOnLuas` arrive as `nil` instead of mixing up the other values or closing the game.
  - A texture atlas that isn't there is said in red instead of stopping the script.
  - Playing as the opponent, a tween of the health goes to the right side of the bar.
- HScript (`.hx` files and `runHaxeCode`):
  - An error in a function with a name given to the game (`{onComplete: done}` in a tween, a timer, a signal) no longer closes the game: it's said in red, like in functions without a name. So are a tween on something without that property, an error of the game at the top of a file and one in a script that closes itself.
  - `runHaxeCode` can call a Lua function of the same script that uses `runHaxeCode` too. The first code lost its variables and stopped in the middle.
  - A name used by a loop or a block before (`for (i in 0...4)` at the top of the file) can be used again for something else. It gave "Null Object Reference".
  - Parameters get their default value (`function move(x, speed = 2)`).
  - `using Lambda` no longer takes the place of a map's own `exists`, and a `find` that finds nothing gives `null`. `thing?.doIt()` does nothing when there's no `thing`. `1e3` is 1000. Two classes with the same name can be imported with `as`.
  - `import openfl.display.BlendMode` works, `anyGamepadPressed` answers, and `debugPrint` takes anything.
  - Errors of a file that couldn't be read say the line.
  - `cameraX` and `cameraY` are there, like on Psych 0.7.3.
  - Scripts find the things of the game by their names faster.
- Hitting notes:
  - Presses are judged by a steadier clock. The sound only says where it is now and then, which made the same press a few milliseconds early or late each time, up to about a frame. Now it's off by 1 or 2 ms. Hits count about 5 ms later than before on average: who uses `Rating Offset` may want to check it.
  - On songs faster than 2.1, a note could be missed before the time `Safe Frames` gives was over (100 ms instead of 166 at a speed of 3.5), and a late press found nothing to hit.
  - A Hurt Note right before a normal note of the same arrow no longer takes its place. The normal one is hit, as on V-Slice.
  - The first key pressed after using a controller counts. It was lost.
  - The Chart Editor's test judges presses like the song.
  - V-Slice scripts are told how late a note was hit (`hitDiff`) with a positive number, as on V-Slice. It was the other way around.
- V-Slice scripts:
  - A script that imports two things with the same name (the game's `Stage` and OpenFL's) is read like on the V-Slice version its mod was made for. A whole song could be left with only Boyfriend on a black screen: no opponent, video, effects or events.
  - Long notes can be given a shape of their own (`customVertexData`, `setVertices()`, `setUVTData()`, `setIndices()`...), which is how mods curve them, and take `setColorTransform()`, `noteDirection`, `flipY`, `camera`, `draw()` and the rest of what V-Slice's have.
  - `strumline.strumlineNotes.group` is there.
  - Characters keep the position of each pose when the stage's script changes their `offset`, and scripts read the right `offset` and `animOffsets` of them.
  - A cutscene's video stays on the screen when a mod's transition ends over it: only its sound was left.
  - V-Slice scripts that have `=<` instead of `<=` work, with a yellow warning: it's only Vortex Engine that reads them, on V-Slice the script breaks.
  - The messages of scripts are seen over a cutscene's video.
  - A script with a typing mistake is shown in red on the menus too, with the line of the mistake, and no longer on the mod's other songs.
  - A character made of a texture atlas shows when a script puts it inside another one's (`FlxSpriteElement`), like a player held in the opponent's hand.
  - Restarting a song whose stage makes its characters and videos when the countdown starts no longer stops with an error, and a stage's cutscene isn't played again on the third try.
  - Going from fullscreen to a window in the middle of a song no longer moves the stage of mods that draw their shaders at 720p.
  - With Ghost Tapping on, pressing a key with no note no longer counts as a mistake for the songs and stages of V-Slice mods (`onNoteGhostMiss`): each press added to their punishments, like a screen full of pixels that never went away.
- A video stopped right when it starts no longer freezes the game.
- Menus of V-Slice mods:
  - With `Menus From` on another mod or None, a mod that hides the menu to open its own no longer leaves the main menu all black. Story Mode, Freeplay, Options and Credits follow `Menus From` too, and more mods with menus of their own are on its list.
  - A menu no longer goes to another screen by itself. It happened after a script opened a screen while the game was still fading to a different one.
  - Spritesheets a script reads with `Paths.xml()` next to their picture load, as on V-Slice 0.9, and Flixel's own functions read a mod's `.xml`, `.json` and `.txt` files. A mod's Story Mode was left without its characters.
  - A script that plays a sound its mod doesn't have goes on, with nothing heard. It stopped there, and the back button of a menu did nothing.
- V-Slice reskin mods work: a mod with no songs that only has new versions of the base game's characters, icons, Freeplay DJ, title and Story Mode characters, sounds or cutscene videos is used on every song and menu, as on V-Slice. It did nothing before. What a song's own mod has still goes first, and `Menus From: None` keeps the engine's menus.
- V-Slice modules that change the characters by themselves in the middle of a song (`character.currentStage = stage`) no longer stop halfway, with the old character gone and the new one never shown.
- V-Slice songs that change a character and bring the first one back later: that one sings again. A character with a script of their own stood still for the rest of the song.
- Playable characters of V-Slice mods that come with `"unlocked": false` and no way to unlock them show up on Character Select, with their songs, as on V-Slice.
- Texture atlases made with other exporters load: some characters of V-Slice mods weren't there on Character Select.
- V-Slice characters whose script says how they dance (`shouldAlternate`) follow it: one that should only have its idle mixed it with another dance.
- The sound goes on after the headphones are taken off, plugged back in, or another output is picked on Windows (the game was left with no sound until it was opened again).
- The songs keep playing when the game stops for a moment for longer than two seconds, like while a mod loads something big.
- Updated to Lime 8.4.0 and OpenFL 9.5.3.
- The flashing lights' warning is shown the first time the game is opened, after the language and in that language (it never was), and it can be answered with the mouse or a touch.
- A save cut in the middle of being written no longer keeps the game from opening (or loses everything on phones): the last good one is used, and the broken file is kept beside it.
- `modsList.txt`: a file that can't be written no longer keeps the game from opening, and one saved by Notepad or a folder with only its capital letters changed no longer turn a mod back on or list it twice.
- What was changed on the Mods and Options menus is saved when the game is closed there.
- Looking at songs that were never played no longer writes the whole save each time (Psych Freeplay and Story Mode).
- The title screen's random phrases are Psych Engine's original ones again.
- The title screen's texts come with a mod whose `gfDanceTitle.json` has no `bpm`.
- A character that a V-Slice song moves to another layer while hidden is on it when shown: a webcam over the game was behind the player.
- V-Slice modules that go through the open screens in a loop (to find the results screen, for one) froze Freeplay for 5 seconds on every frame. Character Select had the same problem.
- V-Slice mods that hide a side's receptors when the countdown starts, for a middlescroll of their own, keep them hidden. The opponent's faded back in and stayed on the screen.
- With the ratings on the game's camera, the ones still on the screen when you died stayed over the game over.
- Chart Editor, notes that were lost:
  - A chart whose audio wasn't found, or was shorter than it, lost every note and event after the audio as soon as it was opened, and saving wrote it that way. They are kept now, and the editor tells you.
  - Deleting a note and undoing it could give it to the other character. Undoing a move gives back who sings it and its hold too.
  - Notes just pasted, or still being moved, were left out of the autosave, the playtest and the preview.
  - Changing the player, the opponent or the vocals moved the notes you had taken to another section.
  - Opening and saving a chart changed the length of some holds and the time of the notes that were on the wrong section.
- Chart Editor, crashes: a note past the end of the song, redoing after another BPM or another chart, opening the autosave of a chart that was never saved or of a V-Slice song, and a file that isn't a chart given to the V-Slice conversions.
- Chart Editor, the rest: Ctrl+A no longer goes to the previous section, a paste goes under the mouse and is undone once, "Clear" can be undone, a new BPM keeps the holds' steps, going through a BPM field no longer clears the undo history, locked events can't be selected, "Save as..." suggests the chart's name, `notetypes.txt` next to the chart is found on Windows, and exporting to V-Slice writes the difficulties and the charter.
- V-Slice mods' `_append` files change a list instead of making it longer, like V-Slice does: a week had its characters twice.
- Windows: the game keeps going while its window is moved or resized, and fills the window as it grows, at the FPS limit you picked. It stood still with the music playing, and the new part of the window stayed black.
- Windows: the title bar takes its color every time the game opens. Now and then a hidden window of Windows itself got it instead.
- V-Slice songs that make their own camera bops no longer leave the HUD bigger on each one, until only giant notes could be seen. It goes back to its size, as on V-Slice 0.9.
- V-Slice texture atlases: the blurs, glows and color filters of the newer exporter are drawn, and count on a character's size like on V-Slice. Without them the player of some fighting songs stood too far to the left.
- V-Slice's `ScrollSpeed` events change only the side they're for. One meant for the opponent also sped up the player's notes, on any device: some songs had them 1.5 times too fast. They also follow the event's ease and starting speed now.
- V-Slice's `PlayAnimation` events without "force" no longer hold a character in the animation. One that loops kept the player from punching, dodging or being hit for a few seconds.
- Results screen: V-Slice mods can give it their own pictures and colors, and the animations of a player made by a script class with a package show up. The character was missing.
- Weekend 1: skipping the video no longer skips the scene of Darnell and the can that comes after it too, when the key is held for a bit too long or the skip button is touched twice. The same goes for any cutscene that comes right after a video.
- Weekend 1: Pico plays his part of that scene, he gets angry, reloads and shoots the can. He stood still while the can blew up. On 2hot, he is hit by the can when you miss the shot.
- Android: the game covers the whole screen on phones with a camera hole or a notch, instead of leaving a black bar on that side.
- The Square note skin has its own look on pixel songs (Week 6), with the engine's own drawing. A pixel note skin without the picture of its long notes uses the engine's, instead of stopping the song with an error.
- Play as Opponent: V-Slice mods that draw their own note splashes put them on the right side. The ones for Boyfriend's notes came out on the receptors you were playing.
- Play as Opponent: when a song changes to pixel notes halfway and hides the opponent's receptors, the ones you play keep the right size.
- The game no longer closes when a video cutscene is ended right as it begins.
- The Judgement Counter is on the same layer as the Keystrokes: it no longer moves with the HUD's bumps, and stays on the screen when a song hides or moves the HUD.
- V-Slice scripts that write the types of what they make (`new StringMap<String>()`) are read. The whole script was left out with "Unexpected token".
- Character Editor: the Scale and Sing Animation length fields show the character's own values when the editor opens. They always said 1 and 4, so the first click on Scale made the character jump to another size.
- Character Editor: changing the scale no longer puts the animations out of place, and the size and the camera's cross are what the song is going to have. Moving an animation after that saved a wrong offset. V-Slice characters keep their animations too.
- Character Editor: the camera's cross is right on the place the camera looks at. It was 20 pixels away.
- Character Editor: "Add/Update" keeps the animation's place on the list, with everything else it has, and a comma at the end of the indices isn't one more frame. An animation or an image that isn't found is said on the screen, instead of closing the game or taking the character away. Removing every animation closed the game too.
- Character Editor: picking another character, or going back to the song, with unsaved changes asks first. Ctrl + Z no longer puts one character's offsets on another.
- Character Editor: saving with a new name goes on with that character, and keeps the fields of the file the editor doesn't know. Ghosts line up on scaled characters and work on every texture atlas.
- V-Slice mods: songs on the base game's common stages (Weeks 1 to 7 and Weekend 1) play on V-Slice's version of them, with the characters, the camera and the layers where the mod expects. They used the engine's version, where Boyfriend was too low and to the right on Week 4.
- Week 4: the car is in front of Girlfriend and her speakers, like on the original game.
- Editors: with the camera zoomed out or in, dragging with the middle mouse button moves the scene along with the mouse. Number fields accept a comma ("1,15" was read as 115).
- V-Slice mods: a cutscene's video plays from any folder of the mod (0.9 mods keep them in "ui"). It said "Video not found" and skipped it.
- V-Slice mods: the accuracy and the rank their scripts show during a song work. They were always 0% or the lowest rank. The song's total of notes is the whole song's from the start, like on V-Slice, so an accuracy made with it goes up as the notes are hit.
- V-Slice mods: scripts know a video in the middle of the song is playing (`isInCutscene`).
- V-Slice mods: songs start with the camera already on the opponent, and it stays still until the song's first camera event, like on V-Slice. It was seen going there from Girlfriend during the countdown.
- Pictures with the Subtract blend only darken what is under them. That part of the screen was completely black, and what was there came back under the long notes and when the song was paused.

## v1.9

### Main menu

- The main menu has a **new look**: the buttons go around a big disc on the left that turns with the music. Arrow keys, the mouse wheel and dragging a finger turn it. The mouse only highlights a button, and a click opens it.
- Options, Achievements and Close are together on the top right: RIGHT goes to them, LEFT comes back.
- Prefer the old one? Options > More > Themes > **Main Menu Style** > Classic.
- Mods' own buttons, scripts and layouts work on both. The disc is `images/mainmenu/wheel.png`, and scripts reach it as `wheel`.
- The names and versions that mods write on the bottom left corner go one over another, so you can read what is installed. With more than one mod they were all in the same place. The "Friday Night Funkin" line is gone: the V-Slice version is already there.
- The V-Slice Freeplay opens from the main menu with the same fade as the other menus, instead of over a picture of it.

### Themes

- New **Square** note skin: the notes are bars. Options > Visuals > Note Skins.
- New **Themes** page in Options > More, with how the engine looks: Main Menu Style, Freeplay Style (it was in the V-Slice tab), Window Color and Classic BF Skin.
- New background on the menus, drawn by me: Vex, the engine's mascot, on a stage. Wider windows show more of the stage.
- **Menus From**: choose which mod the menus are of, wherever it is on the mods list, or None for the engine's own. First Mod, the one at the top of the list, is how it was and still the default.
- V-Slice mods with a **Freeplay of their own** are on Menus From too, and theirs opens when the menus are of that mod. It opened by itself on the main menu, after closing the engine's Freeplay, with the mod anywhere on the list.
- V-Slice mods with a **title screen or a main menu of their own** follow Menus From as well: with None, or with another mod picked, the engine's stay. What mods only add to them, such as their name on the corner, is still there. With First Mod nothing changes: they open wherever the mod is on the list.
- The **title screen** is changed by one V-Slice mod at a time: with several that put their own logo and characters on it, they were all there, one over the other. It's the mod picked on Menus From, none with None, or the first to change it with First Mod. Its Girlfriend is in front of the logo and of the stage it puts there, as on V-Slice: she was behind it.
- **Window Color** (Windows): the title bar and the edge of the window can be dark, black, red, orange, yellow, green, cyan, blue, purple or pink. Windows 10 only has the dark one.
- **Classic BF Skin**: Boyfriend with his white shirt and red cap in songs, Freeplay, Character Select, the cutscenes and the results screen. Mods with a Boyfriend of their own keep it.

### Loading screen

- V-Slice 0.9's **loading screen**: black, with a character running on the corner over a microphone stand that fills up. Boyfriend, Girlfriend and **Vex**, the engine's new mascot, take turns. It takes the place of the old one.
- Mods can add their own running characters: V-Slice 0.9 mods in `ui/loading/characters`, as on V-Slice, and Psych mods in `images/ui/loading/characters`. A character called `bf`, `gf` or `vex` takes the place of the game's.
- V-Slice songs that ask for a black screen or for the small spinning circle get it.
- Mods with a loading screen of their own keep it.

### Gameplay fixes

- Scripts of V-Slice mods can add another texture atlas to a character's and use its pieces on it (`library.addAtlas()`), as on V-Slice: characters whose mirrored body is on an atlas of its own get it. Animations can be made from a timeline too (`anim.addByTimeline()`): a cutscene that asked for one stopped there, and its song never started.
- V-Slice scripts have the song that was played on the **results screen** (`PlayState.instance.currentSong`, `currentChart`...) when it opens and closes: mods that change that screen or give an achievement there stopped on an error. The album of Freeplay has V-Slice's functions too (`albumRoll.albumData.getAlbumArtAssetKey()`), and so do its songs' capsules (`createWeekTextGraphic()`).
- Scripts of V-Slice mods that read a stage's file get V-Slice's default values for what the file leaves out, and can ask for the texts of the Discord status. Some stopped halfway, and what they add to the song was missing.
- V-Slice characters that only have one of the two dance animations dance with it again after singing, as on V-Slice. They stayed on the pose of their last note.
- When a V-Slice stage has two things with the same name, scripts get the last one, as on V-Slice. They got the first, so something that should appear in the middle of a song never did.
- The V-Slice Freeplay no longer closes the game with mods whose scripts look up things by the song's id.
- Title screens and menus made by V-Slice mods play their own music and move to its beat. Some were silent and still, or stayed black instead of showing the texts of their intro.
- When a script turns off HUD filters, they also stop affecting the layers behind the notes and the long notes. Sustain Wiggle still works independently.
- Touching a Hitbox lane no longer lights up a pixel of the next lane on screens that don't divide evenly.
- V-Slice mods that change a character in the middle of a song leave the new one in the place of the old one, instead of up and to the left on stages that place their characters. A character that is its own spritesheet no longer mixes in frames of another character's, and events made for V-Slice's chart editor no longer report a missing import.
- When two mods have a song by the same name, the V-Slice Freeplay shows a new rank on the song that was played. With a V-Slice mod that puts the list in another order, it was shown on the other mod's song. The rank itself was always saved on the right one.
- Songs with something that moves to the music, such as Nene's speaker or a visualizer from a mod, no longer freeze for a moment on their first notes. It also happened every time the song restarted.
- Animated health icons:
  - Their frames play in the right order when the spritesheet program keeps the names of the pictures (`normal_1`, `normal_2`... `normal_10`).
  - A mod's plain icon is no longer cut up when another mod has an animated one of the same name.
  - They have the right size on the V-Slice Freeplay, Character Select, the online room and the online results, whatever the size of their spritesheet.
  - The Reset Score screen shows their losing look on "Yes".
  - `hasWinningIcon` is only true when they have a `winning` animation.
- Psych songs: a script that holds the camera somewhere as the countdown starts (`Camera Follow Pos` on `onStartCountdown`) keeps it there. It went to whoever sings first and stayed there the whole song, showing past the edge of the background.
- **Combo Stacking** off takes the last rating and numbers away on each hit again. It did nothing on V-Slice songs when any mod turned on had a script about the ratings.
- V-Slice mods: the **keys no longer stop working** in the middle of a song when a mod turns them off until a character's animation ends. Scripts are now told when animations of texture atlas characters end.
- Cameras that a song turns on the beat, pushes a bit to a side or shakes **cover the whole screen**: no black corners or strips. The black bars and cards that a mod keeps right outside of the screen don't show up on the corners, and with Widescreen a turned HUD keeps its sides.
- **Ghost Notes**: the ghost of a character lit by its stage is see-through and fades, instead of being a second, reddish character that vanished at once. Ghosts of animated atlas characters no longer show their pieces through one another.

### V-Slice 0.9 mods

- Support for **V-Slice 0.9 Preview 5** mods has started. Mods made only for the older previews may need an update; 0.8 mods work as before.
- Images and sounds written from the folder of the character, stage, album or sticker pack they belong to are found (`"assetPath": "stalker"`).
- Mods can change the scripts of the game and of other mods instead of replacing them: `_merge` folders with `.hxc` files (`@:merge_combine`, `@:merge_insert`, `@:merge_add`, `@:merge_override`). The `.json` ones work with 0.9's folders too.
- Scripts can run something before and after a function of the game with **`@patch`**: what the functions of the strumline do when a note is hit, held or moved, the music of the menus, and any function a script calls.
- A character whose texture atlas isn't in the mod no longer closes the game: it isn't drawn, and the song goes on.
- V-Slice scripts are told about the steps and beats of the countdown and about the first step of the song. A mod's black intro screen that fades out there stayed for the whole song.
- What a stage script adds to the song's screen while the stage is made goes behind the characters, instead of covering them.
- Health icons that a script takes out and puts back, to have them over its own health bar, stay on the HUD.
- Songs with no opponent (or no player) don't show Boyfriend's health icon in its place.
- Characters don't vanish in the middle of a song when another mod's script sorts what's on the screen: the stage's background went in front of them.
- Stages that put the characters on their places themselves (`character.name`, `character.cornerPosition`) have them there, and not far above.
- `character.anim.curAnim` works on characters made as a texture atlas, so stages that move someone along with their legs don't stop.
- When a mod has two copies of the same script, the one V-Slice goes with is used.
- **Limit V-Slice Modules** keeps out the HUDs that a mod starts on the menus too: the time bar of one was on every other mod's songs. The same goes for V-Slice Scripts on Psych Songs when it's off.
- A song that asks for a stage its mod doesn't have uses the mod's stage with the song's name, when there is one, and `hxc_errors.txt` says so. The background was black and the characters were out of place.
- An import with the wrong folder of a class that scripts have anyway is no longer reported as not supported.
- Dialogues that use a box or a music of the base game show and play them in any mod.
- Songs with **more than one instrumental** ask which one to play when picked on the V-Slice Freeplay (on PC, as on V-Slice). Scripts can start the song over with another one, and add options of their own to the pause menu.
- Scripts can move songs to another place of the V-Slice Freeplay, change songs that are still out of sight, and give the difficulty dots other colors. Songs know the week they're from, and the name a week gives itself for Freeplay is shown under them.
- Songs without a girlfriend or an opponent no longer stop scripts that keep track of the characters. Script functions brought by `using` that find nothing give `null` instead of an error.
- The bars on the pixel Nene's speaker show up.
- Songs of V-Slice mods whose scripts choose the game over's sounds on every frame are much lighter: with several mods on, the engine spent up to 26 ms of each frame looking for those files, and now it looks once.
- What scripts ask for over and over (an image or a sound no mod has, the lists of weeks, stages and characters, the stage's things) is looked for in the mods' folders once instead of each time, which took up to 30 ms with many mods on. Options a script sets to what they already are don't write the save anymore.
- Title screens of V-Slice mods show whole with the Shaders option off: the mod's logo came with Girlfriend instead of the mod's own characters.
- **Girlfriend and Nene react to your combo** on V-Slice songs, as on V-Slice: they cheer at a combo of 50 (and at the other numbers a character has an animation for) and are sad when a big one is lost. Their animations were there and nothing played them. A "sad" animation that V-Slice never plays, left on a mod's Girlfriend, isn't played on a miss anymore: one of them jumped to the middle of the screen.
- The instrumentals to pick on the V-Slice Freeplay are the ones the song's script allows: Pico's shows up once his mix of the song is beaten.
- V-Slice mods with a **screen of their own before the song** (to pick a character) no longer freeze on it: no key did anything. The character's icon shows up there, and the background covers the whole screen.
- A V-Slice mod's own Freeplay DJ no longer ends up higher after coming back from Character Select.
- Characters that a V-Slice mod unlocks as you play (after beating a song, for example) appear on Character Select. The ones still locked by the mod no longer appear before their time.
- **Unlocking a character** is shown as on V-Slice: Boyfriend's turntable lights up on Freeplay in front of a "NEW UNLOCK!" card, the padlock opens there, and the Story Menu tells who it was after a week. It's for characters unlocked by playing; the ones a mod comes with are just there.
- The locked character on Character Select has its static sound, as on V-Slice.
- Scripts of V-Slice mods that arrange Freeplay's difficulties (pages of dots, names with an image of another height) work: they gave an error each time Freeplay opened.
- Questions and notices that a script opens over the V-Slice Freeplay when a song is picked show their text and can be answered. They stopped halfway, and no key worked on them.
- Scripts that open a menu of their own over the V-Slice Freeplay work: they can hold its keys (`uiStateMachine`), and read its style and the album and instrumental of each version of a song. Songs they put together from their files keep the version asked for, and `FunkinSound.playMusic` plays previews of songs.
- Mods that look for songs repeated in other mods no longer stop with an error.
- Lists made in a script from the keys and values of a map (`[for (key => value in map) key]`) come out right.
- Stage scripts that put the camera on a spot of their own (`resetCamera()`, as in Blazin') keep it there. It went to the opponent, and the characters could be out of the screen for the whole song.
- Scripts made for V-Slice 0.8 that write a library after the name of a spritesheet (`loadSparrow('sheet', 'shared')`) no longer stop with an error.
- Songs on a base game stage can reach its things by the names V-Slice gives them (`getNamedProp('evilTree')`).
- The camera stays where a song's opening scene left it during the countdown. It went to who sings first when the chart starts with a camera event.
- A mod's mix of a song from another mod only shows up on Freeplay when that other mod is installed, like on V-Slice.
- **Touch controls (Arrows):** the arrows' touch areas are V-Slice's: one finger between two arrows presses both, and touching below the arrows, down to the end of the screen, counts too.
- **Middlescroll:** songs whose scripts move the strumlines no longer take your notes off the screen. What the option already moved isn't moved again: your notes stay in the middle when a script swaps the sides or centers them, small shakes are kept, and what leaves the screen on purpose still does. When a script changes the opponent's note style in the middle of a song, their new receptors stay at the sides instead of under yours.
- **Middlescroll:** small receptors that a V-Slice mod adds for its extra characters now stay together under each side, where V-Slice has them. They were spread out over each other. They also stay lit for the whole of a long note.
- Restarting a song no longer stays on a black screen forever when a V-Slice mod reloads the screen at that moment (`FlxG.resetState()` in `onSongRetry`).
- V-Slice stage scripts that write `game = PlayState.instance` without declaring `game` no longer stop there with "Invalid field:game".
- **Game over:** the camera goes where the character's file says, with its zoom (`death`), starting from where it was. Characters with big sprites could be out of the screen, which was all black. Timers a script starts when the player dies are no longer cut.

### Online multiplayer

- Songs with the same title now show their mod folders. Both players load the selected folder and difficulty. The host also sends the V-Slice variation to compatible clients.
- Cancelling a draw now stops its timer and discards pending file comparisons. The room reuses its song list until the installed mods change.
- Hits and misses on extra keys now reach the other player in charts with more than four lanes per side.
- Sending a mod or a skin no longer freezes the game of the one who sends it on a slow connection: everything is written away from the game, and the match's messages and the chat go before the files.
- Mod offers say how many files are new, replaced or taken out and how many are scripts, with a list of them. A mod can be taken **without its scripts**, and the other player is told. Decline, See files, Without scripts and Accept work by touch, mouse, keyboard and controller, and nothing is accepted by default.
- Programs (`.exe`, `.dll`, `.bat`...) are never sent nor kept. The free space is checked before a mod is accepted, and file counts and sizes before it's installed.
- If a mod update fails, the original files are put back, also when the game was closed in the middle of it (the next time it opens).
- A connection the other player is no longer on (a phone that lost its signal) is seen as lost after 40 seconds. Before, the game waited forever.
- "Waiting for the other player to load..." can be left with BACK (the pause button on phones), and a song the other player no longer waits for sends both back to the room.
- If the connection falls while the song loads, it's played alone, the player is told, and their own settings come back afterwards.
- What was still on its way from a round that was called off is no longer taken for the next one's. Cancelling a connection and trying again at once no longer breaks the new try.
- If the other player died or finished the song right before a pause, that is no longer forgotten when the song goes on.

### Custom menus

- **Menu Layout** editor (7 on the main menu): move, resize, turn or hide the things of a menu with the mouse. It saves a small file in your mod, and no script is needed. PAGE UP and PAGE DOWN go through the menus. The lists of songs, weeks, credits and achievements move as one piece and keep scrolling. So does the main menu's disc: drag it and its buttons go with it, or drag one button to change its place around it.
- Mods can replace more menus with their own: Achievements, Gallery, Character Select, Online and the results screen.
- Scripts can change what opens over a screen or a song, like the pause menu (`states/PauseSubState.hx`) and the options (`states/OptionsMenu.hx`).
- **F4**, or holding the back button on a phone, opens the main menu without mods. Before, a mod with a main menu of its own and no Mods button couldn't be turned off from the game.
- **F5** on a menu reads its files again, so changes show without closing the game.
- A mod with `runsGlobally` can open screens of its own (`switchState('ExtrasState')`) from any place of the mods list, with its own pictures and sounds.
- When a custom menu fails, the error is now shown on the menu that opens in its place. `switchState()` also tells the real error of a file.
- Custom menus receive the values given to `switchState()`, and `onStepHit` and `onBeatHit` follow the music on them.
- A custom V-Slice Freeplay is no longer skipped when coming back from a song. A custom options screen now opens from the main menu too.
- `states/ResultsState.hx` now runs on the results screen, as the guide says.

### Gameplay options

- **Break Timer:** new bar, drawn by me, with the seconds beside it. It empties to the left. The pictures are `images/InGameSprites/restBar` (the frame) and `restBarFill`.
- Notes Direction previews Upscroll and Downscroll with your note skin and colors. The preview fits beside the translated option labels. Notes pass over the receptors, which keep their size during the hit animation.

### Graphics options

- New **VSync** option on Windows (Off, On, Adaptive): no lines cutting the image, and even movement. Off by default.
- **Video cutscenes are lighter**, mostly on phones. The graphics card does the colors of the video instead of the processor, the stage hidden behind it isn't drawn, and the game doesn't go past 60 FPS while there's only a video to see.
- New **Hardware Videos** option on Android (Mobile Options), off by default: the phone's video chip reads the videos, for less heat and battery. Turn it off if a video stays black or has wrong colors.
- **Low Quality** now works on the base game's V-Slice stages, where it did nothing. Crowds, lights, smoke and other details aren't loaded or drawn: 49 MB less of images on the limo.
- **Anti-Aliasing** turned off is now off for everything, including what mods' scripts smooth by themselves.
- **Framerate** goes down to 30, for weak phones and computers.
- Resetting an option that's a list gives the value the game starts with. Before, it took the first of the list: Pause Music went silent, and Render Resolution on phones went to the heaviest one.
- The Graphics tab opens sooner: it loaded a hidden Boyfriend every time.

### Extra characters

- Each one can have **vocals of its own**: put `Voices-Extra1.ogg` (or `Voices-` and the character's tag) in the song's folder. It plays in the song, in the chart editor and when listening on Freeplay.
- With the waveform on, the chart editor shows it on the character's own columns. The Charting tab has a volume for the extra vocals.
- Scripts can change its volume: `setProperty('extra1Vocals.volume', 0)`.
- Fixed in the chart editor: the left half of a waveform wasn't drawn, and the test play (F12) with another playback rate kept the instrumental at the normal speed.

### Widescreen

- What mods make the size of the screen (vignettes, flashes, black bars, shader effects, pictures) now covers the whole window during songs, with no change to the mods. Before, the sides were left uncovered. Scripts still see a 1280×720 screen.
- Videos that cover the screen keep their shape, with black on the sides instead of the stage.
- Things fixed to the screen on the stage's camera (scroll factor 0), including 3D scenes, are no longer drawn too far to the left.
- The pause menu and the HUD's fades darken the sides as much as the middle.
- The Song Credits cards come in from the edge of the window and stop there, instead of being cut where the 1280×720 screen ends. They follow the window when it's resized.
- With Sustain Wiggle on, what's behind the notes on the HUD (vignettes, bars, Lane Underlay) is no longer cut on the sides.
- The title screen background now fills wide windows. The opening credits cover both edges even when the window is resized.
- Resizing the window with Sharpness enabled no longer cuts off the right side of Freeplay when the mouse moves.
- Fixed a thin line where the menu background met the sides of a wide window or the bottom of a taller one.
- Both Freeplay layouts, Character Select and Options now draw across the full width from the first frame.

### Character Select

- **The mouse picks characters**: point at an icon to go to it and click to confirm. The wheel, or a click on the icons at the edge, changes the page, and the right button goes back. Scripts can turn it off with `allowMouse`.
- On phones, touching an icon goes to it, and touching it again (or touching the character) confirms, like on V-Slice. Before, a touch anywhere confirmed the character that was already selected. A touch after confirming takes it back.
- On PC, going over a padlock for the first time no longer stops the game for a moment.
- **More than nine characters**, like V-Slice 0.9: when they don't fit on the grid it gets more pages. Going down from the last row (or swiping on a phone) scrolls to the next one, and its first icons are seen fading at the edge. Before, characters past the ninth didn't show up.
- The Character Select editor places characters on any page (place 9 is the first of page 2), and a new one gets the next free place.
- Switching characters briefly pixelates the name card. The selected pixel icon now uses V-Slice's white outline and offset black shadow, including during animated frames.

### Dialogue, Dialogue Portrait and Note Splash editors

- The three have lists of mods and files at the top, and **Save** (CTRL+S) writes straight into the mod. Everything can be undone (CTRL+Z), leaving or opening another file with unsaved changes asks first, and a **File** tab tells what is missing.
- Dialogue: characters, expressions and sounds are picked from lists, lines can be copied and moved, and **Play from this line** shows the dialogue as the game does.
- Dialogue Portrait: images and animations are picked from lists. A character with no expressions no longer closes the game.
- Note Splash: the picked animation stays still over its arrow and can be dragged. **Make the animations from the image** does them all at once, and splashes with only a `.txt` (Psych 0.7) open directly.
- Fixed in Note Splash: the last frame of a list of frames was lost, a new image took the size of the one before, moving one splash could move all of them, and the volume keys you chose were replaced when leaving.
- In songs, incomplete dialogue and splash files (an empty line, a missing image, no FPS or offsets) no longer close or freeze the game.

### Character Select editor

- New characters: **New...** makes a player that's empty, a copy of another one, or made from a Psych character (its image and animations, with a pixel icon from its health icon). **Save** puts every file in the mod you pick, a Psych mod included, and asks first. Made from a Psych character with no mod picked, it goes to the mod that character is in.
- **Flip X** and **Flip Y** for each spritesheet animation. One taken out and picked again no longer faces the other way.
- Changing an animation's prefix, FPS or loop leaves the editor on that animation and plays it. It jumped back to `idle`, and the next change went to the wrong one.
- Spritesheets (an image with its .xml) for the player, its girlfriend and its Freeplay DJ, saved in V-Slice 0.9's format so they work there too. Each animation's prefix is picked from a list of the .xml, with its FPS, loop, frames and offsets (I/J/K/L move it). Old files with Vortex's own spritesheet are converted when saved.
- The DJ tab has the **card behind the DJ**: the three texts show up now (they were asked for, and only Boyfriend had them), with colors for the card, its bar and the texts, or an image. The preview shows it. It's only for Vortex: on V-Slice a card like that is a script.
- **Copy at this size** makes a copy of a spritesheet at the size it's shown at, because V-Slice has no size for it.
- The Icon tab also takes the player's name card (its name at the top of Character Select), saved where V-Slice looks for it. Animations made from a Psych character keep their offsets, and dragging with the mouse only moves the character when it's grabbed.
- A **Merge** tab gives a player that's already there (Boyfriend, Pico...) more characters and songs, a new name or a new place, with a `_merge` file like V-Slice mods have. Psych mods can do this too.
- A **Check** tab shows what works and what's missing on Vortex, V-Slice 0.8 and V-Slice 0.9. **F1** explains the open tab.
- The Player tab shows which character plays the songs that aren't the player's own, lets you pick another one, and can save a V-Slice copy of that Psych character.

### Playable characters

- Psych mods can have their own players: `data/players/ID.json`, plus `data/vortex/players/ID.json` for what only Vortex reads (the character that plays the songs, the size of the spritesheets on Character Select and the card behind the Freeplay DJ).
- The V-Slice Freeplay shows V-Slice 0.9 DJs made as spritesheets. Character Select spritesheets use the offsets and loop of each animation, as on V-Slice 0.9. Name cards in V-Slice 0.9's folder (`images/ui/character-select/characters`) are shown too.

### V-Slice Freeplay

- Changing difficulty keeps the selected song's animated icon working even when the list changes length or order.
- Freeplay reuses song data and spends less CPU time running scripts that scan large song lists every frame.
- Fixed a crash when scripts drew overlays on the Freeplay camera. Scripts can also replace a song's pixel icon before it scrolls into view.
- Selecting a difficulty in search now lets scripts update the correct song list while the search window closes.
- Mods can customize what happens when you confirm a song. Locked mixes stay locked after scrolling, filtering or changing difficulty, and mods can exclude them from Random.
- A custom lock icon now stays in place of the song icon when you scroll away and back.
- Freeplay sends opening and closing events to the main menu scripts that need them. Mods that set a starting character can now keep your Character Select choice when you return to Freeplay.

### Freeplay albums for Psych mods

- Psych songs can have an album cover and difficulty stars on the V-Slice Freeplay, without making a V-Slice mod: a `data/ui/freeplay/songs.json` with each song's album and stars, and the cover at `images/freeplay/albumRoll/NAME.png`. An album file and a title are optional, and a title can be a plain picture. The mod template explains it in `data/ui/freeplay/readme.txt`.

### Freeplay search

- Both Freeplay menus have a search: press G, or click the "Search" button (next to "Tutorial" on the V-Slice one, in the top left corner on the classic one; a "Search" key on phones). Type part of a song's name (or of its mod's) and the songs that have it show up, each with all of its difficulties (a song and its Erect mix share one line). UP/DOWN pick a song, LEFT/RIGHT a difficulty, and ENTER (or a click on a difficulty) takes the menu to it, ready to play. On the V-Slice Freeplay the letters go back to "ALL" when the one picked doesn't show the song.
- It has the engine's own look, like the options menu, and filters: TAB goes to them (or click them). Engine (Psych or V-Slice), difficulty, length (under 2 minutes, 2 to 3, 3 to 5, over 5), mod, played or not (and favorites on the V-Slice Freeplay), and the order: the menu's, by name, length, BPM or best score. DELETE clears them, and they stay as they were the next time.
- Each song shows its engine, mod, length and BPM, and on the right its week and the best score and rank of each difficulty.
- It opens right away even with hundreds of songs: the lengths are read from the songs' files a little at a time, without loading their audio.
- The Freeplay tutorials have a step about it.

### Simulate Scripts

- New toggle on **Skip Time**, in the pause menu of the Chart Editor's playtest and of Practice Mode: press CTRL (or ALT, X on a controller, or tap it) to turn **Simulate Scripts** on. Instead of jumping to the time you picked, the game plays the song hidden, in a few seconds, up to it: the steps and beats scripts wait for, their sprites, tweens, timers, sounds and videos, the chart's events and the notes are all done by then. Going back in time works too. Press BACK while it runs to play from where it got to.
- Scripts can start it with `game.simulateTo(milliseconds)`.

### Resume Countdown

- New option in Options → Vortex Engine: **Resume Countdown** counts "3, 2, 1, GO!" at the song's tempo before the song goes on after a pause. Press BACK while it counts to return to the pause menu. Off by default.

### Judgement Counter

- New option in Options → Vortex Engine: **Judgement Counter** shows how many Sicks, Goods, Bads and Shits you got so far, and your misses, on the left or the right of the screen during songs. Scripts can hide or move it (`judgementCounter`).

### Chart Editor

- **Preview as Opponent**: File → "Preview as Opponent" (or Shift + F12) tests the chart from the opponent's side. You play the opponent's notes, and the player's play by themselves, so a chart meant to be played from either side can be tested on both.
- The F1 help is now split by what each shortcut is for (moving around, playing, notes, selecting and editing), in two columns, with the shortcuts that were missing (Home, End, Ctrl + 0, Ctrl + Click, Delete) added.

### Extra characters

- Where an extra character stands is now set in the Stage Editor's Extras tab: position, camera and "Behind the main character". The Chart Editor keeps who it is, its strumline and its sections, and "Place it in the Stage Editor" opens the song's stage with it picked. Leaving goes back to the chart.
- The Stage Editor lists the open chart's extra characters, so their tags no longer have to be typed, and shows each one where the song puts it, behind or in front of the main character. Charts with offsets of their own keep them.

### Stage Editor

- **Save** (or Ctrl + S) writes straight to the mod's stage file, and shows a * while there are changes that weren't saved. **Save As** (Ctrl + Shift + S) asks for another file. The game's own stages always ask where to save.
- Ctrl + Z and Ctrl + Y undo and redo everything: moves, numbers, colors, animations, new and deleted objects, their order and extra characters' places.
- The selected object's or character's X and Y are now boxes at the top that can be typed in. The arrow keys keep moving it while they're held.
- New shortcuts: Delete, Ctrl + D (duplicate), Page Up/Page Down (order) and H (hide an object while working on what's behind it).
- On the Extras tab, the mouse and the arrow keys move the extra character. Opened from a chart, the editor shows the song's own characters.
- Squares can be smaller than 50 pixels, and scroll factors and angles can be negative.
- Fixed: Duplicate squashed the original object, deleting and then undoing crashed the editor, and two objects with the same name crashed it when it opened.
- Fixed: with more objects than fit on the list, a click could select a different one, and clicking a button also selected the object under it.
- Fixed: saving threw away what the editor doesn't know about (`danceEvery`, objects from other engines), and an object with a missing image disappeared from the file.
- Fixed: changing the image of an animated object lost its animations, and editing one moved it to the end of the list.
- Fixed: the green rectangle of the selected object was out of place when the object had a scale.
- Changing the stage, Reload and Load Template now ask first when there are unsaved changes, and ESC closes the open window or the help before leaving.
- Stage objects set to show only in Story Mode or only in Freeplay now follow that.

### Week Editor

- Mod and week lists at the top: no more looking for the file in a window. **Up** and **Down** change the week's place on the menus (`weekList.txt`).
- **Save** (or Ctrl + S) writes straight to the mod and shows a * while there are changes that weren't saved. A new name makes a new file, and replacing another week asks first. The game's own weeks always ask where to save.
- Ctrl + Z and Ctrl + Y undo and redo everything, on both screens of the editor.
- Characters, backgrounds and the week that unlocks this one are picked from lists. The difficulties are shown under the title, and the options no longer cover the characters.
- New **Check** tab: says what is missing (a chart, the song's audio, a picture, an icon), and warns when the game already has a week with that name or when a week can never be unlocked.
- On the Freeplay screen, songs can be added, removed, moved, renamed and picked with the mouse. "Color from Icon" picks the background's color, and Paste Color also takes colors like `#9271FD`.
- Fixed: adding a song before the others gave each song the icon and color of another one.
- Fixed: icon and color changes left without asking to save, and a file that isn't a week, or has something missing, could crash the editor.
- Fixed: a new week was called `week1`, a name the game already has, so the mod's week never showed up.
- A week file with a mistake in it now only leaves that week out, instead of stopping Story Mode and Freeplay.
- Both screens have a tutorial.

### Song credits

- The Song Credits Card only shows the composer's and charter's cards when the song says who they are. A value of "Unknown" or an empty one leaves that card out, and the next card moves up into its place.

### Tutorials

- The tutorials were brought up to date with what's new. The Chart Editor's explains the chart view (zoom and moving it), "Arrows per side" and every option of the Extras tab, with a step about extra characters' own strumlines. On a song with no extra characters, those steps fill the Extras tab with an example character so every option can be seen (nothing is added to the chart). The Character Editor's shows the list of characters, the Stage Editor's its Extras tab and the Character Select editor's the Icon tab. The ones of the main menu, both Freeplays, the options and Online have the buttons, keys and ways to connect added since they were written.

### Custom menus

- A main menu script can turn a button off: `freeplay.active = false;`. The button is hidden, can't be picked with the keys, the mouse or a touch, and the list closes up without it, so going down from Story Mode goes straight to the next button. The buttons in the corners work the same way (`options`, `achievements`, `close`), and `true` turns a button back on. Useful for a mod that leaves out a menu or a feature.

### Crash screen

- The crash screen shows new Boyfriend artwork beside the error details. If the artwork is unavailable, the report uses the full width.

### Performance

- Atlas effects, ghost images and 3D snapshots can use GPU textures directly without first allocating blank images in RAM.
- Custom blends reuse camera data and skip redundant clears of empty backgrounds. Flat 2D passes no longer reserve depth and stencil buffers up front.
- Long notes skip repeated clipping when the visible part stays the same. Scripted changes to a note's clip still take effect.
- Hitbox borders now share one texture across all lanes. The note cameras reuse their lists and only copy HUD filters when they change.
- Compatible 3D sprites and model faces can draw together, keeping their individual colors, opacity and drawing order.
- The game takes less space, on phones and PC: songs that had far more quality than needed were saved again at about 190 kbps, and pictures are packed better with the same pixels.
- **Songs with animated characters or props that use color effects, glows or masks are much lighter**, above all on phones, where a single one of them could slow the whole song down. Texture atlases do these effects on the graphics card now. Before, each new picture of the animation was brought back to the processor and sent again.
- **Sprites nobody can see are no longer drawn all the time**: mods (and the characters a song changes to later) are kept with an alpha of 0.00001 to load their images early, and were drawn whole on every frame. Now they're drawn only the first times. The limit is so low that what it skips can't change a single pixel, and soft gradients and vignettes are never touched.
- **Images that a script only shows in the middle of a song** are read on the loading screen from the second time the song is opened, instead of stopping the song when they come up. The engine remembers them for each song, for V-Slice and Psych mods.
- What a song's or a stage's `preload` list asks for stays in memory until the song ends. Images nothing used right at the start were let go and read again in the middle of the song.
- V-Slice scripts run faster: reading and changing what they use most takes 20 to 45% less time.
- The **main menu and Freeplay open much faster with many mods**, above all on phones, where they could stand still for many seconds. Each picture was looked for in every folder of every mod, again and again. Now the folders are remembered while a screen opens, which helps every menu and the start of songs too.
- GPU Caching now also covers texture atlases, which are often a mod's largest images. On a base game song with five of them, that's 49 MB less RAM.
- V-Slice songs read the built-in script files and font names during loading. Retries reuse the script text, and changing screens reuses the built-in asset index. External mod scripts still load from disk.
- Scripts that make a shader again on every frame take much less time. What shaders with the same code share is worked out once, and no internal errors are thrown for each one: about 20 microseconds per shader instead of 175 on a computer. Each shader keeps its own colors and images. It helps V-Slice, Lua and HScript mods without changing them.
- With the Shaders option off, the shaders scripts make are no longer compiled while the song loads.
- Songs open faster: the extra atlases and spritesheets of V-Slice characters (Boyfriend's deaths, for example) are loaded with the rest on the loading screen, as V-Slice 0.9 does, and the scripts of the game's own V-Slice content are found without going through all of its folders. Bopeebo took 370 ms to make instead of 470 on a computer.
- V-Slice "ScrollVelocity" events no longer bring the notes in far earlier than needed when both sides (or several columns) slow down: each side looks as far ahead as its own slowest lane, as on V-Slice 0.9. Two sides at half speed brought them in 7.5 seconds early instead of 4.
- The break timer no longer looks through every opponent note of a long solo on every frame to find your next note.
- The Gallery decodes each picture once, on a single thread, and only keeps the pixels of the pictures next to the one shown. Going through many pictures quickly could decode one twice and keep the pixels of the ones passed by (8 MB for a 1920x1080 picture).

### Source code

- 21 small files of `source/` were moved into the file of the class that uses them, or into the file V-Slice keeps them in (`CountdownStep` in `Countdown.hx`, `ButtonStyle` in `Prompt.hx`...). Their names don't change: scripts find them as before, by `package.Type` or `package.File.Type`. The scripts' stand-ins (`StringTools`, `BlendMode`, `FlxTweenType`, `haxe.Json`...) are in `hxc/ScriptStandIns.hx`.

### Fixes

- Sprites that V-Slice scripts make are smoothed unless the script says otherwise, as on V-Slice. They were drawn with hard edges.
- With GPU Caching on, or Texture Quality on Half, images that scripts blur, cut, copy, stamp on or recolor no longer disappear or stay the same. Their pixels are read again from the file when a script needs them.
- The window keeps the size you gave it when a song ends. Some mods put it back to 1280×720 after every song, including songs of other mods. They can still change it during a song.
- A script that only changed the window's title no longer brings back the window's old size at the end of the song.
- On phones, images sent to the graphics card again after leaving and returning to the game no longer have red and blue swapped.
- Compiled V-Slice scripts (`.cppia`) with platform variants (`.windows`, `.desktop`, `.android`, `.mobile`...) load only the one made for this platform, as on V-Slice 0.9. Before, every variant loaded together.
- Compiled V-Slice scripts made with the V-Slice 0.9 Preview 5 kit now link when they call functions whose number of arguments changed in it (scoring, note styles, sprites with `modId`, waveforms, saving JSON...). Scripts made for 0.8 still link too.
- A compiled V-Slice script that changed on disk is linked again the next time scripts load, and so are the scripts that use it. One that failed is tried again once it's fixed, without restarting the game. A script made for another script version, or two scripts with the same class, are reported in `hxc_errors.txt`.
- V-Slice 0.9 queues of cutscenes tell scripts when they start, go to the next cutscene and end (`onCutsceneQueueStart`, `onCutsceneQueueCycled`, `onCutsceneQueueEnd`), and a script can cancel each of them, as on V-Slice 0.9.
- V-Slice 0.9 scripts can turn pausing off (`gameplayState.allowPause`), as the base game's Senpai and Thorns do in their cutscenes. A cutscene played the old way isn't paused unless the script asks for it (`forceCutscenePausing`).
- V-Slice 0.9 note styles answer what scripts ask about them (`isNotePixel()`, `getSplashAlpha()`, `getSplashBlendMode()`, `getHoldCoverScale()`...), with the values of the style they're based on when they don't have one.
- V-Slice 0.9 touch hints can follow a whole strumline (`hint.follow(strumline)`), standing over the lane of their direction.
- V-Slice beat and step events are called `SONG_BEAT_HIT` and `SONG_STEP_HIT`, as on V-Slice. Scripts that checked the event's name never saw them.
- A V-Slice game over music with a starting part (`gameOverStart` plus the suffix, or 0.9's `-start`) plays it once before the loop, as on V-Slice.
- V-Slice scripts that send the player to the game over themselves (`moveToGameOver()`, a stage's hazard) now do it. It only worked with "instakill on miss".
- Saving a V-Slice stage with a list left empty by a script no longer fails.
- V-Slice 0.9 compiled scripts whose classes extend the game's (song events, voices, difficulties) with 0.9's arguments now load.
- V-Slice 0.9 dialogue events made by a script keep "typing" and "cancelable" in 0.9's order. Scripts of 0.8 mods keep the old one.
- V-Slice characters that mix a texture atlas with spritesheets ("multianimateatlas") play their spritesheet animations. Before, they only had the atlas ones and could stay stuck on them. They also draw faster while on the spritesheet.
- Picking something on an editor's list that sits over a text or number box no longer crashes the game when the editor changes screen (the Character Select editor's player list).
- Saving a V-Slice chart while another mod changes its files (`_merge`) only writes your change. The other mod's additions were written into the chart and added again on top the next time it loaded. An edit that can't be told apart from theirs is not saved, with a message, and the files stay as they were.
- A V-Slice chart and its metadata are saved together or not at all: if the second file can't be written, the first one gets back what it had. Quick-saving a Psych chart can no longer leave it half written.
- A script that removes the note coming in (`onSpawnNote`) from the notes still to come no longer makes the song's last note disappear. A null left on that list by a script no longer stops the notes or crashes the break timer.
- A song whose loading screen gave up waiting for a slow load no longer has that load start again in the background while it plays, or mix its files into the next song's.
- Cancelling a file window in the editors calls what was set for cancelling. It called the error one, which crashed when there was none.
- V-Slice's `makeSolidColor()` makes a 2x2 graphic, as V-Slice does. Scripts that change the scale of these sprites themselves, like cinematic bars, got half the size.
- V-Slice song events whose Open/Close choice is `true`/`false` and read by their script as a number now close again, as on V-Slice. A camera panel that slides in to show the opponent stayed on screen until the end of the song.
- A V-Slice script variable declared as a Map and started empty (`var list:Map<String, Int> = [];`) is an empty map, as on V-Slice. It was an empty list, and the script stopped with an error the first time it used `set`: a stage that adds reflections of its characters broke when it loaded.
- V-Slice songs whose script replaces the countdown with its own and starts the song itself no longer stay stuck before the first note, with no music and no pause.
- A health icon that a V-Slice script gives another animated picture now plays its animations. It showed the first frame of the whole spritesheet, often another character's.
- When a V-Slice script changes the health bar, the bar goes where V-Slice has it (7 pixels lower), so frames made by mods fit around it. Colors with transparency are no longer painted solid.
- V-Slice characters whose script has its own idle animations play one as soon as the song is made, not from the first beat. Scripts that check the current animation got an error until then.
- A Psych script that empties a receptor's texture before giving it a picture of its own no longer gets an error.
- V-Slice mods made for 0.9 can play a sound by its full path turned into text (`Paths.sound('gameplay/stages/x/sounds/y').toString()`), which played nothing. Sounds in a song's folder and sounds from another enabled mod are found too.
- V-Slice characters sing a note while their script is handling the hit, as in V-Slice. An animation a script picks for a single note now shows up, and one it plays right after the note is no longer replaced. Misses work the same way.
- The pause music and the Game Over sounds that a V-Slice 0.9 mod has for a suffix now play, including when a compiled script sets the suffix. Each playable character's own Game Over folder is used.
- With Bot Play, notes that a V-Slice script makes the player miss on purpose now show the miss. They cost no health, score or combo.
- Compiled V-Slice scripts now recognize the same character when comparing a sprite in a group with the result of a character lookup.
- Fixed the health bar getting stuck halfway when a V-Slice script reverses its fill direction, and the score running off-screen when a script moves it under the bar.
- Fixed V-Slice cutscenes leaving characters and script-created scenery visible when a mod hides the stage through `stage.group.members`.
- V-Slice scripts that resize a strumline in the middle of a song (`strumlineScale`) now resize its receptors and notes. Scripts with a strumline of their own can resize its long notes too, and a resized note stays on its receptor. The touch layout keeps its own size.
- Visualizers that V-Slice scripts draw inside a character's animation, such as the bars on a speaker, now appear with GPU Caching enabled.
- V-Slice characters whose script turns off `updateHitbox()` now have the size V-Slice gives them. The camera looks at the right spot on them and no longer shows the area below the stage.
- Health icons follow the health bar when a V-Slice script moves it, and icons given a picture of another size are placed by that size.
- Receptors in V-Slice songs now start at V-Slice's own position, 45 pixels further left. Songs that move one side no longer put it over the other. Middlescroll, the touch layout and Psych songs are unchanged.
- A V-Slice script's audio visualizer no longer causes an error at the very end of the song.
- With Middlescroll, opponent receptors that a V-Slice script fades in again keep their transparency.
- Animations that a V-Slice script adds to a texture atlas now play at the speed it gives them. A cutscene made for 20 frames per second ran 3 seconds early at the atlas' own 24. Atlases also answer `hasAnimation()` and `getCurrentAnimation()`, so a talking character made of an atlas moves its mouth, and an animation named like the atlas' file no longer plays the whole timeline.
- V-Slice menu scripts that start a week by themselves can name it, its title and its difficulty (`PlayStatePlaylist.campaignId`). The songs' scripts look for that name, and the week opens with the difficulty picked on the menu.
- During a song, V-Slice scripts see only the songs that come after it in `PlayStatePlaylist.playlistSongIds`, like on V-Slice. Scripts can tell the last song of a week, and a week whose script picks its next song at the end goes on with it instead of ending.
- V-Slice scripts can ask for a mod's font by the name inside it (`setFormat('Font Name', 25)`), as on V-Slice. Those texts showed the system's font.
- Story menus of V-Slice mods that read `StoryMenuState.rememberedDifficulty` no longer stop with an error before a difficulty is picked.
- Songs whose script destroys a tween when it ends (`twn.destroy()` in its own `onComplete`) no longer crash with "Null Object Reference" on the next note hit. The destroyed tween stayed in Flixel's list, and the game stopped when it looked there for the tweens of the rating.
- Extra strumlines added by V-Slice scripts now display their own receptors, notes and holds. Scripts can move them and trigger hits independently of the two main sides.
- Fixed character placement and camera movement when an untyped V-Slice helper uses a single comparison to check whether a character exists.
- Starting a song no longer sends an extra update to V-Slice modules that still reference a closed menu.
- V-Slice mods can now style the song, artist, difficulty, death count and practice mode labels on the pause screen.
- V-Slice camera events now respect custom character focus points set by scripts, including when a character moves.
- V-Slice stages can now adjust scenery in `draw()` as the camera moves. This fixes missing floors, ceilings and walls in stages that use perspective.
- Story Mode scripts can read custom player lists, change week titles and props, and choose a different mix when you confirm a week.
- Dialogue scripts can change whether a character's atlas animation loops. Late calls to a closed dialogue no longer try to update its destroyed sprite group.
- Scripted bitmap text can load font files from a mod and uses a default font if the image or font data is missing.
- On Windows, switching from a maximized window to fullscreen during a song now keeps the results screen in fullscreen.
- Fixed a V-Slice script parsing error when a call ending with a block callback has no trailing semicolon. It could also show up on the results screen.
- V-Slice scripts can play the main atlas animation at its original frame rate, capture frames and replace symbol timelines. Character scripts can draw audio visualizers with streamed songs.
- Replacing a V-Slice strumline from a script now keeps the chart's notes and receptors on the correct side.
- Character Select scripts can now read, play and loop the current Girlfriend's atlas animations through `gfChill.anim`.
- Scaled character animations on the results screen keep their position when other sprites load or update. Rotated and skewed groups now use the same bounds as V-Slice.
- V-Slice scripts that move incoming notes now start from the correct lane, including the touch layout.
- With the touch HUD enabled on PC, V-Slice mods now use their touch positions and input for extra notes. Desktop menus still keep their keyboard options.
- V-Slice scripts that place notes and holds from a receptor's left edge now get the original layout width on touch screens, keeping them aligned with the arrows.
- HScript releases one-shot Flixel signal listeners after they run and removes pending listeners when the script closes.
- V-Slice scripts can change the symbols of a texture atlas character, like V-Slice 0.8's: `anim.hasAnimateAtlas`, `getSymbolElements` (hide or move them) and `replaceSymbolGraphic` (a mod's stage puts its own speaker under GF)
- On phones, a mod's own fonts are used: they weren't found, and their texts had the phone's font (the Freeplay of a V-Slice mod with its own copy of a font)
- With the touch controls, V-Slice scripts read the player's strumline as V-Slice has it on phones (its x, width, getXPos and scale): what a script puts between the receptors goes there, and a note it makes goes on the camera it gives it (note.camera)

- The Skip button of the touch controls skips cutscenes again. On a video (Weekend 1's on Story Mode) it set the time held at once, and the video let go of it like of a key that isn't held anymore before looking if it was enough, so it never skipped. Cutscenes made in the game (Darnell lighting the can, Week 7's) didn't show the button at all: they're skipped by holding ACCEPT, and the button gave BACK.
- A song opened from a V-Slice mod's own screen (its own story menu, with `LoadingState.loadPlayState()`) is played with that mod. Closing the screen put back the mod that was the current one before it opened (another enabled mod), so the song had none of its files: it ended at once, and on Story Mode the next song of the week wasn't found and the game stopped.
- Images that a V-Slice mod made for phones adds to the game's or another mod's things with `_merge` (a new death animation for the base game's Boyfriend) are found when they're only there as `.astc` files. Only the PNG was looked for, and the warning blamed the other mod.
- V-Slice texture atlases made with `FunkinSprite.createTextureAtlas()` work like V-Slice's: their `anim` is the same as their `animation` (it was the atlas library's own, so `anim.addByFrameLabel()` stopped the screen on an error), the animations scripts add to them loop unless they're told not to, and `updateHitbox()` keeps them where they are (it moved the art away by the atlas' own origin).
- The V-Slice content that comes with the engine has V-Slice's title screen "Press Enter" (`title-screen-text` and its phone version), which mods with a title screen of their own load.
- V-Slice scripts that shake the whole stage (`IntervalShake.shake(currentStage, ...)`) shake it like on V-Slice. V-Slice's stage is a group of sprites; here it had no place of its own, so the shake stopped on an error on every frame, which on phones made the song slow. The stage now has V-Slice's `x`, `y`, `width` and `height`, and moving it moves everything on it.
- V-Slice modules that set V-Slice's scale mode when the screen changes (`FlxG.scaleMode = new FullScreenScaleMode(false)`) no longer stop the game: they get the game's own, which already handles wide screens.
- The game no longer stops on a "RangeError" at the end of 2Hot (Weekend 1) on phones. Nene's speaker reads the song's audio to move its bars, and it read past the end of the audio when the song's time went past it. It now skips what it can't read, like V-Slice (V-Slice's own speaker from scripts too).
- V-Slice mods that draw their shaders at 720p on bigger screens no longer have the whole screen up and to the left in fullscreen (or in a window bigger than 1280x720).
- The game no longer closes by itself, with no error message, in songs that have videos open. It could happen at any moment, even with the video not showing yet, and on phones too: the video player kept writing on a piece of memory that was already being used for something else.
- The game no longer crashes at the end of a song that played a video over it (Lua `startVideo` with `forMidSong`). Once the video ended, changing the song's speed back at the end reached the video that was already gone.
- Starting a song from a point (Skip Time in the pause menu, V-Slice scripts with `startTimestamp`) works again: the music and the vocals started from the beginning, and the song went back to them.
- Lua scripts made for Psych 0.6 (the ones that name the game's classes the old way, like `getPropertyFromClass('ClientPrefs', 'shaders')`) no longer show the errors of their `runHaxeCode` on the screen, unless the script turns `luaDebugMode` on. That's what Psych 0.6 did, so mods made for it showed errors that nobody saw when they were made ("Invalid access to field shader", from a shader put on a sprite the mod never makes). Scripts made for Psych 1.0 still show them.
- Sharpness (Graphics): it now sharpens exactly one pixel around edges. It read the picture as if it were the size of the game in the window, which it often isn't (a camera past the screen's edges, the options menu), so it reached two pixels away and made double outlines.
- Sharpness no longer turns off when a mod puts its own filters on the whole game or takes them out: it stays on, over the mod's effect.
- V-Slice scripts that open a song's mix themselves (`LoadingState.loadPlayState` with a `targetVariation`, like story menus that let you pick who plays a week) now get the difficulty they ask for. Before, when the character picked on Character Select didn't have that difficulty in its list (Pico Mix "Normal" while Boyfriend is picked), the song opened on the first difficulty of the list instead, which could be another mix, with Boyfriend playing.
- A V-Slice script that keeps a character from singing a note (`canPlayOtherAnims` set to false with an empty `ignoreExclusionPref`, which mods use to give a note to Girlfriend) is now obeyed like on V-Slice. Before, the opponent sang along with Girlfriend on those notes.
- V-Slice characters whose script makes them float or shake by moving their `offset` every frame now keep the offsets of the poses they sing. On V-Slice the animations' offsets are apart from `offset`; here they're in it, so the script put the idle pose's offsets back on every pose: the character sang out of place. A character's script now gets V-Slice's `offset`, and what it puts there stays while the animations change.
- V-Slice stages have their name again (`stageName`, the one their file gives them). Events made for one stage check it, like one that changes the colors of the stage's background and floor: they did nothing.
- V-Slice's `scrollAngle` of a camera works: it turns what the camera shows around its middle (V-Slice's version of flixel has it, the official one doesn't). Events and scripts that turn the game upside down with it did nothing. What's around the view fills the corners, like on V-Slice.
- V-Slice scripts that go through a side's strumline with `forEach` get its parts like on V-Slice (receptors, notes, long notes, hold covers and splashes), the same ones `strumline.notes` and `strumline.strumlineNotes` give. A script that hid everything of the opponent's side but its notes and receptors hid its receptors. Hiding or fading a side's hold covers or splashes now does it only to that side's, the ones that come later too, and a side's receptors can be hidden with their group (`strumlineNotes.visible = false`).
- Compiled V-Slice scripts (.cppia) whose classes extend V-Slice's `HealthIcon` load ("Missing parent funkin.play.components.HealthIcon"): it's a class of its own now, made like V-Slice's (its picture isn't turned for the player's side, `flipX` turns it). V-Slice's icons a script makes put themselves by the health bar, a script's icon can take the place of the player's or the opponent's (`PlayState.iconP1 = ...`), and `initHealthIcon()` gives it the character's whole look. `iconOffset` and the offsets of an icon's data move it like on V-Slice (the offsets moved it the other way).
- Compiled scripts that extend V-Slice's character classes (`SparrowCharacter`, `MultiAnimateAtlasCharacter`...) or make a `FunkinSprite` with all four of its arguments load: they're made like on V-Slice. `Song.queryAssets()`, `Stage.queryAssets()` and 0.9's `funkin.modding.compat.VideoCutscene` (the video cutscenes of 0.8) are there too.
- Compiled V-Slice classes (.cppia) that extend `Song`, `Stage` or a character class are used for their song, stage or character, like script files. A compiled character's own functions (how it sings a note, dances, plays an animation) are the ones the game uses, and what the game gives compiled code (`getBoyfriend()`, `getDad()`, `fetchEntry()`) is V-Slice's `BaseCharacter`, with its fields (`holdTimer`, `characterType`, `idleSuffix`...). Before, the game closed when such a character was made or sang.
- Compiled scripts read V-Slice's properties of the stage's props (`applyStageMatrix`, `isAnimate`) and the `kind` of the notes, which said "Invalid field".
- The game no longer closes after some seconds of a song with compiled V-Slice scripts. The quick memory collections didn't look into what those scripts keep (their static variables, and the texts they use as Dynamic), so it was taken for garbage and its memory used again.
- A compiled character that replaces `playSingAnimation` gets the direction as a number, like on V-Slice. It read its arguments out of place and the game closed when it sang.
- V-Slice scripts have `ModuleHandler.modulePriorityOrder` and `ModuleHandler.moduleCache`, V-Slice's list of all the modules by priority. A mod that turns off the other mods' modules while its song plays (its author knows one of them breaks it) couldn't find them, and they stayed on.
- A song started from a point, with no countdown (going back with Skip Time in the pause menu, playing from a point), still tells V-Slice scripts the countdown ended. A black frame a script puts over the screen when the countdown starts, and fades away at its end, stayed on the screen.
- Psych's Girlfriend notes ("GF Sing" or a Girlfriend section) are no longer sung by the opponent along with her while a V-Slice mod with modules is turned on.
- Chart Editor: ticking "Own strumline" on an extra character no longer gives its receptors a fixed place in the middle of the screen, where they covered the player's (with Middlescroll) or both sides' receptors. The game now places them side by side with the others, and the new "Placed by the game" checkbox brings that back after moving them. With Middlescroll, extra characters' strumlines always go side by side with the player's. The Extras tab's box also grew so its receptor fields fit inside it.
- Note skins made for Psych Engine Extra Keys, whose arrows are named by letter ("A", "A hold", "A tail", "A press", "A confirm" and splashes "note splash A 1"), now work. Each column gets its own arrow and colors, long notes show their body and end instead of repeating an arrow, and the receptors play their press animation when hit with no note there.

---

💬 **Join the Vortex Engine Discord server:** https://discord.gg/V6Qc84zYku
