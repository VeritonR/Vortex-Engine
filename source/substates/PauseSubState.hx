package substates;

import backend.WeekData;
import backend.Highscore;
import backend.Song;

import flixel.util.FlxStringUtil;
import flixel.group.FlxSpriteGroup.FlxTypedSpriteGroup;

import states.StoryMenuState;
import states.FreeplayState;
import states.FreeplayStateVslice;
import options.OptionsState;

class PauseSubState extends MusicBeatSubstate
{
	static final PAUSE_MESSAGES:Array<String> = ['UNPAUSE_GAME', 'PAUSE_GAME', 'RETURN_TO_LOBBY'];
	var grpMenuShit:FlxTypedGroup<Alphabet>;

	var menuItems:Array<String> = [];
	var menuItemsOG:Array<String> = ['Resume', 'Restart Song', 'Change Difficulty', 'Options', 'Exit to menu'];

	/**
	 * Opened during V-Slice 0.9's cutscenes (its `PauseMode.Cutscene`): the options are to skip the cutscene or start it over.
	 */
	public var cutsceneMode:Bool = false;

	/**
	 * Opened only to count down to the song going on, after a simulation (see `backend.SongSimulation`).
	 */
	public var countAtOnce:Bool = false;
	var difficultyChoices = [];
	var curSelected:Int = 0;

	var pauseMusic:FlxSound;
	var practiceText:FlxText;
	var skipTimeText:FlxText;
	var simulateText:FlxText;
	var skipTimeTracker:Alphabet;
	var curTime:Float = Math.max(0, Conductor.songPosition);

	var missingTextBG:FlxSprite;
	var missingText:FlxText;

	public static var songName:String = null;

	// ------------------------------------------------------------------------------------------
	// The menu the way V-Slice scripts know it (`funkin.play.PauseSubState`): mods restyle it by these
	// ------------------------------------------------------------------------------------------

	/**
	 * While false, the keys don't do anything on the menu (a script is showing something of its own on it).
	 */
	public var allowInput:Bool = true;

	/**
	 * The dark background.
	 */
	public var background(default, null):FlxSprite;

	// Live labels in V-Slice order. A module can change the font, text,
	// visibility or position of any of them after the pause screen opens.
	@:keep public var metadata(default, null):FlxTypedSpriteGroup<FlxText>;
	@:keep public var metadataArtist(default, null):FlxText;
	@:keep public var metadataDeaths(default, null):FlxText;
	@:keep public var metadataPractice(default, null):FlxText;

	var pauseLabels:Array<FlxText> = []; //(all of its small texts, hidden while it counts to resume)

	function addMetadataLabel(text:String, y:Float):FlxText
	{
		var label = new FlxText(20, y, metadata == null ? 0 : FlxG.width - 40, text, 32);
		label.scrollFactor.set();
		label.setFormat(Paths.font('vcr.ttf'), 32, FlxColor.WHITE, RIGHT);
		label.updateHitbox();
		pauseLabels.push(label);
		if(metadata != null) metadata.add(label);
		else
		{
			label.x = FlxG.width - label.width - 20;
			add(label);
		}
		return label;
	}

	/**
	 * The texts of the options.
	 */
	public var menuEntryText(get, never):FlxTypedGroup<Alphabet>;
	inline function get_menuEntryText() return grpMenuShit;

	/**
	 * The option that's selected, from 0.
	 */
	public var currentEntry(get, set):Int;
	inline function get_currentEntry() return curSelected;
	// (V-Slice's scripts move the cursor with it, then call `changeSelection(0)`)
	function set_currentEntry(value:Int):Int
	{
		if(menuItems != null && menuItems.length > 0) curSelected = Std.int(Math.max(0, Math.min(menuItems.length - 1, value)));
		return curSelected;
	}

	/**
	 * The options, each with its text and what picks it (`entry.callback(pauseMenu)`).
	 */
	public var currentMenuEntries(get, set):Array<Dynamic>;
	var _entriesOf:Array<String> = null;
	var _entriesCount:Int = 0; //(how many there were then: a script can add its own to the list it's given)
	var _entries:Array<Dynamic> = [];
	function get_currentMenuEntries():Array<Dynamic>
	{
		if(scriptEntries != null && menuItems == scriptItems) return scriptEntries;
		if(_entriesOf != menuItems || _entriesCount != menuItems.length)
		{
			_entriesOf = menuItems;
			_entriesCount = menuItems.length;
			_entries = [for (item in menuItems) {
				text: Language.getPhrase('pause_$item', item),
				item: item, //(the engine's name for it)
				callback: function(?_) pickEntry(menuItems.indexOf(item))
			}];
		}
		return _entries;
	}

	// What scripts did to the list itself (`currentMenuEntries.insert(2, {text: 'Change Instrumental', callback: open})`): on V-Slice it's
	// the menu's own, shown again with `clearAndAddMenuEntries()`
	function takeEntries():Void
	{
		if(scriptEntries != null || _entriesOf != menuItems || menuItems != menuItemsOG) return;
		var names:Array<String> = [];
		var changed:Bool = false;
		for (entry in _entries)
		{
			if(entry == null || entry.text == null) continue;
			var name:String = entry.item;
			if(name == null)
			{
				name = Std.string(entry.text);
				entry.item = name;
				extraEntries.set(name, entry);
			}
			if(menuItems[names.length] != name) changed = true;
			names.push(name);
		}
		if((!changed && names.length == menuItems.length) || names.length < 1) return;
		menuItems.resize(0);
		for (name in names) menuItems.push(name);
		_entriesCount = names.length;
	}

	/**
	 * What the menu is showing (V-Slice's).
	 */
	public var currentMode(get, never):funkin.play.PauseSubState.PauseMode;
	function get_currentMode():funkin.play.PauseSubState.PauseMode
	{
		if(cutsceneMode) return Cutscene;
		if(menuItems == difficultyChoices) return Difficulty;
		return PlayState.chartingMode ? Charting : Standard;
	}

	/**
	 * Options a script gives the menu (`currentMenuEntries = [{text: 'Skip Cutscene', callback: skip}]`, then
	 * `clearAndAddMenuEntries()`), like V-Slice's: each one's callback is given the menu when it's picked.
	 */
	function set_currentMenuEntries(value:Array<Dynamic>):Array<Dynamic>
	{
		if(value == null) return value;
		scriptEntries = value;
		scriptItems = [for (entry in value) (entry != null && entry.text != null) ? Std.string(entry.text) : ''];
		menuItems = scriptItems;
		return value;
	}
	var scriptEntries:Array<Dynamic> = null;
	var scriptItems:Array<String> = null;
	// The options V-Slice mods added to its pause menu's list, by their text (see create())
	var extraEntries:Map<String, Dynamic> = [];

	// The options V-Slice mods put on its pause menu's list, where they put them and if their `filter` shows them now (see
	// funkin.play.PauseSubState.extraEntries()): made again with the menu, a mod's "Enable Botplay" becomes its "Disable Botplay"
	function addExtraEntries():Void
	{
		for (text in extraEntries.keys()) menuItemsOG.remove(text);
		extraEntries.clear();
		_entriesOf = null;
		#if HSCRIPT_ALLOWED
		if(!backend.VSliceScripts.active) return;
		for (extra in funkin.play.PauseSubState.extraEntries())
		{
			var text:String = Std.string(extra.entry.text);
			if(menuItemsOG.contains(text)) continue;
			var at:Int = (extra.before != null) ? menuItemsOG.indexOf(extra.before) : -1;
			if(at < 0) at = menuItemsOG.contains('Exit to menu') ? menuItemsOG.indexOf('Exit to menu') : menuItemsOG.length;
			menuItemsOG.insert(at, text);
			extraEntries.set(text, extra.entry);
		}
		#end
	}

	/**
	 * Back to the menu's own options (V-Slice's: the ones of the mode it's in).
	 */
	public function chooseMenuEntries():Void
	{
		scriptEntries = null;
		menuItems = menuItemsOG;
	}

	/**
	 * Makes the options' texts again, after the options were changed.
	 */
	public function clearAndAddMenuEntries():Void
	{
		takeEntries();
		regenMenu();
	}

	/**
	 * Goes back to the first option.
	 */
	public function resetSelection():Void
	{
		curSelected = 0;
		if(grpMenuShit != null && grpMenuShit.length > 0) changeSelection();
	}

	/**
	 * Shows the options of a mode (V-Slice's `PauseMode`: `Difficulty` lists the difficulties, the others the usual options).
	 */
	public function regenerateMenu(?targetMode:Dynamic):Void
	{
		scriptEntries = null;
		if(!backend.NetworkManager.connected) addExtraEntries();
		menuItems = (targetMode != null && Std.string(targetMode) == 'Difficulty') ? difficultyChoices : menuItemsOG;
		deleteSkipTimeText();
		regenMenu();
	}

	// An option picked by a script, done on the next update like ENTER would be
	var pickedByScript:Bool = false;
	function pickEntry(num:Int):Void
	{
		if(num < 0 || num >= menuItems.length) return;
		curSelected = num;
		pickedByScript = true;
	}

	override function create()
	{
		if(Difficulty.list.length < 2) menuItemsOG.remove('Change Difficulty'); //No need to change difficulty if there is only one!
		if(PlayState.chartingMode)
		{
			menuItemsOG.insert(2, 'Leave Charting Mode');
			var num:Int = 0;
			if(!PlayState.instance.startingSong)
			{
				num = 1;
				menuItemsOG.insert(3, 'Skip Time');
			}
			menuItemsOG.insert(3 + num, 'End Song');
			menuItemsOG.insert(4 + num, 'Toggle Practice Mode');
			menuItemsOG.insert(5 + num, 'Toggle Botplay');
		} else if(PlayState.instance.practiceMode && !PlayState.instance.startingSong)
			menuItemsOG.insert(3, 'Skip Time');

		// Online, the song is the other player's too: it can only go on, or both go back to the lobby
		if(backend.NetworkManager.connected) menuItemsOG = ['Resume', 'Exit to Lobby'];
		else if(cutsceneMode) menuItemsOG = ['Resume', 'Skip Cutscene', 'Restart Cutscene', 'Exit to menu'];
		else addExtraEntries();
		menuItems = menuItemsOG;

		for (i in 0...Difficulty.list.length) {
			var diff:String = Difficulty.getString(i);
			difficultyChoices.push(diff);
		}
		difficultyChoices.push('BACK');

		pauseMusic = new FlxSound();
		try
		{
			var pauseSong:String = getPauseSong();
			if(pauseSong != null) pauseMusic.loadEmbedded(funkin.Paths.ofAnyMod('music/$pauseSong', () -> Paths.pauseMusic(pauseSong)), true, true);
		}
		catch(e:Dynamic) {}
		pauseMusic.volume = 0;
		pauseMusic.play(false, FlxG.random.int(0, Std.int(pauseMusic.length / 2)));

		FlxG.sound.list.add(pauseMusic);

		var bg:FlxSprite = new FlxSprite().makeGraphic(1, 1, FlxColor.BLACK);
		background = bg;
		bg.scale.set(FlxG.width, FlxG.height);
		bg.updateHitbox();
		bg.alpha = 0;
		bg.scrollFactor.set();
		add(bg);

		#if HSCRIPT_ALLOWED
		if(backend.VSliceScripts.active)
		{
			metadata = new FlxTypedSpriteGroup<FlxText>();
			metadata.scrollFactor.set();
			add(metadata);
		}
		#end
		var levelInfo = addMetadataLabel(PlayState.SONG.song, 15);
		var row = 15 + 32;
		if(metadata != null)
		{
			var data = PlayState.SONG.vslice;
			var artist:String = data != null ? data.artist : null;
			metadataArtist = addMetadataLabel(Language.getPhrase('pause_artist', 'Artist: {1}', [artist ?? '']), row);
			metadataArtist.visible = artist != null && artist.length > 0;
			if(metadataArtist.visible) row += 32;
			metadataArtist.alpha = 0;
			FlxTween.tween(metadataArtist, {alpha: 1, y: metadataArtist.y + 5}, 0.4, {ease: FlxEase.quartInOut, startDelay: 0.4});
		}
		var levelDifficulty = addMetadataLabel(Difficulty.getString().toUpperCase(), row);
		var blueballedTxt = addMetadataLabel(Language.getPhrase("blueballed", "Blueballed: {1}", [PlayState.deathCounter]), row + 32);
		metadataDeaths = blueballedTxt;
		practiceText = addMetadataLabel(Language.getPhrase("Practice Mode").toUpperCase(), row + 69);
		practiceText.visible = PlayState.instance.practiceMode;
		metadataPractice = practiceText;

		chartingText = new FlxText(20, 15 + 101, 0, Language.getPhrase("Charting Mode").toUpperCase(), 32);
		chartingText.scrollFactor.set();
		chartingText.setFormat(Paths.font('vcr.ttf'), 32);
		chartingText.x = FlxG.width - (chartingText.width + 20);
		chartingText.y = FlxG.height - (chartingText.height + 20);
		chartingText.updateHitbox();
		chartingText.visible = PlayState.chartingMode;
		add(chartingText);
		pauseLabels.push(chartingText);

		blueballedTxt.alpha = 0;
		levelDifficulty.alpha = 0;
		levelInfo.alpha = 0;

		FlxTween.tween(bg, {alpha: 0.6}, 0.4, {ease: FlxEase.quartInOut});
		FlxTween.tween(levelInfo, {alpha: 1, y: 20}, 0.4, {ease: FlxEase.quartInOut, startDelay: 0.3});
		FlxTween.tween(levelDifficulty, {alpha: 1, y: levelDifficulty.y + 5}, 0.4, {ease: FlxEase.quartInOut, startDelay: 0.5});
		FlxTween.tween(blueballedTxt, {alpha: 1, y: blueballedTxt.y + 5}, 0.4, {ease: FlxEase.quartInOut, startDelay: 0.7});

		grpMenuShit = new FlxTypedGroup<Alphabet>();
		add(grpMenuShit);

		missingTextBG = new FlxSprite().makeGraphic(1, 1, FlxColor.BLACK);
		missingTextBG.scale.set(FlxG.width, FlxG.height);
		missingTextBG.updateHitbox();
		missingTextBG.alpha = 0.6;
		missingTextBG.visible = false;
		add(missingTextBG);
		
		missingText = new FlxText(50, 0, FlxG.width - 100, '', 24);
		missingText.setFormat(Paths.font("vcr.ttf"), 24, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		missingText.scrollFactor.set();
		missingText.visible = false;
		add(missingText);

		regenMenu();
		cameras = [FlxG.cameras.list[FlxG.cameras.list.length - 1]];

		super.create();
		if(countAtOnce) startResumeCountdown();
	}
	
	function getPauseSong()
	{
		var formattedSongName:String = (songName != null ? Paths.formatToSongPath(songName) : '');
		var formattedPauseMusic:String = Paths.formatToSongPath(ClientPrefs.data.pauseMusic);
		if(formattedSongName == 'none' || (formattedSongName != 'none' && formattedPauseMusic == 'none')) return null;

		var vsliceMusic:String = funkin.play.PauseSubState.findMusic(); //(the one V-Slice's scripts chose)
		if(vsliceMusic != null) return vsliceMusic;

		return (formattedSongName != '') ? formattedSongName : formattedPauseMusic;
	}

	var holdTime:Float = 0;
	var cantUnpause:Float = 0.1;

	// Online: resuming counts "3, 2, 1" on both screens first, so both players are ready. Seconds left, -1 when not counting.
	// Playing alone it's the "Resume Countdown" option: "3, 2, 1, GO!" at the song's tempo, and it can be called off
	var resumeCountdown:Float = -1;
	var countdownStep:Float = 1; //how long each number stays, in seconds
	var countdownAlone:Bool = false;
	var countdownHid:Array<FlxText> = []; //the labels to show again if it's called off
	var skipTo:Float = -1; //"Skip Time": where the song goes when the count ends
	var chartingText:FlxText;
	var countdownText:FlxText;
	var countdownShown:Int = -1;

	/**
	 * Starts counting down to resuming (online). `delay` is waited first: the one who resumed waits for the message to get to
	 * the other player, so both counts end together.
	 */
	public function startResumeCountdown(delay:Float = 0):Void
	{
		if(resumeCountdown >= 0) return;
		countdownAlone = !backend.NetworkManager.connected;
		if(countdownAlone)
		{
			countdownStep = FlxMath.bound(Conductor.crochet / 1000 / PlayState.instance.playbackRate, 0.35, 0.7);
			resumeCountdown = countdownStep * 4;

			// (the song is seen while it counts, to get ready for the notes)
			for (label in pauseLabels)
				if(label != null && label.visible)
				{
					label.visible = false;
					countdownHid.push(label);
				}
			FlxTween.cancelTweensOf(background);
			FlxTween.tween(background, {alpha: 0.2}, 0.25);
			if(skipTimeText != null) skipTimeText.visible = simulateText.visible = false;
		}
		else resumeCountdown = 3 + Math.max(0, delay);
		countdownShown = -1;

		grpMenuShit.visible = false;
		missingText.visible = false;
		missingTextBG.visible = false;
		pauseMusic.stop();

		countdownText = new FlxText(0, 0, FlxG.width, "", 160);
		countdownText.setFormat(Paths.font("vcr.ttf"), 160, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		countdownText.borderSize = 6;
		countdownText.screenCenter(Y);
		add(countdownText);
	}

	function updateResumeCountdown(elapsed:Float):Bool
	{
		if(resumeCountdown < 0) return false;

		if(countdownAlone && allowInput && controls.BACK) //(not PAUSE: ENTER is it too, and pressing it twice would call it off)
		{
			stopResumeCountdown();
			return true;
		}

		resumeCountdown -= elapsed;
		if(resumeCountdown <= 0 && countdownAlone)
		{
			goOn();
			return true;
		}
		if(resumeCountdown <= 0)
		{
			FlxG.sound.play(Paths.sound('introGo'), 0.6);
			// (both know already: closing doesn't tell the other one again)
			PlayState.instance.resumedByNetwork = true;
			close();
			return true;
		}

		var number:Int = Math.ceil(resumeCountdown / countdownStep) - (countdownAlone ? 1 : 0); //(0: "GO!")
		if(number <= 3 && number != countdownShown)
		{
			countdownShown = number;
			countdownText.text = (number > 0) ? Std.string(number) : Language.getPhrase('resume_go', 'GO!');
			countdownText.alpha = 1;
			countdownText.scale.set(1.3, 1.3);
			FlxTween.cancelTweensOf(countdownText);
			FlxTween.cancelTweensOf(countdownText.scale);
			FlxTween.tween(countdownText.scale, {x: 1, y: 1}, 0.3 * countdownStep, {ease: FlxEase.backOut});
			FlxTween.tween(countdownText, {alpha: 0.25}, 0.9 * countdownStep, {startDelay: 0.1 * countdownStep});
			FlxG.sound.play(Paths.sound('intro' + ((number > 0) ? Std.string(number) : 'Go') + (countdownAlone ? PlayState.instance.introSoundsSuffix : '')), 0.6);
		}
		return true;
	}

	// Back to the menu in the middle of the count (playing alone)
	function stopResumeCountdown():Void
	{
		resumeCountdown = -1;
		skipTo = -1;
		cantUnpause = 0.1;
		FlxTween.cancelTweensOf(countdownText);
		FlxTween.cancelTweensOf(countdownText.scale);
		remove(countdownText, true);
		countdownText = flixel.util.FlxDestroyUtil.destroy(countdownText);

		for (label in countdownHid) label.visible = true;
		countdownHid = [];
		FlxTween.cancelTweensOf(background);
		FlxTween.tween(background, {alpha: 0.6}, 0.25);
		grpMenuShit.visible = true;
		pauseMusic.play();
		FlxG.sound.play(Paths.sound('cancelMenu'), 0.6);
	}

	// (not on a cutscene, nor before the song starts: it has its own countdown)
	function countsToResume():Bool
	{
		var game:PlayState = PlayState.instance;
		return ClientPrefs.data.resumeCountdown && !cutsceneMode && !game.startingSong && !game.endingSong && !game.inCutscene;
	}

	function goOn():Void
	{
		if(skipTo >= 0 && ClientPrefs.data.simulateScripts) PlayState.instance.simulateTo(skipTo);
		else if(skipTo >= 0)
		{
			PlayState.instance.clearNotesBefore(skipTo);
			PlayState.instance.setSongTime(skipTo);
		}
		close();
	}

	// Resuming: online it's counted down on both screens first, and playing alone with the "Resume Countdown" option
	public function resume():Void
	{
		if(resumeCountdown >= 0) return;
		if(backend.NetworkManager.connected)
		{
			backend.NetworkManager.send("UNPAUSE_GAME");
			startResumeCountdown(backend.NetworkManager.latency / 1000);
			return;
		}
		// (with "Simulate Scripts" it counts when the simulation is over)
		if(countsToResume() && !(skipTo >= 0 && ClientPrefs.data.simulateScripts)) startResumeCountdown();
		else goOn();
	}

	override function update(elapsed:Float)
	{
		cantUnpause -= elapsed;
		if (pauseMusic.volume < 0.5)
			pauseMusic.volume += 0.01 * elapsed;

		super.update(elapsed);

		// (V-Slice's modules keep being updated on its menus, the pause menu too: the ones that restyle it do it then)
		backend.VSliceScripts.substateUpdate(elapsed);
		if(!exists || FlxG.state.subState != this) return; //(a script closed it)

		// Online: the other player resumed (both count down), or left the song
		if(backend.NetworkManager.connected)
		{
			// (the rest is for the song, once it goes on: the other player can have died or finished it right before the pause)
			for (msg in backend.NetworkManager.getNewMessages(PAUSE_MESSAGES))
			{
				if(msg == "UNPAUSE_GAME") startResumeCountdown();
				if(msg == "RETURN_TO_LOBBY")
				{
					PlayState.instance.onlineBackToLobby(Language.getPhrase('online_other_left_song', "The other player went back to the lobby."));
					return;
				}
			}
		}
		if(updateResumeCountdown(elapsed)) return;
		if(!allowInput && !pickedByScript) return;

		if(!pickedByScript && controls.BACK)
		{
			resume();
			return;
		}

		if(FlxG.keys.justPressed.F5)
		{
			FlxTransitionableState.skipNextTransIn = true;
			FlxTransitionableState.skipNextTransOut = true;
			PlayState.nextReloadAll = true;
			MusicBeatState.resetState();
		}

		updateSkipTextStuff();
		if (!pickedByScript && controls.UI_UP_P)
		{
			changeSelection(-1);
		}
		if (!pickedByScript && controls.UI_DOWN_P)
		{
			changeSelection(1);
		}

		var daSelected:String = menuItems[curSelected];
		switch (daSelected)
		{
			case 'Skip Time':
				if (controls.UI_LEFT_P)
				{
					FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
					curTime -= 1000;
					holdTime = 0;
				}
				if (controls.UI_RIGHT_P)
				{
					FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
					curTime += 1000;
					holdTime = 0;
				}

				if(controls.UI_LEFT || controls.UI_RIGHT)
				{
					holdTime += elapsed;
					if(holdTime > 0.5)
					{
						curTime += 45000 * elapsed * (controls.UI_LEFT ? -1 : 1);
					}

					if(curTime >= FlxG.sound.music.length) curTime -= FlxG.sound.music.length;
					else if(curTime < 0) curTime += FlxG.sound.music.length;
					updateSkipTimeText();
				}

				if(FlxG.keys.justPressed.CONTROL || FlxG.keys.justPressed.ALT || FlxG.gamepads.anyJustPressed(X)
					|| (FlxG.mouse.justPressed && FlxG.mouse.overlaps(simulateText, camera)))
				{
					ClientPrefs.data.simulateScripts = !ClientPrefs.data.simulateScripts;
					ClientPrefs.saveSettings();
					FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
					updateSimulateText();
					return; //(a tap on it doesn't pick the option too)
				}
		}

		var accepted:Bool = pickedByScript || (allowInput && controls.ACCEPT && (cantUnpause <= 0 || !controls.controllerMode));
		pickedByScript = false;
		if (accepted && menuItems == menuItemsOG && extraEntries.exists(daSelected))
		{
			// (an option a V-Slice mod put on the menu: its callback gets the menu)
			var entry:Dynamic = extraEntries.get(daSelected);
			if(entry.callback != null && Reflect.isFunction(entry.callback)) Reflect.callMethod(null, entry.callback, [this]);
			return;
		}
		if (accepted && scriptEntries != null && menuItems == scriptItems)
		{
			// (an option a script gave the menu: its callback gets the menu)
			var entry:Dynamic = scriptEntries[curSelected];
			if(entry != null && entry.callback != null && Reflect.isFunction(entry.callback))
				Reflect.callMethod(null, entry.callback, [this]);
			return;
		}
		if (accepted)
		{
			if (menuItems == difficultyChoices)
			{
				var songLowercase:String = Paths.formatToSongPath(PlayState.SONG.song);
				var poop:String = Highscore.formatSong(songLowercase, curSelected);
				try
				{
					if(menuItems.length - 1 != curSelected && difficultyChoices.contains(daSelected))
					{
						Song.loadFromJson(poop, songLowercase);
						PlayState.storyDifficulty = curSelected;
						MusicBeatState.resetState();
						FlxG.sound.music.volume = 0;
						PlayState.changedDifficulty = true;
						PlayState.chartingMode = false;
						return;
					}
				}
				catch(e:haxe.Exception)
				{
					trace('ERROR! ${e.message}');
	
					var errorStr:String = e.message;
					if(errorStr.startsWith('[lime.utils.Assets] ERROR:')) errorStr = 'Missing file: ' + errorStr.substring(errorStr.indexOf(songLowercase), errorStr.length-1); //Missing chart
					else errorStr += '\n\n' + e.stack;

					missingText.text = 'ERROR WHILE LOADING CHART:\n$errorStr';
					missingText.screenCenter(Y);
					missingText.visible = true;
					missingTextBG.visible = true;
					FlxG.sound.play(Paths.sound('cancelMenu'));

					super.update(elapsed);
					return;
				}


				menuItems = menuItemsOG;
				regenMenu();
			}

			switch (daSelected)
			{
				case "Resume":
					resume();
				#if HSCRIPT_ALLOWED
				case 'Skip Cutscene':
					var cutscenes:funkin.play.cutscene.CutscenePlayer = backend.VSliceScripts.playingCutscenes();
					if(cutscenes != null && cutscenes.currentCutscene != null) cutscenes.queueSkip();
					close();
				case 'Restart Cutscene':
					var cutscenes:funkin.play.cutscene.CutscenePlayer = backend.VSliceScripts.playingCutscenes();
					if(cutscenes != null && cutscenes.currentCutscene != null) cutscenes.currentCutscene.restartCutscene();
					close();
				#end
				case 'Exit to Lobby':
					backend.NetworkManager.send("RETURN_TO_LOBBY");
					PlayState.instance.onlineBackToLobby();
				case 'Change Difficulty':
					menuItems = difficultyChoices;
					deleteSkipTimeText();
					regenMenu();
				case 'Toggle Practice Mode':
					PlayState.instance.practiceMode = !PlayState.instance.practiceMode;
					PlayState.changedDifficulty = true;
					practiceText.visible = PlayState.instance.practiceMode;
				case "Restart Song":
					restartSong();
				case "Leave Charting Mode":
					restartSong();
					PlayState.chartingMode = false;
				case 'Skip Time':
					if(curTime < Conductor.songPosition)
					{
						if(ClientPrefs.data.simulateScripts) PlayState.simulateOnStart = curTime;
						else PlayState.startOnTime = curTime;
						restartSong(true);
					}
					else
					{
						if (curTime != Conductor.songPosition) skipTo = curTime;
						resume();
					}
				case 'End Song':
					close();
					PlayState.instance.notes.clear();
					PlayState.instance.unspawnNotes = [];
					PlayState.instance.finishSong(true);
				case 'Toggle Botplay':
					PlayState.instance.cpuControlled = !PlayState.instance.cpuControlled;
					PlayState.changedDifficulty = true;
					PlayState.instance.botplayTxt.visible = PlayState.instance.cpuControlled;
					PlayState.instance.botplayTxt.alpha = 1;
					PlayState.instance.botplaySine = 0;
				case 'Options':
					PlayState.instance.paused = true; // For lua
					PlayState.instance.vocals.volume = 0;
					PlayState.instance.canResync = false;
					MusicBeatState.switchState(new OptionsState());
					if(ClientPrefs.data.pauseMusic != 'None')
					{
						FlxG.sound.playMusic(Paths.pauseMusic(Paths.formatToSongPath(ClientPrefs.data.pauseMusic)), pauseMusic.volume);
						FlxTween.tween(FlxG.sound.music, {volume: 1}, 0.8);
						FlxG.sound.music.time = pauseMusic.time;
					}
					OptionsState.onPlayState = true;
				case "Exit to menu":
					exitToMenu();
			}
		}
	}

	/**
	 * Leaves the song for the menu it was picked on (Story Mode or Freeplay).
	 */
	public function exitToMenu():Void
	{
		#if DISCORD_ALLOWED DiscordClient.resetClientID(); #end
		PlayState.deathCounter = 0;
		PlayState.seenCutscene = false;

		PlayState.instance.canResync = false;
		backend.StickerTransition.prepare();
		Mods.loadTopMod();
		if(PlayState.isStoryMode)
			backend.StickerTransition.switchState(new StoryMenuState());
		else 
			if (ClientPrefs.data.freeplayStyle == 'V-Slice') {
				backend.StickerTransition.switchState(new FreeplayStateVslice());
			} else {
				backend.StickerTransition.switchState(new FreeplayState());
			}

		FlxG.sound.playMusic(Paths.music('freakyMenu'));
		PlayState.changedDifficulty = false;
		PlayState.chartingMode = false;
		FlxG.camera.followLerp = 0;
	}

	/**
	 * Plays the song again on another difficulty (one of `Difficulty.list`), like the menu's "Change Difficulty".
	 */
	public function changeDifficultyTo(difficulty:String):Bool
	{
		var index:Int = -1;
		for (num => name in Difficulty.list)
			if(name.toLowerCase() == Std.string(difficulty).toLowerCase()) index = num;
		if(index < 0) return false;

		var songLowercase:String = Paths.formatToSongPath(PlayState.SONG.song);
		try
		{
			Song.loadFromJson(Highscore.formatSong(songLowercase, index), songLowercase);
		}
		catch(e:Dynamic)
		{
			trace('Could not change the difficulty to $difficulty: $e');
			return false;
		}
		PlayState.storyDifficulty = index;
		MusicBeatState.resetState();
		FlxG.sound.music.volume = 0;
		PlayState.changedDifficulty = true;
		PlayState.chartingMode = false;
		return true;
	}

	function deleteSkipTimeText()
	{
		if(skipTimeText != null)
		{
			skipTimeText.kill();
			remove(skipTimeText);
			skipTimeText.destroy();
			remove(simulateText);
			simulateText.destroy();
		}
		skipTimeText = null;
		simulateText = null;
		skipTimeTracker = null;
	}

	public static function restartSong(noTrans:Bool = false)
	{
		PlayState.instance.paused = true; // For lua
		FlxG.sound.music.volume = 0;
		PlayState.instance.vocals.volume = 0;

		if(noTrans)
		{
			FlxTransitionableState.skipNextTransIn = true;
			FlxTransitionableState.skipNextTransOut = true;
		}
		MusicBeatState.resetState();
	}

	override function destroy()
	{
		pauseMusic.destroy();
		super.destroy();
	}

	public function changeSelection(change:Int = 0):Void
	{
		curSelected = FlxMath.wrap(curSelected + change, 0, menuItems.length - 1);
		for (num => item in grpMenuShit.members)
		{
			item.targetY = num - curSelected;
			item.alpha = 0.6;
			if (item.targetY == 0)
			{
				item.alpha = 1;
				if(item == skipTimeTracker)
				{
					curTime = Math.max(0, Conductor.songPosition);
					updateSkipTimeText();
				}
			}
		}
		missingText.visible = false;
		missingTextBG.visible = false;
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
	}

	function regenMenu():Void {
		for (i in 0...grpMenuShit.members.length)
		{
			var obj:Alphabet = grpMenuShit.members[0];
			obj.kill();
			grpMenuShit.remove(obj, true);
			obj.destroy();
		}

		for (num => str in menuItems) {
			var item = new Alphabet(90, 320, Language.getPhrase('pause_$str', str), true);
			item.isMenuItem = true;
			item.targetY = num;
			grpMenuShit.add(item);

			if(str == 'Skip Time')
			{
				skipTimeText = new FlxText(0, 0, 0, '', 64);
				skipTimeText.setFormat(Paths.font("vcr.ttf"), 64, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
				skipTimeText.scrollFactor.set();
				skipTimeText.borderSize = 2;
				skipTimeTracker = item;
				add(skipTimeText);

				simulateText = new FlxText(0, 0, 0, '', 22);
				simulateText.setFormat(Paths.font("vcr.ttf"), 22, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
				simulateText.scrollFactor.set();
				simulateText.borderSize = 2;
				add(simulateText);
				updateSimulateText();

				updateSkipTextStuff();
				updateSkipTimeText();
			}
		}
		curSelected = 0;
		changeSelection();
	}
	
	function updateSkipTextStuff()
	{
		if(skipTimeText == null || skipTimeTracker == null) return;

		skipTimeText.x = skipTimeTracker.x + skipTimeTracker.width + 60;
		skipTimeText.y = skipTimeTracker.y;
		skipTimeText.visible = (skipTimeTracker.alpha >= 1);

		simulateText.x = skipTimeText.x;
		simulateText.y = skipTimeText.y + 74;
		simulateText.visible = skipTimeText.visible;
	}

	// "Simulate Scripts": instead of jumping there, the song is played hidden up to that time (see backend.SongSimulation)
	function updateSimulateText()
	{
		var on:Bool = ClientPrefs.data.simulateScripts;
		var key:String = backend.TouchControls.touchLayout() ? Language.getPhrase('simulate_tap', 'TAP HERE') : (controls.controllerMode ? 'X' : 'CTRL');
		simulateText.text = Language.getPhrase('simulate_scripts', 'Simulate Scripts: {1} ({2})', [on ? Language.getPhrase('simulate_on', 'ON') : Language.getPhrase('simulate_off', 'OFF'), key])
			+ '\n' + (on ? Language.getPhrase('simulate_on_info', 'Runs what the scripts did up to there') : Language.getPhrase('simulate_off_info', 'Jumps there, skipping the scripts'));
		simulateText.color = on ? 0xFF66FF66 : 0xFFCCCCCC;
	}

	function updateSkipTimeText()
		skipTimeText.text = FlxStringUtil.formatTime(Math.max(0, Math.floor(curTime / 1000)), false) + ' / ' + FlxStringUtil.formatTime(Math.max(0, Math.floor(FlxG.sound.music.length / 1000)), false);
}
